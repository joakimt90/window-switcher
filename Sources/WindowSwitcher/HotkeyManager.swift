import Carbon.HIToolbox
import CoreGraphics
import Foundation

private extension Character {
    /// Single printable ASCII character (typed search input, D06).
    var isPrintableASCII: Bool {
        guard unicodeScalars.count == 1, let scalar = unicodeScalars.first else { return false }
        return scalar.value >= 0x20 && scalar.value < 0x7F
    }
}

/// Session-level CGEventTap manager reading configured shortcuts from settings.
/// When hidden: swallows only configured shortcut combos.
/// When visible: swallows only configured shortcut combos, Tab, arrows, Enter, and Esc.
@MainActor
final class HotkeyManager {
    enum NavigationDirection: Equatable {
        case tabForward
        case tabBackward
        case left
        case right
        case up
        case down
        case first
        case last
        case selectIndex(Int)
    }

    /// Pure result of evaluating a key-down event against the configured bindings
    /// and the active switcher session. `handleEvent` translates these into
    /// callbacks and event swallowing; keeping the decision separate makes the
    /// keyboard lifecycle unit-testable without a live CGEventTap.
    enum KeyDownDecision: Equatable {
        /// Event is not claimed: pass it through untouched.
        case passThrough
        /// Matched an enabled shortcut: swallow, begin/advance a session, and
        /// notify activation/cycling with the modifier set that anchors release.
        case activateOrCycle(backward: Bool, requiredModifiers: KeyModifiers)
        /// Switcher is visible and a navigation key was pressed: swallow and navigate.
        case navigate(HotkeyManager.NavigationDirection)
        /// Switcher is visible and Return/Enter was pressed: swallow and commit.
        case confirm
        /// Switcher is visible and Escape was pressed: swallow and cancel.
        case cancel
        /// Switcher is visible and a session action key fired (Batch D).
        case action(WindowAction)
        /// Switcher is visible, search is on: swallow and delete the last query character.
        case searchBackspace
        /// Switcher is visible, search is on: swallow and insert the typed character.
        case searchInsert
    }

    enum KeyUpDecision: Equatable {
        case passThrough
        case swallow
    }

    var onActivateOrCycle: ((_ backward: Bool, _ combo: KeyCombo) -> Void)?
    var onNavigate: ((_ direction: NavigationDirection) -> Void)?
    var onModifiersReleased: (() -> Void)?
    var onConfirm: (() -> Void)?
    var onCancel: (() -> Void)?
    var onTapStatusChanged: ((_ active: Bool) -> Void)?
    /// Search input (D06): nil deletes the last character, a string inserts it.
    var onSearchInput: ((_ change: String?) -> Void)?
    /// Session window action (Batch D), fired only when search is disabled.
    var onWindowAction: ((_ action: WindowAction) -> Void)?

    /// Foreground-app trigger exception (C09): when true, shortcut presses pass
    /// through untouched so native input keeps working (e.g. inside a VM).
    var isTriggerSuppressed: (() -> Bool)?

    /// Search mode and session action keys mirror the settings store.
    var searchEnabled: Bool = true
    var hasActiveSearchQuery: Bool = false
    var sessionActionKeys: [WindowAction: UInt16] = WindowAction.defaultBindings

    /// Reflects whether the switcher panel is currently visible.
    var isSwitcherActive: Bool = false {
        didSet {
            if !isSwitcherActive {
                activeTriggerModifiers = nil
            }
        }
    }

    /// Pauses interception while the Settings shortcut recorder is capturing a key combo.
    var isRecordingShortcut: Bool = false

    private var bindings: [ShortcutBinding] = [.defaultOptionTab]
    private(set) var activeTriggerModifiers: KeyModifiers?
    private(set) var swallowedKeyCodes: Set<UInt16> = []

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    var isRunning: Bool {
        guard let eventTap else { return false }
        return CFMachPortIsValid(eventTap) && CGEvent.tapIsEnabled(tap: eventTap)
    }

    func updateBindings(_ newBindings: [ShortcutBinding]) {
        self.bindings = newBindings
    }

    // MARK: - Pure routing decisions (unit-testable)

