import HapiClient
import HapiUI
import SwiftUI
import UIKit

/// App-side mapping of the persisted `ThemeMode` (HapiClient, SwiftUI-free)
/// onto SwiftUI: the HapiUI palette RootView injects and the
/// `preferredColorScheme` override that keeps system chrome (bars, sheets,
/// system-colored surfaces) in step with an explicit choice.
extension ThemeMode {
    /// `nil` = follow the system; explicit modes force the matching scheme
    /// (OLED is a dark variant). Celestial RPG is a starry-night skin so it
    /// defaults to dark in `.system` mode unless the user explicitly picks Light.
    var preferredColorScheme: ColorScheme? {
        preferredColorScheme(for: .default)
    }

    func preferredColorScheme(for skin: ThemeSkin) -> ColorScheme? {
        switch self {
        case .system: return skin.prefersDarkInSystemMode ? .dark : nil
        case .light: return .light
        case .dark, .oled: return .dark
        }
    }

    /// The HapiUI palette for this mode and visual skin under the current
    /// system scheme: `.system` follows it (except dark-first skins which favor
    /// their signature night/tactical look), explicit modes override, OLED =
    /// dark palette on pure black.
    func hapiTheme(systemColorScheme: ColorScheme, skin: ThemeSkin = .default) -> HapiTheme {
        let effectiveSystemDark = (self == .system && skin.prefersDarkInSystemMode) ? true : (systemColorScheme == .dark)
        switch (skin, resolvedAppearance(systemIsDark: effectiveSystemDark)) {
        case (.default, .light): return .light
        case (.default, .dark): return .dark
        case (.default, .oled): return .oled
        case (.animePop, .light): return .animePopLight
        case (.animePop, .dark): return .animePopDark
        case (.animePop, .oled): return .animePopOled
        case (.celestialRpg, .light): return .celestialLight
        case (.celestialRpg, .dark): return .celestialDark
        case (.celestialRpg, .oled): return .celestialOled
        case (.cozyPixel, .light): return .cozyPixelLight
        case (.cozyPixel, .dark): return .cozyPixelDark
        case (.cozyPixel, .oled): return .cozyPixelOled
        case (.retroPixel, .light): return .retroPixelLight
        case (.retroPixel, .dark): return .retroPixelDark
        case (.retroPixel, .oled): return .retroPixelOled
        case (.cyberMecha, .light): return .cyberMechaLight
        case (.cyberMecha, .dark): return .cyberMechaDark
        case (.cyberMecha, .oled): return .cyberMechaOled
        case (.sakuraShrine, .light): return .sakuraLight
        case (.sakuraShrine, .dark): return .sakuraDark
        case (.sakuraShrine, .oled): return .sakuraOled
        case (.forestTales, .light): return .forestLight
        case (.forestTales, .dark): return .forestDark
        case (.forestTales, .oled): return .forestOled
        case (.oceanDepths, .light): return .oceanLight
        case (.oceanDepths, .dark): return .oceanDark
        case (.oceanDepths, .oled): return .oceanOled
        case (.sunsetArcade, .light): return .sunsetLight
        case (.sunsetArcade, .dark): return .sunsetDark
        case (.sunsetArcade, .oled): return .sunsetOled
        case (.frostAurora, .light): return .auroraLight
        case (.frostAurora, .dark): return .auroraDark
        case (.frostAurora, .oled): return .auroraOled
        case (.royalObsidian, .light): return .obsidianLight
        case (.royalObsidian, .dark): return .obsidianDark
        case (.royalObsidian, .oled): return .obsidianOled
        case (.eyeCarePaper, .light): return .eyeCarePaperLight
        case (.eyeCarePaper, .dark): return .eyeCarePaperDark
        case (.eyeCarePaper, .oled): return .eyeCarePaperOled
        case (.eyeCareSage, .light): return .eyeCareSageLight
        case (.eyeCareSage, .dark): return .eyeCareSageDark
        case (.eyeCareSage, .oled): return .eyeCareSageOled
        case (.phantomCrimson, .light): return .phantomCrimsonLight
        case (.phantomCrimson, .dark): return .phantomCrimsonDark
        case (.phantomCrimson, .oled): return .phantomCrimsonOled
        case (.inkWuxia, .light): return .inkWuxiaLight
        case (.inkWuxia, .dark): return .inkWuxiaDark
        case (.inkWuxia, .oled): return .inkWuxiaOled
        case (.hollowAbyss, .light): return .hollowAbyssLight
        case (.hollowAbyss, .dark): return .hollowAbyssDark
        case (.hollowAbyss, .oled): return .hollowAbyssOled
        case (.candySwitch, .light): return .candySwitchLight
        case (.candySwitch, .dark): return .candySwitchDark
        case (.candySwitch, .oled): return .candySwitchOled
        case (.synthwave, .light): return .synthwaveLight
        case (.synthwave, .dark): return .synthwaveDark
        case (.synthwave, .oled): return .synthwaveOled
        case (.vaultPhosphor, .light): return .vaultPhosphorLight
        case (.vaultPhosphor, .dark): return .vaultPhosphorDark
        case (.vaultPhosphor, .oled): return .vaultPhosphorOled
        }
    }

    var label: String {
        switch self {
        case .system: return String(localized: "Follow system")
        case .light: return String(localized: "Light")
        case .dark: return String(localized: "Dark")
        case .oled: return String(localized: "OLED black")
        }
    }
}

extension ThemeSkin {
    enum Category: String, CaseIterable, Identifiable {
        case all
        case game
        case nature
        case eyeCare

