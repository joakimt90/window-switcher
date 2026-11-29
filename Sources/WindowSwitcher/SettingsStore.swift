import Combine
import Foundation

enum DisplayScope: String, Codable, CaseIterable, Equatable {
    case allDisplays
    case activeDisplay

    var label: String {
        switch self {
        case .allDisplays: return "All displays"
        case .activeDisplay: return "Active display only"
        }
    }
}

enum ModifierReleaseBehavior: String, Codable, CaseIterable, Equatable {
    case switchToSelected
    case keepPanelOpen

    var label: String {
        switch self {
        case .switchToSelected: return "Switch to selected window"
        case .keepPanelOpen: return "Keep panel open"
        }
    }
}

enum AppSortOrder: String, Codable, CaseIterable, Equatable {
    case lastUsed
    case launchOrderNewestFirst
    case launchOrderOldestFirst
    case appNameAscending
    case appNameDescending

    var label: String {
        switch self {
        case .lastUsed: return "Last used"
        case .launchOrderNewestFirst: return "Launch order, newest first"
        case .launchOrderOldestFirst: return "Launch order, oldest first"
        case .appNameAscending: return "App name A to Z"
        case .appNameDescending: return "App name Z to A"
        }
    }
}

enum TrackpadGesture: String, Codable, CaseIterable, Equatable {
    case disabled
    case threeFingerVertical
    case fourFingerVertical

    var label: String {
        switch self {
        case .disabled: return "Disabled"
        case .threeFingerVertical: return "Three-finger vertical swipe"
        case .fourFingerVertical: return "Four-finger vertical swipe"
        }
    }

    var fingerCount: Int {
        switch self {
        case .disabled: return 0
        case .threeFingerVertical: return 3
        case .fourFingerVertical: return 4
        }
    }
}

/// Application scope for a trigger profile (C04): which apps' windows a session covers.
enum AppScope: String, Codable, CaseIterable, Equatable {
    case all
    case currentApp
    case otherApps

    var label: String {
        switch self {
        case .all: return "All applications"
        case .currentApp: return "Current application"
        case .otherApps: return "Other applications"
        }
    }
}

/// Ordering rule for suspended (minimized or hidden) windows (C07).
enum MinimizedPlacement: String, Codable, CaseIterable, Equatable {
    case natural
    case moveToEnd

    var label: String {
        switch self {
        case .natural: return "Natural order"
        case .moveToEnd: return "Move to end"
        }
    }
}

enum SwitcherAppearance: String, Codable, CaseIterable {
    case system
    case light
    case dark

    var label: String { rawValue.capitalized }
}

enum SwitcherPanelSize: String, Codable, CaseIterable {
    case small
    case medium
    case large
    case auto

    var label: String { rawValue.capitalized }

    /// Fixed scale for the explicit sizes; `.auto` resolves through `scale(windowCount:)`.
    var scale: CGFloat {
        switch self {
        case .small: return 0.85
        case .medium: return 1
        case .large: return 1.15
        case .auto: return 1
        }
    }

    /// Auto sizing (B05): fewer windows render larger tiles; scale adapts to session
    /// content so the panel never extends past the usable display.
    func scale(windowCount: Int) -> CGFloat {
        guard self == .auto else { return scale }
        switch windowCount {
        case ...6: return 1.15
        case ...18: return 1.0
        default: return 0.85
        }
    }
}

/// Panel presentation modes (B01–B03). Grouped Windows stays the default; the
/// ungrouped flat grid, an app-icon strip and a compact title list are the modes.
enum PresentationMode: String, Codable, CaseIterable, Equatable {
    case groupedWindows
    case windowGrid
    case applicationIcons
    case titles

    var label: String {
        switch self {
        case .groupedWindows: return "Grouped Windows"
        case .windowGrid: return "Window Grid"
        case .applicationIcons: return "Application Icons"
        case .titles: return "Titles"
        }
    }

    var usesGroupedColumns: Bool { self == .groupedWindows }
}

/// Which display hosts the panel (B07).
enum DisplayPlacement: String, Codable, CaseIterable, Equatable {
    case activeDisplay
    case pointerDisplay
    case primaryDisplay

    var label: String {
        switch self {
        case .activeDisplay: return "Active display"
        case .pointerDisplay: return "Pointer display"
        case .primaryDisplay: return "Primary display"
        }
    }
}

/// What text a row/tile shows (B08).
enum TitleDisplay: String, Codable, CaseIterable, Equatable {
    case windowTitle
    case appName
    case both

    var label: String {
        switch self {
        case .windowTitle: return "Window title"
        case .appName: return "App name"
        case .both: return "Title and app name"
        }
    }
}