    /// Evaluates a key-down against the active bindings and switcher session.
    /// When `triggerSuppressed` (foreground exception) a binding match degrades to
    /// pass-through so the shortcut keeps its native meaning (C09).
    func keyDownDecision(
        keyCode: UInt16,
        modifiers: KeyModifiers,
        triggerSuppressed: Bool = false,
        searchEnabled: Bool = false,
        hasActiveSearchQuery: Bool = false,
        actionKeys: [WindowAction: UInt16] = [:],
        isPrintableCharacter: Bool = false
    ) -> KeyDownDecision {
        if let match = matchBinding(keyCode: keyCode, modifiers: modifiers) {
            if triggerSuppressed {
                return .passThrough
            }
            return .activateOrCycle(backward: match.backward, requiredModifiers: match.combo.modifiers)
        }

        if isSwitcherActive {
            switch Int(keyCode) {
            case kVK_Tab:
                return .navigate(modifiers.contains(.shift) ? .tabBackward : .tabForward)
            case kVK_LeftArrow:
                return .navigate(.left)
            case kVK_RightArrow:
                return .navigate(.right)
            case kVK_UpArrow:
                return .navigate(.up)
            case kVK_DownArrow:
                return .navigate(.down)
            case kVK_Home:
                return .navigate(.first)
            case kVK_End:
                return .navigate(.last)
            case kVK_Return, kVK_ANSI_KeypadEnter:
                return .confirm
            case kVK_Escape:
                return .cancel
            case kVK_Delete:
                // Search backspace works regardless of other keys (D06).
                if searchEnabled {
                    return .searchBackspace
                }
            default:
                break
            }

            // WS-034: 1-9 quick-jump when not actively typing a search query.
            if !hasActiveSearchQuery,
               !modifiers.contains(.command), !modifiers.contains(.option), !modifiers.contains(.control),
               let digitIndex = Self.quickJumpIndex(for: keyCode) {
                return .navigate(.selectIndex(digitIndex))
            }

            // Session action keys fire only while search is off: typed characters
            // must never trigger destructive actions (D06).
            if !searchEnabled, let action = actionKeys.first(where: { $0.value == keyCode })?.key {
                return .action(action)
            }

            // Search insert: printable characters without command/option/control.
            if searchEnabled, isPrintableCharacter,
               !modifiers.contains(.command), !modifiers.contains(.option), !modifiers.contains(.control) {
                return .searchInsert
            }
        }

        return .passThrough
    }

    private static func quickJumpIndex(for keyCode: UInt16) -> Int? {
        switch Int(keyCode) {
        case kVK_ANSI_1: return 0
        case kVK_ANSI_2: return 1
        case kVK_ANSI_3: return 2
        case kVK_ANSI_4: return 3
        case kVK_ANSI_5: return 4
        case kVK_ANSI_6: return 5
        case kVK_ANSI_7: return 6
        case kVK_ANSI_8: return 7
        case kVK_ANSI_9: return 8
        default: return nil
        }
    }

    /// Whether a key-up should be swallowed (it was part of an intercepted combo,
    /// or a navigation/confirm/cancel key while the switcher is visible).
    func keyUpDecision(keyCode: UInt16) -> KeyUpDecision {
        if swallowedKeyCodes.contains(keyCode) {
            return .swallow
        }
        if isSwitcherActive {
            switch Int(keyCode) {
            case kVK_Tab, kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow,
                 kVK_Return, kVK_ANSI_KeypadEnter, kVK_Escape:
                return .swallow
            default:
                break
            }
        }
        return .passThrough
    }

    /// Whether this flags-changed event releases the active trigger modifier and
    /// therefore commits (or cancels) the current keyboard session.
    func flagsChangedReleasesSession(modifiers: KeyModifiers) -> Bool {
        guard isSwitcherActive, let requiredMods = activeTriggerModifiers else { return false }
        return !modifiers.isSuperset(of: requiredMods)
    }

    /// Applies the transient session state a key-down decision requires.
    func applySessionState(onKeyDown keyCode: UInt16, decision: KeyDownDecision) {
        switch decision {
        case .activateOrCycle(_, let requiredModifiers):
            activeTriggerModifiers = requiredModifiers
            swallowedKeyCodes.insert(keyCode)
        case .navigate, .confirm, .cancel, .action, .searchBackspace, .searchInsert:
            swallowedKeyCodes.insert(keyCode)
        case .passThrough:
            break
        }
    }

