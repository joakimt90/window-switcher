import Carbon.HIToolbox
import CoreGraphics
import Foundation

/// Modifier flags relevant to global shortcuts.
struct KeyModifiers: OptionSet, Codable, Hashable {
    let rawValue: UInt64

    static let command = KeyModifiers(rawValue: 1 << 0)
    static let option  = KeyModifiers(rawValue: 1 << 1)
    static let control = KeyModifiers(rawValue: 1 << 2)
    static let shift   = KeyModifiers(rawValue: 1 << 3)

    init(rawValue: UInt64) {
        self.rawValue = rawValue
    }

    init(cgFlags: CGEventFlags) {
        var mods: KeyModifiers = []
        if cgFlags.contains(.maskCommand) { mods.insert(.command) }
        if cgFlags.contains(.maskAlternate) { mods.insert(.option) }
        if cgFlags.contains(.maskControl) { mods.insert(.control) }
        if cgFlags.contains(.maskShift) { mods.insert(.shift) }
        self = mods
    }

    var withoutShift: KeyModifiers {
        subtracting(.shift)
    }

    var displaySymbols: String {
        var result = ""
        if contains(.control) { result += "⌃" }
        if contains(.option)  { result += "⌥" }
        if contains(.shift)   { result += "⇧" }
        if contains(.command) { result += "⌘" }
        return result
    }
}

/// A keyboard shortcut composed of one or more modifiers plus a key code.
struct KeyCombo: Codable, Equatable, Hashable {
    var keyCode: UInt16
    var modifiers: KeyModifiers

    static let optionTab = KeyCombo(keyCode: UInt16(kVK_Tab), modifiers: [.option])

    var displayString: String {
        modifiers.displaySymbols + KeyCodeDisplay.name(for: keyCode)
    }
}

/// Extensible trigger model (currently key combo; designed to accommodate gestures later).
enum ShortcutTrigger: Codable, Equatable, Hashable {
    case keyCombo(KeyCombo)
}

/// Extensible action model (currently showSwitcher; designed to accommodate overview later).
enum ShortcutAction: String, Codable, Equatable, Hashable {
    case showSwitcher
}

/// A configured shortcut binding pairing a trigger with an action.
struct ShortcutBinding: Codable, Equatable, Hashable {
    var trigger: ShortcutTrigger
    var action: ShortcutAction

    static let defaultOptionTab = ShortcutBinding(
        trigger: .keyCombo(.optionTab),
        action: .showSwitcher
    )

    var keyCombo: KeyCombo? {
        switch trigger {
        case .keyCombo(let combo):
            return combo
        }
    }
}

enum ShortcutValidationError: Equatable, LocalizedError {
    case missingModifier
    case duplicateShortcut

    var errorDescription: String? {
        switch self {
        case .missingModifier:
            return "Include at least one modifier key (⌃, ⌥, ⇧, or ⌘)."
        case .duplicateShortcut:
            return "Already used by the other shortcut slot."
        }
    }
}

enum ShortcutValidator {
    static func validate(_ combo: KeyCombo, otherSlot: ShortcutBinding?) -> ShortcutValidationError? {
        if combo.modifiers.isEmpty {
            return .missingModifier
        }

        if let otherCombo = otherSlot?.keyCombo,
           otherCombo.keyCode == combo.keyCode,
           otherCombo.modifiers.withoutShift == combo.modifiers.withoutShift {
            return .duplicateShortcut
        }

        return nil
    }
}

enum KeyCodeDisplay {
    static func name(for keyCode: UInt16) -> String {
        switch Int(keyCode) {
        case kVK_Tab: return "Tab"
        case kVK_Space: return "Space"
        case kVK_Return: return "Return"
        case kVK_Escape: return "Esc"
        case kVK_Delete: return "⌫"
        case kVK_ForwardDelete: return "⌦"
        case kVK_LeftArrow: return "←"
        case kVK_RightArrow: return "→"
        case kVK_UpArrow: return "↑"
        case kVK_DownArrow: return "↓"
        case kVK_ANSI_Grave: return "`"
        case kVK_ANSI_Minus: return "-"
        case kVK_ANSI_Equal: return "="
        case kVK_ANSI_LeftBracket: return "["
        case kVK_ANSI_RightBracket: return "]"
        case kVK_ANSI_Backslash: return "\\"
        case kVK_ANSI_Semicolon: return ";"
        case kVK_ANSI_Quote: return "'"
        case kVK_ANSI_Comma: return ","
        case kVK_ANSI_Period: return "."
        case kVK_ANSI_Slash: return "/"
        case kVK_ANSI_A: return "A"
        case kVK_ANSI_B: return "B"
        case kVK_ANSI_C: return "C"
        case kVK_ANSI_D: return "D"
        case kVK_ANSI_E: return "E"
        case kVK_ANSI_F: return "F"
        case kVK_ANSI_G: return "G"
        case kVK_ANSI_H: return "H"
        case kVK_ANSI_I: return "I"
        case kVK_ANSI_J: return "J"
        case kVK_ANSI_K: return "K"
        case kVK_ANSI_L: return "L"
        case kVK_ANSI_M: return "M"
        case kVK_ANSI_N: return "N"
        case kVK_ANSI_O: return "O"
        case kVK_ANSI_P: return "P"
        case kVK_ANSI_Q: return "Q"
        case kVK_ANSI_R: return "R"
        case kVK_ANSI_S: return "S"
        case kVK_ANSI_T: return "T"
        case kVK_ANSI_U: return "U"
        case kVK_ANSI_V: return "V"
        case kVK_ANSI_W: return "W"
        case kVK_ANSI_X: return "X"
        case kVK_ANSI_Y: return "Y"
        case kVK_ANSI_Z: return "Z"
        case kVK_ANSI_0: return "0"
        case kVK_ANSI_1: return "1"
        case kVK_ANSI_2: return "2"
        case kVK_ANSI_3: return "3"
        case kVK_ANSI_4: return "4"
        case kVK_ANSI_5: return "5"
        case kVK_ANSI_6: return "6"
        case kVK_ANSI_7: return "7"
        case kVK_ANSI_8: return "8"
        case kVK_ANSI_9: return "9"
        case kVK_F1: return "F1"
        case kVK_F2: return "F2"
        case kVK_F3: return "F3"
        case kVK_F4: return "F4"
        case kVK_F5: return "F5"
        case kVK_F6: return "F6"
        case kVK_F7: return "F7"
        case kVK_F8: return "F8"
        case kVK_F9: return "F9"
        case kVK_F10: return "F10"
        case kVK_F11: return "F11"
        case kVK_F12: return "F12"
        default: return "Key(\(keyCode))"
        }
    }
}
