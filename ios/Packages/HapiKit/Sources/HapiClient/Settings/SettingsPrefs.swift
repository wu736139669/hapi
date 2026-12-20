import Foundation
import HapiProtocol
import Observation

/// Theme choice (web `ThemeMode` twin; Android
/// `feature/settings/ThemePrefs.kt`). ``oled`` is the pure-black variant — it
/// implies dark and maps to the HapiUI `.oled` palette at the app's root.
public enum ThemeMode: String, CaseIterable, Sendable {
    case system
    case light
    case dark
    case oled

    /// Unknown/corrupt stored values degrade to ``system``.
    public init(storageKey: String?) {
        self = storageKey.flatMap(ThemeMode.init(rawValue:)) ?? .system
    }

    public var storageKey: String { rawValue }

    /// The palette this mode resolves to: ``system`` follows the OS
    /// appearance, explicit modes override it.
    public func resolvedAppearance(systemIsDark: Bool) -> ResolvedAppearance {
        switch self {
        case .system: return systemIsDark ? .dark : .light
        case .light: return .light
        case .dark: return .dark
        case .oled: return .oled
        }
    }
}

/// The appearance a ``ThemeMode`` resolves to for a given system scheme.
/// The app maps this to the HapiUI palette (`.light` / `.dark` / `.oled`)
/// and to `preferredColorScheme`; kept SwiftUI-free here so it is testable.
public enum ResolvedAppearance: Equatable, Sendable {
    case light
    case dark
    case oled
}

/// Visual skin choice (orthogonal to light/dark/OLED appearance).
public enum ThemeSkin: String, CaseIterable, Sendable {
    case `default` = "default"
    case animePop = "anime-pop"
    case celestialRpg = "celestial-rpg"
    case cozyPixel = "cozy-pixel"
    case retroPixel = "retro-pixel"
    case cyberMecha = "cyber-mecha"
    case sakuraShrine = "sakura-shrine"
    case forestTales = "forest-tales"
    case oceanDepths = "ocean-depths"
    case sunsetArcade = "sunset-arcade"
    case frostAurora = "frost-aurora"
    case royalObsidian = "royal-obsidian"
    case eyeCarePaper = "eye-care-paper"
    case eyeCareSage = "eye-care-sage"
    case phantomCrimson = "phantom-crimson"
    case inkWuxia = "ink-wuxia"
    case hollowAbyss = "hollow-abyss"
    case candySwitch = "candy-switch"
    case synthwave = "synthwave"
    case vaultPhosphor = "vault-phosphor"

    /// Unknown/corrupt stored values degrade to ``default``.
    public init(storageKey: String?) {
        self = storageKey.flatMap(ThemeSkin.init(rawValue:)) ?? .default
    }

    public var storageKey: String { rawValue }
}

/// App language choice (web `Locale` twin plus a follow-system default).
///
/// A-M5 wires the selection to an `AppleLanguages` override at the app layer
/// (explicit picks pin the app locale, ``system`` removes the override);
/// this type only persists the choice.
public enum AppLanguage: String, CaseIterable, Sendable {
    case system = "system"
    case english = "en"
    case simplifiedChinese = "zh-Hans"
    case russian = "ru"

    /// Unknown/corrupt/absent stored values degrade to ``system``.
    public init(storageKey: String?) {
        self = storageKey.flatMap(AppLanguage.init(rawValue:)) ?? .system
    }

    public var storageKey: String { rawValue }

    /// Explicit language names are shown in their own language (standard
    /// picker convention). ``system``'s label is UI copy — the app layer
    /// localizes it at the display point (this package stays language-free).
    public var displayName: String {
        switch self {
        case .system: return "Follow system"
        case .english: return "English"
        case .simplifiedChinese: return "简体中文"
        case .russian: return "Русский"
        }
    }
}

/// Appearance persistence over `UserDefaults` (app-wide, like the Android
/// `hapi_prefs` DataStore). Read at the app root to drive the HapiUI palette,
/// written by the settings screen; unreadable values degrade to defaults.
@MainActor @Observable
public final class ThemePrefs {
    public private(set) var mode: ThemeMode
    public private(set) var skin: ThemeSkin

    // `let` storage is inert under @Observable (no annotation needed).
    private let defaults: UserDefaults

    public static let modeKey = "settings.themeMode"
    public static let skinKey = "settings.themeSkin"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.mode = ThemeMode(storageKey: defaults.string(forKey: Self.modeKey))
        self.skin = ThemeSkin(storageKey: defaults.string(forKey: Self.skinKey))
    }

    public func setMode(_ mode: ThemeMode) {
        self.mode = mode
        defaults.set(mode.storageKey, forKey: Self.modeKey)
    }

    public func setSkin(_ skin: ThemeSkin) {
        self.skin = skin
        defaults.set(skin.storageKey, forKey: Self.skinKey)
    }
}

/// Language persistence over `UserDefaults` (persist-only until M5).
@MainActor @Observable
public final class LanguagePrefs {
    public private(set) var language: AppLanguage

    private let defaults: UserDefaults

    public static let languageKey = "settings.appLanguage"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.language = AppLanguage(storageKey: defaults.string(forKey: Self.languageKey))
    }

    public func setLanguage(_ language: AppLanguage) {
        self.language = language
        defaults.set(language.storageKey, forKey: Self.languageKey)
    }
}

/// App icon badge preference (web `useAppBadgePreference` twin). Defaults to
/// on; the system permission still decides whether the badge is painted.
@MainActor @Observable
public final class AppBadgePrefs {
    public static let enabledKey = "settings.appIconBadge"

    public private(set) var enabled: Bool

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.enabled = defaults.object(forKey: Self.enabledKey) as? Bool ?? true
    }

    public func setEnabled(_ enabled: Bool) {
        self.enabled = enabled
        defaults.set(enabled, forKey: Self.enabledKey)
    }
}

/// Chat reading/transcript preferences persisted in `UserDefaults`.
@MainActor @Observable
public final class ReadingPrefs {
    public private(set) var autoExpandReasoning: Bool

    private let defaults: UserDefaults

    public static let autoExpandReasoningKey = "settings.autoExpandReasoning"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.autoExpandReasoning = defaults.bool(forKey: Self.autoExpandReasoningKey)
    }

    public func setAutoExpandReasoning(_ enabled: Bool) {
        autoExpandReasoning = enabled
        defaults.set(enabled, forKey: Self.autoExpandReasoningKey)
    }
}

/// Per-device push event filter persisted in `UserDefaults`. Sent to each
/// paired hub on `POST /api/devices/register`; unreadable/absent storage
/// degrades to all categories enabled.
@MainActor @Observable
public final class PushNotificationPrefs {
    public private(set) var preferences: PushNotificationPreferences

    private let defaults: UserDefaults

    public static let preferencesKey = "settings.pushPreferences"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.preferencesKey),
           let decoded = try? JSONDecoder().decode(PushNotificationPreferences.self, from: data) {
            self.preferences = decoded
        } else {
            self.preferences = .allEnabled
        }
    }

    public func setPreferences(_ preferences: PushNotificationPreferences) {
        guard self.preferences != preferences else { return }
        self.preferences = preferences
        if let encoded = try? JSONEncoder().encode(preferences) {
            defaults.set(encoded, forKey: Self.preferencesKey)
        }
    }
}