/// Persisted user configuration for WindowSwitcher (stored in UserDefaults).
struct SwitcherSettings: Codable, Equatable {
    var groupByApp: Bool = true
    var maxStackRows: Int = 6
    var showMinimized: Bool = true
    var displayScope: DisplayScope = .allDisplays
    var modifierReleaseBehavior: ModifierReleaseBehavior = .switchToSelected
    var shortcutSlot1: ShortcutBinding? = .defaultOptionTab
    var shortcutSlot2: ShortcutBinding? = nil
    var ignoredBundleIdentifiers: [String] = []
    var sortOrder: AppSortOrder = .lastUsed
    var trackpadGesture: TrackpadGesture = .disabled
    var appearance: SwitcherAppearance = .system
    var panelSize: SwitcherPanelSize = .medium
    var showWindowlessApps: Bool = false
    var minimizedPlacement: MinimizedPlacement = .natural
    var presentationMode: PresentationMode = .groupedWindows
    var displayPlacement: DisplayPlacement = .activeDisplay
    var titleDisplay: TitleDisplay = .windowTitle
    var showStateIndicators: Bool = true

    static let `default` = SwitcherSettings()

    var activeShortcuts: [ShortcutBinding] {
        [shortcutSlot1, shortcutSlot2].compactMap { $0 }
    }

    enum CodingKeys: String, CodingKey {
        case groupByApp
        case maxStackRows
        case showMinimized
        case displayScope
        case modifierReleaseBehavior
        case shortcutSlot1
        case shortcutSlot2
        case ignoredBundleIdentifiers
        case sortOrder
        case trackpadGesture
        case appearance
        case panelSize
        case showWindowlessApps
        case minimizedPlacement
        case presentationMode
        case displayPlacement
        case titleDisplay
        case showStateIndicators
    }

    init(
        groupByApp: Bool = true,
        maxStackRows: Int = 6,
        showMinimized: Bool = true,
        displayScope: DisplayScope = .allDisplays,
        modifierReleaseBehavior: ModifierReleaseBehavior = .switchToSelected,
        shortcutSlot1: ShortcutBinding? = .defaultOptionTab,
        shortcutSlot2: ShortcutBinding? = nil,
        ignoredBundleIdentifiers: [String] = [],
        sortOrder: AppSortOrder = .lastUsed,
        trackpadGesture: TrackpadGesture = .disabled,
        appearance: SwitcherAppearance = .system,
        panelSize: SwitcherPanelSize = .medium,
        showWindowlessApps: Bool = false,
        minimizedPlacement: MinimizedPlacement = .natural,
        presentationMode: PresentationMode = .groupedWindows,
        displayPlacement: DisplayPlacement = .activeDisplay,
        titleDisplay: TitleDisplay = .windowTitle,
        showStateIndicators: Bool = true
    ) {
        self.groupByApp = groupByApp
        self.maxStackRows = max(1, maxStackRows)
        self.showMinimized = showMinimized
        self.displayScope = displayScope
        self.modifierReleaseBehavior = modifierReleaseBehavior
        self.shortcutSlot1 = shortcutSlot1
        self.shortcutSlot2 = shortcutSlot2
        self.ignoredBundleIdentifiers = ignoredBundleIdentifiers
        self.sortOrder = sortOrder
        self.trackpadGesture = trackpadGesture
        self.appearance = appearance
        self.panelSize = panelSize
        self.showWindowlessApps = showWindowlessApps
        self.minimizedPlacement = minimizedPlacement
        self.presentationMode = presentationMode
        self.displayPlacement = displayPlacement
        self.titleDisplay = titleDisplay
        self.showStateIndicators = showStateIndicators
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = SwitcherSettings.default
        self.groupByApp = try container.decodeIfPresent(Bool.self, forKey: .groupByApp) ?? defaults.groupByApp
        let rawRows = try container.decodeIfPresent(Int.self, forKey: .maxStackRows) ?? defaults.maxStackRows
        self.maxStackRows = max(1, rawRows)
        self.showMinimized = try container.decodeIfPresent(Bool.self, forKey: .showMinimized) ?? defaults.showMinimized
        self.displayScope = try container.decodeIfPresent(DisplayScope.self, forKey: .displayScope) ?? defaults.displayScope
        self.modifierReleaseBehavior = try container.decodeIfPresent(ModifierReleaseBehavior.self, forKey: .modifierReleaseBehavior) ?? defaults.modifierReleaseBehavior
        if container.contains(.shortcutSlot1) {
            self.shortcutSlot1 = try container.decodeIfPresent(ShortcutBinding.self, forKey: .shortcutSlot1)
        } else {
            self.shortcutSlot1 = defaults.shortcutSlot1
        }
        self.shortcutSlot2 = try container.decodeIfPresent(ShortcutBinding.self, forKey: .shortcutSlot2)
        self.ignoredBundleIdentifiers = try container.decodeIfPresent([String].self, forKey: .ignoredBundleIdentifiers) ?? defaults.ignoredBundleIdentifiers
        self.sortOrder = try container.decodeIfPresent(AppSortOrder.self, forKey: .sortOrder) ?? defaults.sortOrder
        self.trackpadGesture = try container.decodeIfPresent(TrackpadGesture.self, forKey: .trackpadGesture) ?? defaults.trackpadGesture
        self.appearance = (try? container.decode(SwitcherAppearance.self, forKey: .appearance)) ?? defaults.appearance
        self.panelSize = (try? container.decode(SwitcherPanelSize.self, forKey: .panelSize)) ?? defaults.panelSize
        self.showWindowlessApps = try container.decodeIfPresent(Bool.self, forKey: .showWindowlessApps) ?? defaults.showWindowlessApps
        self.minimizedPlacement = (try? container.decode(MinimizedPlacement.self, forKey: .minimizedPlacement)) ?? defaults.minimizedPlacement
        // Presentation migration: saved grouped/ungrouped layouts map onto the new
        // mode enum without changing the user's stored behaviour.
        if container.contains(.presentationMode),
           let decoded = try? container.decode(PresentationMode.self, forKey: .presentationMode) {
            self.presentationMode = decoded
        } else {
            self.presentationMode = self.groupByApp ? .groupedWindows : .windowGrid
        }
        self.displayPlacement = (try? container.decode(DisplayPlacement.self, forKey: .displayPlacement)) ?? defaults.displayPlacement
        self.titleDisplay = (try? container.decode(TitleDisplay.self, forKey: .titleDisplay)) ?? defaults.titleDisplay
        self.showStateIndicators = try container.decodeIfPresent(Bool.self, forKey: .showStateIndicators) ?? defaults.showStateIndicators
    }
}

