import Carbon.HIToolbox
import CoreGraphics
import Foundation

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

    /// Foreground-app trigger exception (C09): when true, shortcut presses pass
    /// through untouched so native input keeps working (e.g. inside a VM).
    var isTriggerSuppressed: (() -> Bool)?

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
        eventTap != nil
    }

    func updateBindings(_ newBindings: [ShortcutBinding]) {
        self.bindings = newBindings
    }

    // MARK: - Pure routing decisions (unit-testable)

    /// Evaluates a key-down against the active bindings and switcher session.
    /// When `triggerSuppressed` (foreground exception) a binding match degrades to
    /// pass-through so the shortcut keeps its native meaning (C09).
    func keyDownDecision(keyCode: UInt16, modifiers: KeyModifiers, triggerSuppressed: Bool = false) -> KeyDownDecision {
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
            case kVK_Return, kVK_ANSI_KeypadEnter:
                return .confirm
            case kVK_Escape:
                return .cancel
            default:
                break
            }
        }

        return .passThrough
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
        case .navigate, .confirm, .cancel:
            swallowedKeyCodes.insert(keyCode)
        case .passThrough:
            break
        }
    }

    @discardableResult
    func start() -> Bool {
        if eventTap != nil {
            return true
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
        onTapStatusChanged?(true)
        return true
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
                onModifiersReleased?()
            }
            return Unmanaged.passUnretained(event)

        case .keyDown:
            let suppressed = isTriggerSuppressed?() ?? false
            let decision = keyDownDecision(keyCode: keyCode, modifiers: mods, triggerSuppressed: suppressed)
            applySessionState(onKeyDown: keyCode, decision: decision)
            switch decision {
            case .activateOrCycle(let backward, _):
                if let match = matchBinding(keyCode: keyCode, modifiers: mods) {
                    onActivateOrCycle?(backward, match.combo)
                } else {
                    onActivateOrCycle?(backward, KeyCombo(keyCode: keyCode, modifiers: mods.withoutShift))
                }
                return nil
            case .navigate(let direction):
                onNavigate?(direction)
                return nil
            case .confirm:
                onConfirm?()
                return nil
            case .cancel:
                onCancel?()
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