        var id: String { rawValue }

        var label: String {
            switch self {
            case .all: return String(localized: "All")
            case .game: return String(localized: "Game")
            case .nature: return String(localized: "Nature")
            case .eyeCare: return String(localized: "Eye Care")
            }
        }
    }

    var category: Category {
        switch self {
        case .default, .eyeCarePaper, .eyeCareSage:
            return .eyeCare
        case .sakuraShrine, .forestTales, .oceanDepths, .sunsetArcade, .frostAurora, .royalObsidian:
            return .nature
        case .animePop, .celestialRpg, .cozyPixel, .retroPixel, .cyberMecha,
             .phantomCrimson, .inkWuxia, .hollowAbyss, .candySwitch, .synthwave, .vaultPhosphor:
            return .game
        }
    }

    var prefersDarkInSystemMode: Bool {
        switch self {
        case .celestialRpg, .cyberMecha, .royalObsidian,
             .phantomCrimson, .hollowAbyss, .synthwave, .vaultPhosphor:
            return true
        default:
            return false
        }
    }

    var label: String {
        switch self {
        case .default: return String(localized: "Default")
        case .animePop: return String(localized: "Anime Pop")
        case .celestialRpg: return String(localized: "Celestial RPG")
        case .cozyPixel: return String(localized: "Cozy Tavern")
        case .retroPixel: return String(localized: "Retro Pixel")
        case .cyberMecha: return String(localized: "Neon Mecha")
        case .sakuraShrine: return String(localized: "Sakura Shrine")
        case .forestTales: return String(localized: "Forest Tales")
        case .oceanDepths: return String(localized: "Ocean Depths")
        case .sunsetArcade: return String(localized: "Sunset Arcade")
        case .frostAurora: return String(localized: "Frost Aurora")
        case .royalObsidian: return String(localized: "Royal Obsidian")
        case .eyeCarePaper: return String(localized: "Warm Paper")
        case .eyeCareSage: return String(localized: "Sage Eye Care")
        case .phantomCrimson: return String(localized: "Phantom Crimson")
        case .inkWuxia: return String(localized: "Ink Wuxia")
        case .hollowAbyss: return String(localized: "Hollow Abyss")
        case .candySwitch: return String(localized: "Candy Switch")
        case .synthwave: return String(localized: "Synthwave")
        case .vaultPhosphor: return String(localized: "Vault Phosphor")
        }
    }

    var subtitle: String {
        switch self {
        case .default: return String(localized: "Clean native iOS")
        case .animePop: return String(localized: "Sky-blue glow & coral pop accents")
        case .celestialRpg: return String(localized: "Starry nebula night & champagne gold")
        case .cozyPixel: return String(localized: "Warm parchment & lantern amber")
        case .retroPixel: return String(localized: "Handheld mint-sage & retro matrix")
        case .cyberMecha: return String(localized: "Obsidian slate & cyan-orange glow")
        case .sakuraShrine: return String(localized: "Soft blush sakura & moonlit plum")
        case .forestTales: return String(localized: "Sunlit emerald meadow & firefly glow")
        case .oceanDepths: return String(localized: "Marine seafoam & abyssal aqua")
        case .sunsetArcade: return String(localized: "Warm apricot dusk & twilight coral")
        case .frostAurora: return String(localized: "Glacial mist & northern lights")
        case .royalObsidian: return String(localized: "Velvet charcoal & burnished gold")
        case .eyeCarePaper: return String(localized: "Kindle warm paper & low blue light")
        case .eyeCareSage: return String(localized: "Soothing sage green for long reading")
        case .phantomCrimson: return String(localized: "Persona bold crimson & velvet charcoal")
        case .inkWuxia: return String(localized: "Celadon mountains & cinnabar seal")
        case .hollowAbyss: return String(localized: "Moonlit void & pale soul silver")
        case .candySwitch: return String(localized: "Strawberry cream & mint macaron")
        case .synthwave: return String(localized: "Outrun ultraviolet, magenta & cyan")
        case .vaultPhosphor: return String(localized: "Retro bunker phosphor green & amber")
        }
    }
}

// MARK: - Unified Screen & Sheet Skin Helpers

/// Applies the active skin's full-bleed atmospheric backdrop to secondary
/// Lists, Forms, and ScrollViews while leaving Default mode untouched.
private struct HapiScreenSkinBackgroundModifier: ViewModifier {
    @Environment(\.hapiTheme) private var theme

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(theme.hasCustomSkin ? .hidden : .automatic)
            .background {
                HapiCanvasBackground()
                    .opacity(theme.hasCustomSkin ? 1 : 0)
                    .ignoresSafeArea()
            }
    }
}

/// Propagates the active theme's `preferredColorScheme` (including dark-first
/// skins like Celestial RPG / Phantom Crimson) into presented sheets/popovers.
private struct HapiSheetAppearanceModifier: ViewModifier {
    @Environment(ThemePrefs.self) private var themePrefs

    func body(content: Content) -> some View {
        content
            .preferredColorScheme(themePrefs.mode.preferredColorScheme(for: themePrefs.skin))
    }
}

extension View {
    func hapiScreenSkinBackground() -> some View {
        modifier(HapiScreenSkinBackgroundModifier())
    }

    func hapiSheetAppearance() -> some View {
        modifier(HapiSheetAppearanceModifier())
    }
}

// MARK: - Native Haptic Feedback

@MainActor
enum HapiHaptics {
    static func light() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func medium() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}