/// Legacy Phase 1 `settings.json` payload used only for one-time migration into UserDefaults.
private struct LegacySettingsJSON: Decodable {
    var groupByApp: Bool?
    var scope: String?
    var showMinimized: Bool?
    var maxStackRows: Int?
}

/// Manages persisted settings in UserDefaults with a one-time migration from legacy `settings.json`.
@MainActor
final class SettingsStore: ObservableObject {
    @Published var gestureUnavailable = false
    @Published var settings: SwitcherSettings {
        didSet {
            if oldValue != settings {
                persistToDefaults()
            }
        }
    }

    private let defaults: UserDefaults
    private static let settingsKey = "WindowSwitcher.settings.v2"
    private static let migratedFlagKey = "WindowSwitcher.didMigrateLegacySettingsJSON"

    init(defaults: UserDefaults = .standard, legacyJSONURL: URL? = nil) {
        self.defaults = defaults

        let resolvedLegacyURL = legacyJSONURL ?? Self.defaultLegacyJSONURL()
        var initial = Self.loadFromDefaults(defaults) ?? .default

        if !defaults.bool(forKey: Self.migratedFlagKey) {
            defaults.set(true, forKey: Self.migratedFlagKey)
            if FileManager.default.fileExists(atPath: resolvedLegacyURL.path),
               let migrated = Self.migrateLegacyJSON(at: resolvedLegacyURL, base: initial) {
                initial = migrated
            }
            self.settings = initial
            persistToDefaults()
        } else {
            self.settings = initial
        }
    }

    private static func defaultLegacyJSONURL() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("WindowSwitcher", isDirectory: true)
            .appendingPathComponent("settings.json", isDirectory: false)
    }

    private static func loadFromDefaults(_ defaults: UserDefaults) -> SwitcherSettings? {
        guard let data = defaults.data(forKey: settingsKey) else {
            return nil
        }
        return try? JSONDecoder().decode(SwitcherSettings.self, from: data)
    }

    private static func migrateLegacyJSON(at url: URL, base: SwitcherSettings) -> SwitcherSettings? {
        guard let data = try? Data(contentsOf: url),
              let legacy = try? JSONDecoder().decode(LegacySettingsJSON.self, from: data) else {
            return nil
        }
        var updated = base
        if let groupByApp = legacy.groupByApp {
            updated.groupByApp = groupByApp
        }
        if let showMinimized = legacy.showMinimized {
            updated.showMinimized = showMinimized
        }
        if let maxStackRows = legacy.maxStackRows {
            updated.maxStackRows = max(1, maxStackRows)
        }
        if let scope = legacy.scope {
            if scope.lowercased().contains("active") {
                updated.displayScope = .activeDisplay
            } else {
                updated.displayScope = .allDisplays
            }
        }
        return updated
    }

    private func persistToDefaults() {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: Self.settingsKey)
        }
    }

    func addIgnoredBundleID(_ bundleID: String) {
        let trimmed = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !settings.ignoredBundleIdentifiers.contains(trimmed) else { return }
        settings.ignoredBundleIdentifiers.append(trimmed)
    }

    func removeIgnoredBundleID(_ bundleID: String) {
        settings.ignoredBundleIdentifiers.removeAll { $0 == bundleID }
    }
}