    @discardableResult
    func start() -> Bool {
        if let eventTap {
            if CFMachPortIsValid(eventTap) {
                CGEvent.tapEnable(tap: eventTap, enable: true)
                if CGEvent.tapIsEnabled(tap: eventTap) {
                    return true
                }
            }
            stop()
        }

        let mask: CGEventMask =
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue) |
            (1 << CGEventType.flagsChanged.rawValue)

        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { proxy, type, event, refcon -> Unmanaged<CGEvent>? in
                guard let refcon else {
                    return Unmanaged.passUnretained(event)
                }
                let manager = Unmanaged<HotkeyManager>.fromOpaque(refcon).takeUnretainedValue()
                return manager.handleEvent(proxy: proxy, type: type, event: event)
            },
            userInfo: userInfo
        ) else {
            onTapStatusChanged?(false)
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        self.eventTap = tap
        self.runLoopSource = source
        let running = isRunning
        onTapStatusChanged?(running)
        return running
    }

    /// WS-014: Sleep/wake recovery — re-enable an existing tap or recreate it
    /// if WindowServer invalidated the mach port across sleep.
    @discardableResult
    func recoverAfterWake() -> Bool {
        return start()
    }

    func stop() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        runLoopSource = nil
        eventTap = nil
        swallowedKeyCodes.removeAll()
        activeTriggerModifiers = nil
        isSwitcherActive = false
        onTapStatusChanged?(false)
    }

    private func handleEvent(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        if isRecordingShortcut {
            return Unmanaged.passUnretained(event)
        }

        let mods = KeyModifiers(cgFlags: event.flags)
        let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))

        switch type {
        case .flagsChanged:
            if flagsChangedReleasesSession(modifiers: mods) {
                activeTriggerModifiers = nil
                // WS-014: keep CGEventTap callback light; dispatch focus/commit async.
                DispatchQueue.main.async { [weak self] in
                    self?.onModifiersReleased?()
                }
            }
            return Unmanaged.passUnretained(event)

        case .keyDown:
            var characters = [UniChar](repeating: 0, count: 4)
            var length = 0
            event.keyboardGetUnicodeString(maxStringLength: 4, actualStringLength: &length, unicodeString: &characters)
            let typed = String(utf16CodeUnits: Array(characters.prefix(length)), count: length)
            let isPrintable = typed.count == 1 && typed.first?.isPrintableASCII == true

            let suppressed = isTriggerSuppressed?() ?? false
            let decision = keyDownDecision(
                keyCode: keyCode,
                modifiers: mods,
                triggerSuppressed: suppressed,
                searchEnabled: searchEnabled,
                hasActiveSearchQuery: hasActiveSearchQuery,
                actionKeys: sessionActionKeys,
                isPrintableCharacter: isPrintable
            )
            applySessionState(onKeyDown: keyCode, decision: decision)
            switch decision {
            case .activateOrCycle(let backward, _):
                let combo = matchBinding(keyCode: keyCode, modifiers: mods)?.combo
                    ?? KeyCombo(keyCode: keyCode, modifiers: mods.withoutShift)
                // WS-014: dispatch window discovery & panel show off the tap callback
                // so AX queries never stall WindowServer and trigger tapDisabledByTimeout.
                DispatchQueue.main.async { [weak self] in
                    self?.onActivateOrCycle?(backward, combo)
                }
                return nil
            case .navigate(let direction):
                DispatchQueue.main.async { [weak self] in
                    self?.onNavigate?(direction)
                }
                return nil
            case .confirm:
                DispatchQueue.main.async { [weak self] in
                    self?.onConfirm?()
                }
                return nil
            case .cancel:
                DispatchQueue.main.async { [weak self] in
                    self?.onCancel?()
                }
                return nil
            case .action(let action):
                DispatchQueue.main.async { [weak self] in
                    self?.onWindowAction?(action)
                }
                return nil
            case .searchBackspace:
                DispatchQueue.main.async { [weak self] in
                    self?.onSearchInput?(nil)
                }
                return nil
            case .searchInsert:
                DispatchQueue.main.async { [weak self] in
                    self?.onSearchInput?(typed)
                }
                return nil
            case .passThrough:
                break
            }

        case .keyUp:
            if keyUpDecision(keyCode: keyCode) == .swallow {
                swallowedKeyCodes.remove(keyCode)
                return nil
            }

        default:
            break
        }

        return Unmanaged.passUnretained(event)
    }

    func matchBinding(keyCode: UInt16, modifiers: KeyModifiers) -> (combo: KeyCombo, backward: Bool)? {
        for binding in bindings {
            guard binding.action == .showSwitcher,
                  let combo = binding.keyCombo,
                  !combo.modifiers.isEmpty,
                  combo.keyCode == keyCode else {
                continue
            }

            // Require exact match on non-shift modifiers
            guard modifiers.withoutShift == combo.modifiers.withoutShift else {
                continue
            }

            if combo.modifiers.contains(.shift) {
                // Binding explicitly includes Shift: match only when Shift is held (forward)
                if modifiers.contains(.shift) {
                    return (combo, false)
                }
            } else {
                // Binding does not include Shift: Shift acts as reverse-cycle modifier
                return (combo, modifiers.contains(.shift))
            }
        }
        return nil
    }
}
