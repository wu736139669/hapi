import SwiftUI

/// Semantic color tokens for the HAPI rendering components.
///
/// Three fixed palettes are provided: `.light`, `.dark`, and `.oled`
/// (dark with pure-black backgrounds for OLED displays). The app injects
/// the palette via the environment (`.hapiTheme(_:)`); components read it
/// through `@Environment(\.hapiTheme)`.
///
/// Deliberately minimal — plain value type, fixed token set, no theming DSL.
public struct HapiTheme: Equatable, Sendable {
    public enum Variant: String, Equatable, Sendable {
        case light
        case dark
        case oled
    }

    public enum Skin: String, Equatable, Sendable {
        case `default`
        case animePop
        case celestialRpg
        case cozyPixel
        case retroPixel
        case cyberMecha
        case sakuraShrine
        case forestTales
        case oceanDepths
        case sunsetArcade
        case frostAurora
        case royalObsidian
        case eyeCarePaper
        case eyeCareSage
        case phantomCrimson
        case inkWuxia
        case hollowAbyss
        case candySwitch
        case synthwave
        case vaultPhosphor
    }

    public enum SurfaceStyle: String, Equatable, Sendable {
        case rounded
        case animePop
        case celestial
        case tavern
        case pixel
        case mecha
        case sakura
        case forest
        case ocean
        case sunset
        case aurora
        case obsidian
        case eyeCare
        case gameAccent
    }

    public var variant: Variant
    public var skin: Skin
    public var surfaceStyle: SurfaceStyle

    // MARK: Core surfaces & text

    public var background: Color
    public var surface: Color
    public var textPrimary: Color
    public var textSecondary: Color
    public var textHint: Color
    public var divider: Color

    // MARK: Semantic accents

    public var accent: Color
    public var accentSecondary: Color
    public var popYellow: Color
    public var popPurple: Color
    public var link: Color
    public var success: Color
    public var warning: Color
    public var danger: Color

    // MARK: Skin chrome

    public var userBubbleStart: Color
    public var userBubbleEnd: Color
    public var userBubbleForeground: Color
    public var userBubbleBorder: Color
    public var cardBorder: Color
    public var glowColor: Color
    public var halftoneColor: Color

    // MARK: Code

    public var codeBackground: Color
    public var codeHeaderBackground: Color
    public var inlineCodeBackground: Color
    public var inlineCodeForeground: Color

    // MARK: Markdown blocks

    public var quoteBar: Color
    public var quoteBackground: Color
    public var tableHeaderBackground: Color

    // MARK: Diff

    public var diffAddedBackground: Color
    public var diffAddedForeground: Color
    public var diffRemovedBackground: Color
    public var diffRemovedForeground: Color
    public var hunkHeaderBackground: Color

    /// True for the `.dark` and `.oled` palettes (drives e.g. the
    /// highlight.js theme choice in `CodeBlockView`).
    public var isDark: Bool { variant != .light }

    /// True when a stylized game skin is active.
    public var hasCustomSkin: Bool { skin != .default }

    // MARK: - Palettes

    public static let light = HapiTheme(
        variant: .light,
        skin: .default,
        surfaceStyle: .rounded,
        background: Color(hapiHex: 0xFFFFFF),
        surface: Color(hapiHex: 0xF6F7F9),
        textPrimary: Color(hapiHex: 0x1C1D22),
        textSecondary: Color(hapiHex: 0x52555E),
        textHint: Color(hapiHex: 0x8A8D96),
        divider: Color(hapiHex: 0xE5E7EB),
        accent: Color(hapiHex: 0x3B82F6),
        accentSecondary: Color(hapiHex: 0x60A5FA),
        popYellow: Color(hapiHex: 0xFFD43B),
        popPurple: Color(hapiHex: 0x8B95F6),
        link: Color(hapiHex: 0x2563EB),
        success: Color(hapiHex: 0x16A34A),
        warning: Color(hapiHex: 0xD97706),
        danger: Color(hapiHex: 0xDC2626),
        userBubbleStart: Color(hapiHex: 0xF6F7F9),
        userBubbleEnd: Color(hapiHex: 0xF6F7F9),
        userBubbleForeground: Color(hapiHex: 0x1C1D22),
        userBubbleBorder: Color(hapiHex: 0xE5E7EB),
        cardBorder: .clear,
        glowColor: .clear,
        halftoneColor: .clear,
        codeBackground: Color(hapiHex: 0xF6F8FA),
        codeHeaderBackground: Color(hapiHex: 0xEEF1F4),
        inlineCodeBackground: Color(hapiHex: 0xEEF1F4),
        inlineCodeForeground: Color(hapiHex: 0x1C1D22),
        quoteBar: Color(hapiHex: 0xD1D5DB),
        quoteBackground: Color(hapiHex: 0xF8F9FB),
        tableHeaderBackground: Color(hapiHex: 0xF2F4F7),
        diffAddedBackground: Color(hapiHex: 0xDDF4E4),
        diffAddedForeground: Color(hapiHex: 0x116329),
        diffRemovedBackground: Color(hapiHex: 0xFFEBE9),
        diffRemovedForeground: Color(hapiHex: 0xA40E26),
        hunkHeaderBackground: Color(hapiHex: 0xF1F8FF)
    )

    public static let dark = HapiTheme(
        variant: .dark,
        skin: .default,
        surfaceStyle: .rounded,
        background: Color(hapiHex: 0x0F1115),
        surface: Color(hapiHex: 0x171A21),
        textPrimary: Color(hapiHex: 0xE8EAED),
        textSecondary: Color(hapiHex: 0xA8ADB8),
        textHint: Color(hapiHex: 0x6E7481),
        divider: Color(hapiHex: 0x2A2E37),
        accent: Color(hapiHex: 0x6C9EFF),
        accentSecondary: Color(hapiHex: 0x93B8FF),
        popYellow: Color(hapiHex: 0xFFD43B),
        popPurple: Color(hapiHex: 0x9BA3FF),
        link: Color(hapiHex: 0x7CA9FF),
        success: Color(hapiHex: 0x3FB950),
        warning: Color(hapiHex: 0xD29922),
        danger: Color(hapiHex: 0xF85149),
        userBubbleStart: Color(hapiHex: 0x171A21),
        userBubbleEnd: Color(hapiHex: 0x171A21),
        userBubbleForeground: Color(hapiHex: 0xE8EAED),
        userBubbleBorder: Color(hapiHex: 0x2A2E37),
        cardBorder: .clear,
        glowColor: .clear,
        halftoneColor: .clear,
        codeBackground: Color(hapiHex: 0x161B22),
        codeHeaderBackground: Color(hapiHex: 0x1F242D),
        inlineCodeBackground: Color(hapiHex: 0x262C36),
        inlineCodeForeground: Color(hapiHex: 0xE8EAED),
        quoteBar: Color(hapiHex: 0x3B4048),
        quoteBackground: Color(hapiHex: 0x14171C),
        tableHeaderBackground: Color(hapiHex: 0x1C2028),
        diffAddedBackground: Color(hapiHex: 0x12261E),
        diffAddedForeground: Color(hapiHex: 0x3FB950),
        diffRemovedBackground: Color(hapiHex: 0x2D1215),
        diffRemovedForeground: Color(hapiHex: 0xF85149),
        hunkHeaderBackground: Color(hapiHex: 0x161F2E)
    )

    /// Dark palette on pure-black backgrounds (OLED power saving).
    public static let oled: HapiTheme = {
        var theme = HapiTheme.dark
        theme.variant = .oled
        theme.background = Color(hapiHex: 0x000000)
        theme.surface = Color(hapiHex: 0x0A0A0C)
        theme.userBubbleStart = Color(hapiHex: 0x0A0A0C)
        theme.userBubbleEnd = Color(hapiHex: 0x0A0A0C)
        theme.userBubbleBorder = Color(hapiHex: 0x1F2329)
        theme.codeBackground = Color(hapiHex: 0x0B0D10)
        theme.codeHeaderBackground = Color(hapiHex: 0x101318)
        theme.quoteBackground = Color(hapiHex: 0x050608)
        theme.tableHeaderBackground = Color(hapiHex: 0x101216)
        theme.divider = Color(hapiHex: 0x1F2329)
        return theme
    }()

    // MARK: - Anime Pop (Concept C: Blue Archive × ZZZ bright crisp pop UI)

    public static let animePopLight = HapiTheme(
        variant: .light,
        skin: .animePop,
        surfaceStyle: .animePop,
        background: Color(hapiHex: 0xF3F7FE),
        surface: Color(hapiHex: 0xFFFFFF),
        textPrimary: Color(hapiHex: 0x1E2534),
        textSecondary: Color(hapiHex: 0x5B657A),
        textHint: Color(hapiHex: 0x8D97AB),
        divider: Color(hapiHex: 0xDCE5F5),
        accent: Color(hapiHex: 0x229FF5),
        accentSecondary: Color(hapiHex: 0xFF5588),
        popYellow: Color(hapiHex: 0xFFD43B),
        popPurple: Color(hapiHex: 0x828DF5),
        link: Color(hapiHex: 0x1688E6),
        success: Color(hapiHex: 0x16B357),
        warning: Color(hapiHex: 0xE8920A),
        danger: Color(hapiHex: 0xF54572),
        userBubbleStart: Color(hapiHex: 0x32ABFF),
        userBubbleEnd: Color(hapiHex: 0x1B8BEE),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0x80CEFF).opacity(0.65),
        cardBorder: Color(hapiHex: 0xCFDCF2),
        glowColor: Color(hapiHex: 0x28A8FF).opacity(0.10),
        halftoneColor: Color(hapiHex: 0x28A8FF).opacity(0.08),
        codeBackground: Color(hapiHex: 0xF1F5FC),
        codeHeaderBackground: Color(hapiHex: 0xE6EEF9),
        inlineCodeBackground: Color(hapiHex: 0xEDF4FF),
        inlineCodeForeground: Color(hapiHex: 0x1D5FA8),
        quoteBar: Color(hapiHex: 0xFF5E8E),
        quoteBackground: Color(hapiHex: 0xFFF7FA),
        tableHeaderBackground: Color(hapiHex: 0xEBF2FC),
        diffAddedBackground: Color(hapiHex: 0xDCFCE7),
        diffAddedForeground: Color(hapiHex: 0x15803D),
        diffRemovedBackground: Color(hapiHex: 0xFFE4EC),
        diffRemovedForeground: Color(hapiHex: 0xBE123C),
        hunkHeaderBackground: Color(hapiHex: 0xE3F2FF)
    )

    public static let animePopDark = HapiTheme(
        variant: .dark,
        skin: .animePop,
        surfaceStyle: .animePop,
        background: Color(hapiHex: 0x101524),
        surface: Color(hapiHex: 0x192036),
        textPrimary: Color(hapiHex: 0xE8EEF8),
        textSecondary: Color(hapiHex: 0x99A7C2),
        textHint: Color(hapiHex: 0x6B7A99),
        divider: Color(hapiHex: 0x2A3452),
        accent: Color(hapiHex: 0x3CB5FF),
        accentSecondary: Color(hapiHex: 0xFF6B9A),
        popYellow: Color(hapiHex: 0xFFD84D),
        popPurple: Color(hapiHex: 0x9DA6FF),
        link: Color(hapiHex: 0x5CC2FF),
        success: Color(hapiHex: 0x3CE088),
        warning: Color(hapiHex: 0xFFD84D),
        danger: Color(hapiHex: 0xFF6488),
        userBubbleStart: Color(hapiHex: 0x33A4FA),
        userBubbleEnd: Color(hapiHex: 0x1D7FE0),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0x7CCBFF).opacity(0.45),
        cardBorder: Color(hapiHex: 0x2F3B5C),
        glowColor: Color(hapiHex: 0x3CB5FF).opacity(0.14),
        halftoneColor: Color(hapiHex: 0x3CB5FF).opacity(0.09),
        codeBackground: Color(hapiHex: 0x13192B),
        codeHeaderBackground: Color(hapiHex: 0x1E2640),
        inlineCodeBackground: Color(hapiHex: 0x233052),
        inlineCodeForeground: Color(hapiHex: 0x8AD5FF),
        quoteBar: Color(hapiHex: 0xFF6B9A),
        quoteBackground: Color(hapiHex: 0x171D32),
        tableHeaderBackground: Color(hapiHex: 0x1F2842),
        diffAddedBackground: Color(hapiHex: 0x112E24),
        diffAddedForeground: Color(hapiHex: 0x3CE088),
        diffRemovedBackground: Color(hapiHex: 0x381626),
        diffRemovedForeground: Color(hapiHex: 0xFF6488),
        hunkHeaderBackground: Color(hapiHex: 0x192C4E)
    )

    public static let animePopOled: HapiTheme = {
        var theme = HapiTheme.animePopDark
        theme.variant = .oled
        theme.background = Color(hapiHex: 0x05070E)
        theme.surface = Color(hapiHex: 0x111626)
        theme.codeBackground = Color(hapiHex: 0x0B0F1B)
        theme.codeHeaderBackground = Color(hapiHex: 0x141B2E)
        theme.quoteBackground = Color(hapiHex: 0x0D1220)
        theme.tableHeaderBackground = Color(hapiHex: 0x151C30)
        return theme
    }()

    // MARK: - Celestial RPG (Concept A: Star Rail / Genshin astrolabe gold & starry indigo)

    public static let celestialLight = HapiTheme(
        variant: .light,
        skin: .celestialRpg,
        surfaceStyle: .celestial,
        background: Color(hapiHex: 0xEEF2FA),
        surface: Color(hapiHex: 0xFFFFFF),
        textPrimary: Color(hapiHex: 0x1C2233),
        textSecondary: Color(hapiHex: 0x5A647A),
        textHint: Color(hapiHex: 0x8B95AA),
        divider: Color(hapiHex: 0xDCE3F0),
        accent: Color(hapiHex: 0x365BC7),
        accentSecondary: Color(hapiHex: 0xC99634),
        popYellow: Color(hapiHex: 0xE0AE42),
        popPurple: Color(hapiHex: 0x6470CC),
        link: Color(hapiHex: 0x2C50B8),
        success: Color(hapiHex: 0x189668),
        warning: Color(hapiHex: 0xC97D16),
        danger: Color(hapiHex: 0xCC3B50),
        userBubbleStart: Color(hapiHex: 0x2A3E78),
        userBubbleEnd: Color(hapiHex: 0x1D2D5C),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0xD9B05B).opacity(0.85),
        cardBorder: Color(hapiHex: 0xC9A04A).opacity(0.58),
        glowColor: Color(hapiHex: 0x365BC7).opacity(0.11),
        halftoneColor: Color(hapiHex: 0xC99634).opacity(0.18),
        codeBackground: Color(hapiHex: 0xF0F3FA),
        codeHeaderBackground: Color(hapiHex: 0xE4EAF6),
        inlineCodeBackground: Color(hapiHex: 0xEDF1FA),
        inlineCodeForeground: Color(hapiHex: 0x2B499E),
        quoteBar: Color(hapiHex: 0xC99634),
        quoteBackground: Color(hapiHex: 0xF8F9FD),
        tableHeaderBackground: Color(hapiHex: 0xECF0F9),
        diffAddedBackground: Color(hapiHex: 0xDCF2E8),
        diffAddedForeground: Color(hapiHex: 0x136D4B),
        diffRemovedBackground: Color(hapiHex: 0xF9E2E5),
        diffRemovedForeground: Color(hapiHex: 0xA2273B),
        hunkHeaderBackground: Color(hapiHex: 0xE5ECF9)
    )

    public static let celestialDark = HapiTheme(
        variant: .dark,
        skin: .celestialRpg,
        surfaceStyle: .celestial,
        background: Color(hapiHex: 0x0B1020),
        surface: Color(hapiHex: 0x151E36),
        textPrimary: Color(hapiHex: 0xECEFF7),
        textSecondary: Color(hapiHex: 0xA0AEC9),
        textHint: Color(hapiHex: 0x7383A6),
        divider: Color(hapiHex: 0x2A375B),
        accent: Color(hapiHex: 0xF0CC7A),
        accentSecondary: Color(hapiHex: 0xC99846),
        popYellow: Color(hapiHex: 0xF5D687),
        popPurple: Color(hapiHex: 0x94A2FF),
        link: Color(hapiHex: 0x8EC0FF),
        success: Color(hapiHex: 0x4CE39A),
        warning: Color(hapiHex: 0xF5C45B),
        danger: Color(hapiHex: 0xFF6E80),
        userBubbleStart: Color(hapiHex: 0x2B3D70),
        userBubbleEnd: Color(hapiHex: 0x1D2A52),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0xF0CC7A).opacity(0.65),
        cardBorder: Color(hapiHex: 0xE2BC6B).opacity(0.55),
        glowColor: Color(hapiHex: 0xF0CC7A).opacity(0.20),
        halftoneColor: Color(hapiHex: 0xF0CC7A).opacity(0.25),
        codeBackground: Color(hapiHex: 0x10172C),
        codeHeaderBackground: Color(hapiHex: 0x1A2545),
        inlineCodeBackground: Color(hapiHex: 0x223059),
        inlineCodeForeground: Color(hapiHex: 0xF7DA96),
        quoteBar: Color(hapiHex: 0xF0CC7A),
        quoteBackground: Color(hapiHex: 0x131B33),
        tableHeaderBackground: Color(hapiHex: 0x1C2748),
        diffAddedBackground: Color(hapiHex: 0x112B25),
        diffAddedForeground: Color(hapiHex: 0x4CE39A),
        diffRemovedBackground: Color(hapiHex: 0x351622),
        diffRemovedForeground: Color(hapiHex: 0xFF6E80),
        hunkHeaderBackground: Color(hapiHex: 0x1B284D)
    )

    public static let celestialOled: HapiTheme = {
        var theme = HapiTheme.celestialDark
        theme.variant = .oled
        theme.background = Color(hapiHex: 0x000000)
        theme.surface = Color(hapiHex: 0x101628)
        theme.codeBackground = Color(hapiHex: 0x080B14)
        theme.codeHeaderBackground = Color(hapiHex: 0x121829)
        theme.quoteBackground = Color(hapiHex: 0x0A0E1A)
        theme.tableHeaderBackground = Color(hapiHex: 0x12182B)
        return theme
    }()

    // MARK: - Cozy Tavern (Concept B: Stardew / JRPG parchment quest board & warm wood)

    public static let cozyPixelLight = HapiTheme(
        variant: .light,
        skin: .cozyPixel,
        surfaceStyle: .tavern,
        background: Color(hapiHex: 0xE6DAC6),
        surface: Color(hapiHex: 0xFFFDF8),
        textPrimary: Color(hapiHex: 0x221C18),
        textSecondary: Color(hapiHex: 0x635B55),
        textHint: Color(hapiHex: 0x918881),
        divider: Color(hapiHex: 0xDDD0BC),
        accent: Color(hapiHex: 0xC76E1C),
        accentSecondary: Color(hapiHex: 0x228F66),
        popYellow: Color(hapiHex: 0xE0A02B),
        popPurple: Color(hapiHex: 0x9C593C),
        link: Color(hapiHex: 0x1B785A),
        success: Color(hapiHex: 0x229969),
        warning: Color(hapiHex: 0xC97A12),
        danger: Color(hapiHex: 0xBF3F30),
        userBubbleStart: Color(hapiHex: 0x2E8261),
        userBubbleEnd: Color(hapiHex: 0x206349),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0xDFB66A).opacity(0.85),
        cardBorder: Color(hapiHex: 0x8E5E2D).opacity(0.75),
        glowColor: Color(hapiHex: 0x4D2F14).opacity(0.15),
        halftoneColor: Color(hapiHex: 0x734D28).opacity(0.15),
        codeBackground: Color(hapiHex: 0xF5EFE3),
        codeHeaderBackground: Color(hapiHex: 0xECE2D0),
        inlineCodeBackground: Color(hapiHex: 0xF4ECDD),
        inlineCodeForeground: Color(hapiHex: 0x8C4B12),
        quoteBar: Color(hapiHex: 0xBA6E1E),
        quoteBackground: Color(hapiHex: 0xF9F2E4),
        tableHeaderBackground: Color(hapiHex: 0xEDE0C9),
        diffAddedBackground: Color(hapiHex: 0xD9F0E2),
        diffAddedForeground: Color(hapiHex: 0x19694A),
        diffRemovedBackground: Color(hapiHex: 0xF7DFDB),
        diffRemovedForeground: Color(hapiHex: 0x9A2E22),
        hunkHeaderBackground: Color(hapiHex: 0xECE3D1)
    )

    public static let cozyPixelDark = HapiTheme(
        variant: .dark,
        skin: .cozyPixel,
        surfaceStyle: .tavern,
        background: Color(hapiHex: 0x1A1310),
        surface: Color(hapiHex: 0x2B211B),
        textPrimary: Color(hapiHex: 0xF2ECE4),
        textSecondary: Color(hapiHex: 0xB8ACA0),
        textHint: Color(hapiHex: 0x8C8074),
        divider: Color(hapiHex: 0x4D3A2E),
        accent: Color(hapiHex: 0xF0BA59),
        accentSecondary: Color(hapiHex: 0x2AA376),
        popYellow: Color(hapiHex: 0xF5C261),
        popPurple: Color(hapiHex: 0xDE8F66),
        link: Color(hapiHex: 0x61DBA9),
        success: Color(hapiHex: 0x46DB9F),
        warning: Color(hapiHex: 0xF5B94C),
        danger: Color(hapiHex: 0xF06E60),
        userBubbleStart: Color(hapiHex: 0x2C7C5E),
        userBubbleEnd: Color(hapiHex: 0x1F5E47),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0xF0BA59).opacity(0.68),
        cardBorder: Color(hapiHex: 0xC99652).opacity(0.68),
        glowColor: Color(hapiHex: 0xF0BA59).opacity(0.16),
        halftoneColor: Color(hapiHex: 0x000000).opacity(0.28),
        codeBackground: Color(hapiHex: 0x231A15),
        codeHeaderBackground: Color(hapiHex: 0x342720),
        inlineCodeBackground: Color(hapiHex: 0x3C2D24),
        inlineCodeForeground: Color(hapiHex: 0xF5CB7A),
        quoteBar: Color(hapiHex: 0xE8B254),
        quoteBackground: Color(hapiHex: 0x271E19),
        tableHeaderBackground: Color(hapiHex: 0x352821),
        diffAddedBackground: Color(hapiHex: 0x162E24),
        diffAddedForeground: Color(hapiHex: 0x42D69A),
        diffRemovedBackground: Color(hapiHex: 0x381B18),
        diffRemovedForeground: Color(hapiHex: 0xE8685A),
        hunkHeaderBackground: Color(hapiHex: 0x342820)
    )

    public static let cozyPixelOled: HapiTheme = {
        var theme = HapiTheme.cozyPixelDark
        theme.variant = .oled
        theme.background = Color(hapiHex: 0x000000)
        theme.surface = Color(hapiHex: 0x1B1410)
        theme.codeBackground = Color(hapiHex: 0x120E0B)
        theme.codeHeaderBackground = Color(hapiHex: 0x211914)
        theme.quoteBackground = Color(hapiHex: 0x16100D)
        theme.tableHeaderBackground = Color(hapiHex: 0x221A15)
        return theme
    }()

    // MARK: - Retro Pixel (8-Bit Handheld / PICO-8 Crisp Pixel RPG)

    public static let retroPixelLight = HapiTheme(
        variant: .light,
        skin: .retroPixel,
        surfaceStyle: .pixel,
        background: Color(hapiHex: 0xEBF2E6),
        surface: Color(hapiHex: 0xFFFFFF),
        textPrimary: Color(hapiHex: 0x1B2320),
        textSecondary: Color(hapiHex: 0x5B6661),
        textHint: Color(hapiHex: 0x8A9690),
        divider: Color(hapiHex: 0xC6D8BC),
        accent: Color(hapiHex: 0x1B995E),
        accentSecondary: Color(hapiHex: 0xE04F5F),
        popYellow: Color(hapiHex: 0xF2B824),
        popPurple: Color(hapiHex: 0x6D63D9),
        link: Color(hapiHex: 0x157A4B),
        success: Color(hapiHex: 0x1B995E),
        warning: Color(hapiHex: 0xD48817),
        danger: Color(hapiHex: 0xD93F50),
        userBubbleStart: Color(hapiHex: 0x22A366),
        userBubbleEnd: Color(hapiHex: 0x198552),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0x16241B),
        cardBorder: Color(hapiHex: 0x273D2F),
        glowColor: Color(hapiHex: 0x16241B).opacity(0.18),
        halftoneColor: Color(hapiHex: 0x273D2F).opacity(0.08),
        codeBackground: Color(hapiHex: 0xECF4E5),
        codeHeaderBackground: Color(hapiHex: 0xDFECD5),
        inlineCodeBackground: Color(hapiHex: 0xE4F0DC),
        inlineCodeForeground: Color(hapiHex: 0x145E3B),
        quoteBar: Color(hapiHex: 0xE04F5F),
        quoteBackground: Color(hapiHex: 0xF4F9EE),
        tableHeaderBackground: Color(hapiHex: 0xE2EED8),
        diffAddedBackground: Color(hapiHex: 0xD4F5DF),
        diffAddedForeground: Color(hapiHex: 0x116336),
        diffRemovedBackground: Color(hapiHex: 0xFCE0E3),
        diffRemovedForeground: Color(hapiHex: 0xA82030),
        hunkHeaderBackground: Color(hapiHex: 0xE4F1E8)
    )

    public static let retroPixelDark = HapiTheme(
        variant: .dark,
        skin: .retroPixel,
        surfaceStyle: .pixel,
        background: Color(hapiHex: 0x13172B),
        surface: Color(hapiHex: 0x1D2440),
        textPrimary: Color(hapiHex: 0xECF0FA),
        textSecondary: Color(hapiHex: 0x9FAAC7),
        textHint: Color(hapiHex: 0x7481A6),
        divider: Color(hapiHex: 0x35406B),
        accent: Color(hapiHex: 0x3CE899),
        accentSecondary: Color(hapiHex: 0xFF5C77),
        popYellow: Color(hapiHex: 0xFFD24D),
        popPurple: Color(hapiHex: 0x9C8CFF),
        link: Color(hapiHex: 0x5CEBA8),
        success: Color(hapiHex: 0x3CE899),
        warning: Color(hapiHex: 0xFFD24D),
        danger: Color(hapiHex: 0xFF5C77),
        userBubbleStart: Color(hapiHex: 0x238E63),
        userBubbleEnd: Color(hapiHex: 0x1A6E4D),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0x3CE899).opacity(0.8),
        cardBorder: Color(hapiHex: 0x5E72A8),
        glowColor: Color(hapiHex: 0x090C18).opacity(0.55),
        halftoneColor: Color(hapiHex: 0x6F88C9).opacity(0.10),
        codeBackground: Color(hapiHex: 0x161C33),
        codeHeaderBackground: Color(hapiHex: 0x222A4D),
        inlineCodeBackground: Color(hapiHex: 0x29335E),
        inlineCodeForeground: Color(hapiHex: 0x6AF2B4),
        quoteBar: Color(hapiHex: 0xFF5C77),
        quoteBackground: Color(hapiHex: 0x19203A),
        tableHeaderBackground: Color(hapiHex: 0x252E54),
        diffAddedBackground: Color(hapiHex: 0x13302A),
        diffAddedForeground: Color(hapiHex: 0x3CE899),
        diffRemovedBackground: Color(hapiHex: 0x3B1829),
        diffRemovedForeground: Color(hapiHex: 0xFF5C77),
        hunkHeaderBackground: Color(hapiHex: 0x202A4F)
    )

    public static let retroPixelOled: HapiTheme = {
        var theme = HapiTheme.retroPixelDark
        theme.variant = .oled
        theme.background = Color(hapiHex: 0x000000)
        theme.surface = Color(hapiHex: 0x131729)
        theme.codeBackground = Color(hapiHex: 0x0C0F1C)
        theme.codeHeaderBackground = Color(hapiHex: 0x171D33)
        theme.quoteBackground = Color(hapiHex: 0x101424)
        theme.tableHeaderBackground = Color(hapiHex: 0x181F38)
        return theme
    }()

    // MARK: - Neon Mecha (Tactical Sci-Fi HUD — Arknights / Armored Core)

    public static let cyberMechaLight = HapiTheme(
        variant: .light,
        skin: .cyberMecha,
        surfaceStyle: .mecha,
        background: Color(hapiHex: 0xECEFF4),
        surface: Color(hapiHex: 0xFFFFFF),
        textPrimary: Color(hapiHex: 0x111827),
        textSecondary: Color(hapiHex: 0x4B5563),
        textHint: Color(hapiHex: 0x848E9E),
        divider: Color(hapiHex: 0xD5DCE6),
        accent: Color(hapiHex: 0x0891B2),
        accentSecondary: Color(hapiHex: 0xF05A1F),
        popYellow: Color(hapiHex: 0xF5B724),
        popPurple: Color(hapiHex: 0x6366F1),
        link: Color(hapiHex: 0x0E7490),
        success: Color(hapiHex: 0x10B981),
        warning: Color(hapiHex: 0xEA580C),
        danger: Color(hapiHex: 0xE11D48),
        userBubbleStart: Color(hapiHex: 0x1F2937),
        userBubbleEnd: Color(hapiHex: 0x111827),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0x0891B2).opacity(0.8),
        cardBorder: Color(hapiHex: 0xBAC5D6),
        glowColor: Color(hapiHex: 0x0891B2).opacity(0.10),
        halftoneColor: Color(hapiHex: 0x111827).opacity(0.06),
        codeBackground: Color(hapiHex: 0xE5E9F0),
        codeHeaderBackground: Color(hapiHex: 0xD8DEE9),
        inlineCodeBackground: Color(hapiHex: 0xE2E8F0),
        inlineCodeForeground: Color(hapiHex: 0x0E7490),
        quoteBar: Color(hapiHex: 0xF05A1F),
        quoteBackground: Color(hapiHex: 0xF5F7FA),
        tableHeaderBackground: Color(hapiHex: 0xE4E9F2),
        diffAddedBackground: Color(hapiHex: 0xD1FAE5),
        diffAddedForeground: Color(hapiHex: 0x047857),
        diffRemovedBackground: Color(hapiHex: 0xFFE4E6),
        diffRemovedForeground: Color(hapiHex: 0xBE123C),
        hunkHeaderBackground: Color(hapiHex: 0xE0F2FE)
    )

    public static let cyberMechaDark = HapiTheme(
        variant: .dark,
        skin: .cyberMecha,
        surfaceStyle: .mecha,
        background: Color(hapiHex: 0x0B0E14),
        surface: Color(hapiHex: 0x141923),
        textPrimary: Color(hapiHex: 0xECEFF5),
        textSecondary: Color(hapiHex: 0x9AA6BA),
        textHint: Color(hapiHex: 0x6B788E),
        divider: Color(hapiHex: 0x253042),
        accent: Color(hapiHex: 0x22D3EE),
        accentSecondary: Color(hapiHex: 0xFF6B2C),
        popYellow: Color(hapiHex: 0xFACC15),
        popPurple: Color(hapiHex: 0x818CF8),
        link: Color(hapiHex: 0x38BDF8),
        success: Color(hapiHex: 0x34D399),
        warning: Color(hapiHex: 0xFB923C),
        danger: Color(hapiHex: 0xFB7185),
        userBubbleStart: Color(hapiHex: 0x0E7490),
        userBubbleEnd: Color(hapiHex: 0x155E75),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0x22D3EE).opacity(0.65),
        cardBorder: Color(hapiHex: 0x2D3C54),
        glowColor: Color(hapiHex: 0x22D3EE).opacity(0.16),
        halftoneColor: Color(hapiHex: 0x22D3EE).opacity(0.10),
        codeBackground: Color(hapiHex: 0x0E121B),
        codeHeaderBackground: Color(hapiHex: 0x182030),
        inlineCodeBackground: Color(hapiHex: 0x1D283A),
        inlineCodeForeground: Color(hapiHex: 0x67E8F9),
        quoteBar: Color(hapiHex: 0xFF6B2C),
        quoteBackground: Color(hapiHex: 0x121824),
        tableHeaderBackground: Color(hapiHex: 0x1A2233),
        diffAddedBackground: Color(hapiHex: 0x0D2B24),
        diffAddedForeground: Color(hapiHex: 0x34D399),
        diffRemovedBackground: Color(hapiHex: 0x33141E),
        diffRemovedForeground: Color(hapiHex: 0xFB7185),
        hunkHeaderBackground: Color(hapiHex: 0x132638)
    )

    public static let cyberMechaOled: HapiTheme = {
        var theme = HapiTheme.cyberMechaDark
        theme.variant = .oled
        theme.background = Color(hapiHex: 0x000000)
        theme.surface = Color(hapiHex: 0x0E121A)
        theme.codeBackground = Color(hapiHex: 0x080A0F)
        theme.codeHeaderBackground = Color(hapiHex: 0x121824)
        theme.quoteBackground = Color(hapiHex: 0x0B0E16)
        theme.tableHeaderBackground = Color(hapiHex: 0x141B29)
        return theme
    }()

    // MARK: - Sakura Shrine (Japanese Ink-Wash & Cherry Blossom)

    public static let sakuraLight = HapiTheme(
        variant: .light,
        skin: .sakuraShrine,
        surfaceStyle: .sakura,
        background: Color(hapiHex: 0xFCF3F6),
        surface: Color(hapiHex: 0xFFFFFF),
        textPrimary: Color(hapiHex: 0x221B20),
        textSecondary: Color(hapiHex: 0x685F66),
        textHint: Color(hapiHex: 0x998F96),
        divider: Color(hapiHex: 0xEED7E0),
        accent: Color(hapiHex: 0xD94668),
        accentSecondary: Color(hapiHex: 0xE86C8D),
        popYellow: Color(hapiHex: 0xF0B43C),
        popPurple: Color(hapiHex: 0x9C6BC9),
        link: Color(hapiHex: 0xC43559),
        success: Color(hapiHex: 0x229969),
        warning: Color(hapiHex: 0xD9821E),
        danger: Color(hapiHex: 0xD93848),
        userBubbleStart: Color(hapiHex: 0xE85A7F),
        userBubbleEnd: Color(hapiHex: 0xD14169),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0xFFADC4).opacity(0.75),
        cardBorder: Color(hapiHex: 0xEABFCC),
        glowColor: Color(hapiHex: 0xE85A7F).opacity(0.11),
        halftoneColor: Color(hapiHex: 0xE86C8D).opacity(0.16),
        codeBackground: Color(hapiHex: 0xF8EAF0),
        codeHeaderBackground: Color(hapiHex: 0xF2DCE5),
        inlineCodeBackground: Color(hapiHex: 0xF7E4EC),
        inlineCodeForeground: Color(hapiHex: 0xA6294B),
        quoteBar: Color(hapiHex: 0xD94668),
        quoteBackground: Color(hapiHex: 0xFFF7FA),
        tableHeaderBackground: Color(hapiHex: 0xF6E4EC),
        diffAddedBackground: Color(hapiHex: 0xDCF5E7),
        diffAddedForeground: Color(hapiHex: 0x16734B),
        diffRemovedBackground: Color(hapiHex: 0xFFE3E8),
        diffRemovedForeground: Color(hapiHex: 0xB5223B),
        hunkHeaderBackground: Color(hapiHex: 0xF8E8F0)
    )

    public static let sakuraDark = HapiTheme(
        variant: .dark,
        skin: .sakuraShrine,
        surfaceStyle: .sakura,
        background: Color(hapiHex: 0x16101B),
        surface: Color(hapiHex: 0x211929),
        textPrimary: Color(hapiHex: 0xF2EDF4),
        textSecondary: Color(hapiHex: 0xB5A8BC),
        textHint: Color(hapiHex: 0x877990),
        divider: Color(hapiHex: 0x3D2D4A),
        accent: Color(hapiHex: 0xFF7CA8),
        accentSecondary: Color(hapiHex: 0xE85A84),
        popYellow: Color(hapiHex: 0xF5C76B),
        popPurple: Color(hapiHex: 0xB98CFF),
        link: Color(hapiHex: 0xFF96BA),
        success: Color(hapiHex: 0x4CE09B),
        warning: Color(hapiHex: 0xF5C25B),
        danger: Color(hapiHex: 0xFF6B7E),
        userBubbleStart: Color(hapiHex: 0xD64D79),
        userBubbleEnd: Color(hapiHex: 0xB53A63),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0xFF9EBF).opacity(0.55),
        cardBorder: Color(hapiHex: 0x573E66),
        glowColor: Color(hapiHex: 0xFF7CA8).opacity(0.16),
        halftoneColor: Color(hapiHex: 0xFF7CA8).opacity(0.18),
        codeBackground: Color(hapiHex: 0x1B1323),
        codeHeaderBackground: Color(hapiHex: 0x2A1E36),
        inlineCodeBackground: Color(hapiHex: 0x362645),
        inlineCodeForeground: Color(hapiHex: 0xFFA6C4),
        quoteBar: Color(hapiHex: 0xFF7CA8),
        quoteBackground: Color(hapiHex: 0x1E1526),
        tableHeaderBackground: Color(hapiHex: 0x2D2038),
        diffAddedBackground: Color(hapiHex: 0x142E25),
        diffAddedForeground: Color(hapiHex: 0x4CE09B),
        diffRemovedBackground: Color(hapiHex: 0x3D1727),
        diffRemovedForeground: Color(hapiHex: 0xFF6B7E),
        hunkHeaderBackground: Color(hapiHex: 0x2C1F3B)
    )

    public static let sakuraOled: HapiTheme = {
        var theme = HapiTheme.sakuraDark
        theme.variant = .oled
        theme.background = Color(hapiHex: 0x000000)
        theme.surface = Color(hapiHex: 0x17111E)
        theme.codeBackground = Color(hapiHex: 0x0E0A12)
        theme.codeHeaderBackground = Color(hapiHex: 0x1E1626)
        theme.quoteBackground = Color(hapiHex: 0x130E18)
        theme.tableHeaderBackground = Color(hapiHex: 0x201729)
        return theme
    }()

    // MARK: - Forest Tales (Zelda BOTW / Sunlit Meadow & Firefly Woods)

    public static let forestLight = HapiTheme(
        variant: .light,
        skin: .forestTales,
        surfaceStyle: .forest,
        background: Color(hapiHex: 0xEFF5F1),
        surface: Color(hapiHex: 0xFFFFFF),
        textPrimary: Color(hapiHex: 0x19231E),
        textSecondary: Color(hapiHex: 0x58665F),
        textHint: Color(hapiHex: 0x88968F),
        divider: Color(hapiHex: 0xD1E3D7),
        accent: Color(hapiHex: 0x1E945A),
        accentSecondary: Color(hapiHex: 0xD4921E),
        popYellow: Color(hapiHex: 0xF0BA3A),
        popPurple: Color(hapiHex: 0x5B8C85),
        link: Color(hapiHex: 0x157A48),
        success: Color(hapiHex: 0x1E945A),
        warning: Color(hapiHex: 0xCC8212),
        danger: Color(hapiHex: 0xD4433B),
        userBubbleStart: Color(hapiHex: 0x22995E),
        userBubbleEnd: Color(hapiHex: 0x177A49),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0x86E0B2).opacity(0.65),
        cardBorder: Color(hapiHex: 0xBDD8C6),
        glowColor: Color(hapiHex: 0x1E945A).opacity(0.10),
        halftoneColor: Color(hapiHex: 0x1E945A).opacity(0.12),
        codeBackground: Color(hapiHex: 0xE6F0E9),
        codeHeaderBackground: Color(hapiHex: 0xD9E8DE),
        inlineCodeBackground: Color(hapiHex: 0xE2EFE6),
        inlineCodeForeground: Color(hapiHex: 0x14613B),
        quoteBar: Color(hapiHex: 0xD4921E),
        quoteBackground: Color(hapiHex: 0xF6FAF7),
        tableHeaderBackground: Color(hapiHex: 0xDFECE4),
        diffAddedBackground: Color(hapiHex: 0xD1F5E0),
        diffAddedForeground: Color(hapiHex: 0x12663B),
        diffRemovedBackground: Color(hapiHex: 0xFCE2E0),
        diffRemovedForeground: Color(hapiHex: 0xA82620),
        hunkHeaderBackground: Color(hapiHex: 0xE0EFE8)
    )

    public static let forestDark = HapiTheme(
        variant: .dark,
        skin: .forestTales,
        surfaceStyle: .forest,
        background: Color(hapiHex: 0x0C1712),
        surface: Color(hapiHex: 0x15251D),
        textPrimary: Color(hapiHex: 0xEAF5EE),
        textSecondary: Color(hapiHex: 0x9AB3A6),
        textHint: Color(hapiHex: 0x6D8779),
        divider: Color(hapiHex: 0x264234),
        accent: Color(hapiHex: 0x4ADE80),
        accentSecondary: Color(hapiHex: 0xF0B849),
        popYellow: Color(hapiHex: 0xF7CD5E),
        popPurple: Color(hapiHex: 0x5EEAD4),
        link: Color(hapiHex: 0x6EE7A0),
        success: Color(hapiHex: 0x4ADE80),
        warning: Color(hapiHex: 0xF5C24C),
        danger: Color(hapiHex: 0xF87171),
        userBubbleStart: Color(hapiHex: 0x1E8552),
        userBubbleEnd: Color(hapiHex: 0x15663E),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0x6EE7A0).opacity(0.55),
        cardBorder: Color(hapiHex: 0x2D5440),
        glowColor: Color(hapiHex: 0x4ADE80).opacity(0.16),
        halftoneColor: Color(hapiHex: 0x4ADE80).opacity(0.14),
        codeBackground: Color(hapiHex: 0x101E17),
        codeHeaderBackground: Color(hapiHex: 0x1A2E24),
        inlineCodeBackground: Color(hapiHex: 0x203B2D),
        inlineCodeForeground: Color(hapiHex: 0x86EFAC),
        quoteBar: Color(hapiHex: 0xF0B849),
        quoteBackground: Color(hapiHex: 0x13221B),
        tableHeaderBackground: Color(hapiHex: 0x1C3328),
        diffAddedBackground: Color(hapiHex: 0x113323),
        diffAddedForeground: Color(hapiHex: 0x4ADE80),
        diffRemovedBackground: Color(hapiHex: 0x361818),
        diffRemovedForeground: Color(hapiHex: 0xF87171),
        hunkHeaderBackground: Color(hapiHex: 0x173026)
    )

    public static let forestOled: HapiTheme = {
        var theme = HapiTheme.forestDark
        theme.variant = .oled
        theme.background = Color(hapiHex: 0x000000)
        theme.surface = Color(hapiHex: 0x0E1A14)
        theme.codeBackground = Color(hapiHex: 0x08100C)
        theme.codeHeaderBackground = Color(hapiHex: 0x13241B)
        theme.quoteBackground = Color(hapiHex: 0x0C1711)
        theme.tableHeaderBackground = Color(hapiHex: 0x14261D)
        return theme
    }()

    // MARK: - Ocean Depths (Marine Seafoam & Abyssal Sapphire)

    public static let oceanLight = HapiTheme(
        variant: .light,
        skin: .oceanDepths,
        surfaceStyle: .ocean,
        background: Color(hapiHex: 0xEAF6F8),
        surface: Color(hapiHex: 0xFFFFFF),
        textPrimary: Color(hapiHex: 0x17252C),
        textSecondary: Color(hapiHex: 0x556872),
        textHint: Color(hapiHex: 0x879AA4),
        divider: Color(hapiHex: 0xD0E5EA),
        accent: Color(hapiHex: 0x0B8FAC),
        accentSecondary: Color(hapiHex: 0xF07152),
        popYellow: Color(hapiHex: 0xF2B93B),
        popPurple: Color(hapiHex: 0x4E86D9),
        link: Color(hapiHex: 0x0A7A94),
        success: Color(hapiHex: 0x159E78),
        warning: Color(hapiHex: 0xDF8518),
        danger: Color(hapiHex: 0xE04652),
        userBubbleStart: Color(hapiHex: 0x149BB8),
        userBubbleEnd: Color(hapiHex: 0x0C7D99),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0x7CE0F2).opacity(0.65),
        cardBorder: Color(hapiHex: 0xBBDCE4),
        glowColor: Color(hapiHex: 0x0B8FAC).opacity(0.11),
        halftoneColor: Color(hapiHex: 0x0B8FAC).opacity(0.14),
        codeBackground: Color(hapiHex: 0xE4F2F5),
        codeHeaderBackground: Color(hapiHex: 0xD7EAEF),
        inlineCodeBackground: Color(hapiHex: 0xE2F2F6),
        inlineCodeForeground: Color(hapiHex: 0x0A677D),
        quoteBar: Color(hapiHex: 0x0B8FAC),
        quoteBackground: Color(hapiHex: 0xF4FAFB),
        tableHeaderBackground: Color(hapiHex: 0xDCEEF2),
        diffAddedBackground: Color(hapiHex: 0xD2F5E8),
        diffAddedForeground: Color(hapiHex: 0x0F6E50),
        diffRemovedBackground: Color(hapiHex: 0xFDE3E0),
        diffRemovedForeground: Color(hapiHex: 0xAD2824),
        hunkHeaderBackground: Color(hapiHex: 0xDFF0F5)
    )

    public static let oceanDark = HapiTheme(
        variant: .dark,
        skin: .oceanDepths,
        surfaceStyle: .ocean,
        background: Color(hapiHex: 0x081520),
        surface: Color(hapiHex: 0x102333),
        textPrimary: Color(hapiHex: 0xE8F3F8),
        textSecondary: Color(hapiHex: 0x95AEBE),
        textHint: Color(hapiHex: 0x678191),
        divider: Color(hapiHex: 0x1E3A50),
        accent: Color(hapiHex: 0x38D4E6),
        accentSecondary: Color(hapiHex: 0xFF8364),
        popYellow: Color(hapiHex: 0xF7C957),
        popPurple: Color(hapiHex: 0x73A8FF),
        link: Color(hapiHex: 0x5CE0F0),
        success: Color(hapiHex: 0x3EE0A8),
        warning: Color(hapiHex: 0xF7B84B),
        danger: Color(hapiHex: 0xFF6B78),
        userBubbleStart: Color(hapiHex: 0x0F8CA6),
        userBubbleEnd: Color(hapiHex: 0x0B6D85),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0x5CE0F0).opacity(0.55),
        cardBorder: Color(hapiHex: 0x244761),
        glowColor: Color(hapiHex: 0x38D4E6).opacity(0.16),
        halftoneColor: Color(hapiHex: 0x38D4E6).opacity(0.16),
        codeBackground: Color(hapiHex: 0x0C1C29),
        codeHeaderBackground: Color(hapiHex: 0x142B3E),
        inlineCodeBackground: Color(hapiHex: 0x18344B),
        inlineCodeForeground: Color(hapiHex: 0x7CE8F5),
        quoteBar: Color(hapiHex: 0x38D4E6),
        quoteBackground: Color(hapiHex: 0x0E1F2E),
        tableHeaderBackground: Color(hapiHex: 0x162E42),
        diffAddedBackground: Color(hapiHex: 0x0E2E2B),
        diffAddedForeground: Color(hapiHex: 0x3EE0A8),
        diffRemovedBackground: Color(hapiHex: 0x381720),
        diffRemovedForeground: Color(hapiHex: 0xFF6B78),
        hunkHeaderBackground: Color(hapiHex: 0x132E45)
    )

    public static let oceanOled: HapiTheme = {
        var theme = HapiTheme.oceanDark
        theme.variant = .oled
        theme.background = Color(hapiHex: 0x000000)
        theme.surface = Color(hapiHex: 0x0B1722)
        theme.codeBackground = Color(hapiHex: 0x060E15)
        theme.codeHeaderBackground = Color(hapiHex: 0x0F1F2E)
        theme.quoteBackground = Color(hapiHex: 0x09131C)
        theme.tableHeaderBackground = Color(hapiHex: 0x112232)
        return theme
    }()

    // MARK: - Sunset Arcade (Firewatch Peach-Apricot & Twilight Violet)

    public static let sunsetLight = HapiTheme(
        variant: .light,
        skin: .sunsetArcade,
        surfaceStyle: .sunset,
        background: Color(hapiHex: 0xFCF1EB),
        surface: Color(hapiHex: 0xFFFFFF),
        textPrimary: Color(hapiHex: 0x241B19),
        textSecondary: Color(hapiHex: 0x6B5E5A),
        textHint: Color(hapiHex: 0x9C8E89),
        divider: Color(hapiHex: 0xEDD9CF),
        accent: Color(hapiHex: 0xE86333),
        accentSecondary: Color(hapiHex: 0xC94783),
        popYellow: Color(hapiHex: 0xF5B335),
        popPurple: Color(hapiHex: 0x9E60C9),
        link: Color(hapiHex: 0xD14E22),
        success: Color(hapiHex: 0x209968),
        warning: Color(hapiHex: 0xDC8416),
        danger: Color(hapiHex: 0xD93B4E),
        userBubbleStart: Color(hapiHex: 0xF06D3E),
        userBubbleEnd: Color(hapiHex: 0xD94B68),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0xFFAE8F).opacity(0.75),
        cardBorder: Color(hapiHex: 0xE8C8BA),
        glowColor: Color(hapiHex: 0xE86333).opacity(0.12),
        halftoneColor: Color(hapiHex: 0xE86333).opacity(0.14),
        codeBackground: Color(hapiHex: 0xF7EAE3),
        codeHeaderBackground: Color(hapiHex: 0xF0DDD3),
        inlineCodeBackground: Color(hapiHex: 0xF7E6DD),
        inlineCodeForeground: Color(hapiHex: 0xB33F19),
        quoteBar: Color(hapiHex: 0xE86333),
        quoteBackground: Color(hapiHex: 0xFFF7F2),
        tableHeaderBackground: Color(hapiHex: 0xF5E3DA),
        diffAddedBackground: Color(hapiHex: 0xDAF5E6),
        diffAddedForeground: Color(hapiHex: 0x15704A),
        diffRemovedBackground: Color(hapiHex: 0xFDE2E5),
        diffRemovedForeground: Color(hapiHex: 0xB0253A),
        hunkHeaderBackground: Color(hapiHex: 0xF7E8E1)
    )

    public static let sunsetDark = HapiTheme(
        variant: .dark,
        skin: .sunsetArcade,
        surfaceStyle: .sunset,
        background: Color(hapiHex: 0x171020),
        surface: Color(hapiHex: 0x231930),
        textPrimary: Color(hapiHex: 0xF3ECF2),
        textSecondary: Color(hapiHex: 0xB3A4BA),
        textHint: Color(hapiHex: 0x82738A),
        divider: Color(hapiHex: 0x3C2C4D),
        accent: Color(hapiHex: 0xFF7B54),
        accentSecondary: Color(hapiHex: 0xF5B951),
        popYellow: Color(hapiHex: 0xFFCB5C),
        popPurple: Color(hapiHex: 0xCC7EFF),
        link: Color(hapiHex: 0xFF9675),
        success: Color(hapiHex: 0x4CE09B),
        warning: Color(hapiHex: 0xFFC252),
        danger: Color(hapiHex: 0xFF667A),
        userBubbleStart: Color(hapiHex: 0xE86246),
        userBubbleEnd: Color(hapiHex: 0xC4436C),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0xFF9F80).opacity(0.55),
        cardBorder: Color(hapiHex: 0x523B66),
        glowColor: Color(hapiHex: 0xFF7B54).opacity(0.18),
        halftoneColor: Color(hapiHex: 0xFF7B54).opacity(0.16),
        codeBackground: Color(hapiHex: 0x1C1326),
        codeHeaderBackground: Color(hapiHex: 0x2B1E3B),
        inlineCodeBackground: Color(hapiHex: 0x352547),
        inlineCodeForeground: Color(hapiHex: 0xFFA68A),
        quoteBar: Color(hapiHex: 0xFF7B54),
        quoteBackground: Color(hapiHex: 0x1F162B),
        tableHeaderBackground: Color(hapiHex: 0x2D203D),
        diffAddedBackground: Color(hapiHex: 0x152E26),
        diffAddedForeground: Color(hapiHex: 0x4CE09B),
        diffRemovedBackground: Color(hapiHex: 0x3D1726),
        diffRemovedForeground: Color(hapiHex: 0xFF667A),
        hunkHeaderBackground: Color(hapiHex: 0x2C1F3E)
    )

    public static let sunsetOled: HapiTheme = {
        var theme = HapiTheme.sunsetDark
        theme.variant = .oled
        theme.background = Color(hapiHex: 0x000000)
        theme.surface = Color(hapiHex: 0x171020)
        theme.codeBackground = Color(hapiHex: 0x0E0A14)
        theme.codeHeaderBackground = Color(hapiHex: 0x1E1529)
        theme.quoteBackground = Color(hapiHex: 0x130D1B)
        theme.tableHeaderBackground = Color(hapiHex: 0x20172C)
        return theme
    }()

    // MARK: - Frost Aurora (Glacial Ice & Northern Lights)

    public static let auroraLight = HapiTheme(
        variant: .light,
        skin: .frostAurora,
        surfaceStyle: .aurora,
        background: Color(hapiHex: 0xEDF4FC),
        surface: Color(hapiHex: 0xFFFFFF),
        textPrimary: Color(hapiHex: 0x182230),
        textSecondary: Color(hapiHex: 0x58667A),
        textHint: Color(hapiHex: 0x8A98AC),
        divider: Color(hapiHex: 0xD4E2F2),
        accent: Color(hapiHex: 0x3478F0),
        accentSecondary: Color(hapiHex: 0x1DAFA4),
        popYellow: Color(hapiHex: 0xF0BA3A),
        popPurple: Color(hapiHex: 0x7D6EE8),
        link: Color(hapiHex: 0x2465D9),
        success: Color(hapiHex: 0x19A383),
        warning: Color(hapiHex: 0xD9861A),
        danger: Color(hapiHex: 0xDE435B),
        userBubbleStart: Color(hapiHex: 0x3D82F5),
        userBubbleEnd: Color(hapiHex: 0x1FA6A0),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0x8AC4FF).opacity(0.70),
        cardBorder: Color(hapiHex: 0xC4D9F0),
        glowColor: Color(hapiHex: 0x3478F0).opacity(0.11),
        halftoneColor: Color(hapiHex: 0x1DAFA4).opacity(0.14),
        codeBackground: Color(hapiHex: 0xE7F0FA),
        codeHeaderBackground: Color(hapiHex: 0xDAE7F5),
        inlineCodeBackground: Color(hapiHex: 0xE5EFFA),
        inlineCodeForeground: Color(hapiHex: 0x1E54B8),
        quoteBar: Color(hapiHex: 0x1DAFA4),
        quoteBackground: Color(hapiHex: 0xF4F9FD),
        tableHeaderBackground: Color(hapiHex: 0xDFECFA),
        diffAddedBackground: Color(hapiHex: 0xD2F5EA),
        diffAddedForeground: Color(hapiHex: 0x106E58),
        diffRemovedBackground: Color(hapiHex: 0xFDE3E8),
        diffRemovedForeground: Color(hapiHex: 0xAD243E),
        hunkHeaderBackground: Color(hapiHex: 0xE0EEFA)
    )

    public static let auroraDark = HapiTheme(
        variant: .dark,
        skin: .frostAurora,
        surfaceStyle: .aurora,
        background: Color(hapiHex: 0x0A121F),
        surface: Color(hapiHex: 0x131F33),
        textPrimary: Color(hapiHex: 0xEAF2FA),
        textSecondary: Color(hapiHex: 0x97A9C2),
        textHint: Color(hapiHex: 0x6A7C96),
        divider: Color(hapiHex: 0x223654),
        accent: Color(hapiHex: 0x4EEAC8),
        accentSecondary: Color(hapiHex: 0x8E85FF),
        popYellow: Color(hapiHex: 0xF5CF5E),
        popPurple: Color(hapiHex: 0xA699FF),
        link: Color(hapiHex: 0x6BEED2),
        success: Color(hapiHex: 0x4EEAC8),
        warning: Color(hapiHex: 0xF5C254),
        danger: Color(hapiHex: 0xFF6B85),
        userBubbleStart: Color(hapiHex: 0x257A9E),
        userBubbleEnd: Color(hapiHex: 0x4B59BD),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0x6BEED2).opacity(0.55),
        cardBorder: Color(hapiHex: 0x2A4369),
        glowColor: Color(hapiHex: 0x4EEAC8).opacity(0.16),
        halftoneColor: Color(hapiHex: 0x4EEAC8).opacity(0.16),
        codeBackground: Color(hapiHex: 0x0E1829),
        codeHeaderBackground: Color(hapiHex: 0x182842),
        inlineCodeBackground: Color(hapiHex: 0x1D304F),
        inlineCodeForeground: Color(hapiHex: 0x7DF5DC),
        quoteBar: Color(hapiHex: 0x4EEAC8),
        quoteBackground: Color(hapiHex: 0x101B2E),
        tableHeaderBackground: Color(hapiHex: 0x1A2B47),
        diffAddedBackground: Color(hapiHex: 0x0E2F2C),
        diffAddedForeground: Color(hapiHex: 0x4EEAC8),
        diffRemovedBackground: Color(hapiHex: 0x381725),
        diffRemovedForeground: Color(hapiHex: 0xFF6B85),
        hunkHeaderBackground: Color(hapiHex: 0x162B47)
    )

    public static let auroraOled: HapiTheme = {
        var theme = HapiTheme.auroraDark
        theme.variant = .oled
        theme.background = Color(hapiHex: 0x000000)
        theme.surface = Color(hapiHex: 0x0D1624)
        theme.codeBackground = Color(hapiHex: 0x070D17)
        theme.codeHeaderBackground = Color(hapiHex: 0x111E30)
        theme.quoteBackground = Color(hapiHex: 0x0A121F)
        theme.tableHeaderBackground = Color(hapiHex: 0x132033)
        return theme
    }()

    // MARK: - Royal Obsidian (Velvet Charcoal, Burnished Gold & Ruby)

    public static let obsidianLight = HapiTheme(
        variant: .light,
        skin: .royalObsidian,
        surfaceStyle: .obsidian,
        background: Color(hapiHex: 0xF4F2ED),
        surface: Color(hapiHex: 0xFFFFFF),
        textPrimary: Color(hapiHex: 0x1C1A18),
        textSecondary: Color(hapiHex: 0x625D58),
        textHint: Color(hapiHex: 0x948E87),
        divider: Color(hapiHex: 0xE2DDD4),
        accent: Color(hapiHex: 0xB88222),
        accentSecondary: Color(hapiHex: 0xC73A4E),
        popYellow: Color(hapiHex: 0xDFAC3B),
        popPurple: Color(hapiHex: 0x8A63B8),
        link: Color(hapiHex: 0x9C6B14),
        success: Color(hapiHex: 0x1D9464),
        warning: Color(hapiHex: 0xC97D14),
        danger: Color(hapiHex: 0xC73A4E),
        userBubbleStart: Color(hapiHex: 0x2B2724),
        userBubbleEnd: Color(hapiHex: 0x1A1715),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0xD9AE57).opacity(0.80),
        cardBorder: Color(hapiHex: 0xD6CEBF),
        glowColor: Color(hapiHex: 0xB88222).opacity(0.10),
        halftoneColor: Color(hapiHex: 0xB88222).opacity(0.14),
        codeBackground: Color(hapiHex: 0xEFECE6),
        codeHeaderBackground: Color(hapiHex: 0xE5E0D7),
        inlineCodeBackground: Color(hapiHex: 0xEFEAE0),
        inlineCodeForeground: Color(hapiHex: 0x875B0E),
        quoteBar: Color(hapiHex: 0xB88222),
        quoteBackground: Color(hapiHex: 0xFAF8F3),
        tableHeaderBackground: Color(hapiHex: 0xECE7DE),
        diffAddedBackground: Color(hapiHex: 0xD9F2E4),
        diffAddedForeground: Color(hapiHex: 0x166B47),
        diffRemovedBackground: Color(hapiHex: 0xFBE1E5),
        diffRemovedForeground: Color(hapiHex: 0xA32336),
        hunkHeaderBackground: Color(hapiHex: 0xEEE9E0)
    )

    public static let obsidianDark = HapiTheme(
        variant: .dark,
        skin: .royalObsidian,
        surfaceStyle: .obsidian,
        background: Color(hapiHex: 0x100F0E),
        surface: Color(hapiHex: 0x1C1A18),
        textPrimary: Color(hapiHex: 0xF2EEE8),
        textSecondary: Color(hapiHex: 0xA8A096),
        textHint: Color(hapiHex: 0x787169),
        divider: Color(hapiHex: 0x302C28),
        accent: Color(hapiHex: 0xE8BE66),
        accentSecondary: Color(hapiHex: 0xE35467),
        popYellow: Color(hapiHex: 0xF2CC75),
        popPurple: Color(hapiHex: 0xB28CE8),
        link: Color(hapiHex: 0xF2CE80),
        success: Color(hapiHex: 0x48D994),
        warning: Color(hapiHex: 0xF0BA54),
        danger: Color(hapiHex: 0xF26678),
        userBubbleStart: Color(hapiHex: 0x332B20),
        userBubbleEnd: Color(hapiHex: 0x241E16),
        userBubbleForeground: Color(hapiHex: 0xFAF3E3),
        userBubbleBorder: Color(hapiHex: 0xE8BE66).opacity(0.60),
        cardBorder: Color(hapiHex: 0x3D362E),
        glowColor: Color(hapiHex: 0xE8BE66).opacity(0.16),
        halftoneColor: Color(hapiHex: 0xE8BE66).opacity(0.16),
        codeBackground: Color(hapiHex: 0x141311),
        codeHeaderBackground: Color(hapiHex: 0x211E1B),
        inlineCodeBackground: Color(hapiHex: 0x2B2620),
        inlineCodeForeground: Color(hapiHex: 0xF5D284),
        quoteBar: Color(hapiHex: 0xE8BE66),
        quoteBackground: Color(hapiHex: 0x181614),
        tableHeaderBackground: Color(hapiHex: 0x24211E),
        diffAddedBackground: Color(hapiHex: 0x132B20),
        diffAddedForeground: Color(hapiHex: 0x48D994),
        diffRemovedBackground: Color(hapiHex: 0x38161E),
        diffRemovedForeground: Color(hapiHex: 0xF26678),
        hunkHeaderBackground: Color(hapiHex: 0x24201A)
    )

    public static let obsidianOled: HapiTheme = {
        var theme = HapiTheme.obsidianDark
        theme.variant = .oled
        theme.background = Color(hapiHex: 0x000000)
        theme.surface = Color(hapiHex: 0x121110)
        theme.codeBackground = Color(hapiHex: 0x0A0908)
        theme.codeHeaderBackground = Color(hapiHex: 0x181614)
        theme.quoteBackground = Color(hapiHex: 0x0E0D0C)
        theme.tableHeaderBackground = Color(hapiHex: 0x1A1815)
        return theme
    }()

    // MARK: - Eye Care: Warm Paper (Airy Japanese Cream Stationery & Warm Candlelight Night)

    public static let eyeCarePaperLight = HapiTheme(
        variant: .light,
        skin: .eyeCarePaper,
        surfaceStyle: .eyeCare,
        background: Color(hapiHex: 0xF5EFE6),
        surface: Color(hapiHex: 0xFCF9F4),
        textPrimary: Color(hapiHex: 0x2B2520),
        textSecondary: Color(hapiHex: 0x70675E),
        textHint: Color(hapiHex: 0xA0968C),
        divider: Color(hapiHex: 0xE7DDD0),
        accent: Color(hapiHex: 0xD47252),
        accentSecondary: Color(hapiHex: 0x6F78C4),
        popYellow: Color(hapiHex: 0xE5AD4B),
        popPurple: Color(hapiHex: 0x8C7CC4),
        link: Color(hapiHex: 0xBF5E3E),
        success: Color(hapiHex: 0x3D9468),
        warning: Color(hapiHex: 0xD48A28),
        danger: Color(hapiHex: 0xD1525A),
        userBubbleStart: Color(hapiHex: 0xDC7A5A),
        userBubbleEnd: Color(hapiHex: 0xC46246),
        userBubbleForeground: Color(hapiHex: 0xFFFDF9),
        userBubbleBorder: Color(hapiHex: 0xF0AC94).opacity(0.45),
        cardBorder: Color(hapiHex: 0xE5DACE),
        glowColor: Color(hapiHex: 0xD47252).opacity(0.08),
        halftoneColor: Color(hapiHex: 0xD47252).opacity(0.08),
        codeBackground: Color(hapiHex: 0xEFE7DC),
        codeHeaderBackground: Color(hapiHex: 0xE7DDD0),
        inlineCodeBackground: Color(hapiHex: 0xEFE6DA),
        inlineCodeForeground: Color(hapiHex: 0xA34D32),
        quoteBar: Color(hapiHex: 0xD47252),
        quoteBackground: Color(hapiHex: 0xF8F3EB),
        tableHeaderBackground: Color(hapiHex: 0xECE4D8),
        diffAddedBackground: Color(hapiHex: 0xDFF2E6),
        diffAddedForeground: Color(hapiHex: 0x276B47),
        diffRemovedBackground: Color(hapiHex: 0xF9E3E4),
        diffRemovedForeground: Color(hapiHex: 0xA6333B),
        hunkHeaderBackground: Color(hapiHex: 0xEFE8DE)
    )

    public static let eyeCarePaperDark = HapiTheme(
        variant: .dark,
        skin: .eyeCarePaper,
        surfaceStyle: .eyeCare,
        background: Color(hapiHex: 0x1A1716),
        surface: Color(hapiHex: 0x25211F),
        textPrimary: Color(hapiHex: 0xECE5DC),
        textSecondary: Color(hapiHex: 0xA69C92),
        textHint: Color(hapiHex: 0x7A7168),
        divider: Color(hapiHex: 0x38322E),
        accent: Color(hapiHex: 0xEA9375),
        accentSecondary: Color(hapiHex: 0xE6BE73),
        popYellow: Color(hapiHex: 0xECC478),
        popPurple: Color(hapiHex: 0xB5A3E6),
        link: Color(hapiHex: 0xF2A68B),
        success: Color(hapiHex: 0x7AC79C),
        warning: Color(hapiHex: 0xE8B45E),
        danger: Color(hapiHex: 0xEB7880),
        userBubbleStart: Color(hapiHex: 0xA85842),
        userBubbleEnd: Color(hapiHex: 0x8C4533),
        userBubbleForeground: Color(hapiHex: 0xFFF7F0),
        userBubbleBorder: Color(hapiHex: 0xEA9375).opacity(0.45),
        cardBorder: Color(hapiHex: 0x3C3531),
        glowColor: Color(hapiHex: 0xEA9375).opacity(0.10),
        halftoneColor: Color(hapiHex: 0xEA9375).opacity(0.09),
        codeBackground: Color(hapiHex: 0x201C1A),
        codeHeaderBackground: Color(hapiHex: 0x2C2724),
        inlineCodeBackground: Color(hapiHex: 0x332C29),
        inlineCodeForeground: Color(hapiHex: 0xF2B199),
        quoteBar: Color(hapiHex: 0xEA9375),
        quoteBackground: Color(hapiHex: 0x221E1C),
        tableHeaderBackground: Color(hapiHex: 0x2C2724),
        diffAddedBackground: Color(hapiHex: 0x1B2E24),
        diffAddedForeground: Color(hapiHex: 0x7AC79C),
        diffRemovedBackground: Color(hapiHex: 0x381E21),
        diffRemovedForeground: Color(hapiHex: 0xEB7880),
        hunkHeaderBackground: Color(hapiHex: 0x2B2522)
    )

    public static let eyeCarePaperOled: HapiTheme = {
        var theme = HapiTheme.eyeCarePaperDark
        theme.variant = .oled
        theme.background = Color(hapiHex: 0x000000)
        theme.surface = Color(hapiHex: 0x171413)
        theme.codeBackground = Color(hapiHex: 0x0F0D0C)
        theme.codeHeaderBackground = Color(hapiHex: 0x1C1917)
        theme.quoteBackground = Color(hapiHex: 0x131110)
        theme.tableHeaderBackground = Color(hapiHex: 0x1F1B19)
        return theme
    }()

    // MARK: - Eye Care: Matcha Sage (Modern Everforest Matcha Cream)

    public static let eyeCareSageLight = HapiTheme(
        variant: .light,
        skin: .eyeCareSage,
        surfaceStyle: .eyeCare,
        background: Color(hapiHex: 0xECF3EC),
        surface: Color(hapiHex: 0xF8FBF7),
        textPrimary: Color(hapiHex: 0x1F2C24),
        textSecondary: Color(hapiHex: 0x5A6D61),
        textHint: Color(hapiHex: 0x8A9C90),
        divider: Color(hapiHex: 0xD7E5D8),
        accent: Color(hapiHex: 0x2F9468),
        accentSecondary: Color(hapiHex: 0xDC9142),
        popYellow: Color(hapiHex: 0xE6B54C),
        popPurple: Color(hapiHex: 0x628FA6),
        link: Color(hapiHex: 0x247D56),
        success: Color(hapiHex: 0x2F9468),
        warning: Color(hapiHex: 0xD48B32),
        danger: Color(hapiHex: 0xD1565A),
        userBubbleStart: Color(hapiHex: 0x3B9E72),
        userBubbleEnd: Color(hapiHex: 0x2B825C),
        userBubbleForeground: Color(hapiHex: 0xF7FCF8),
        userBubbleBorder: Color(hapiHex: 0x82D1AC).opacity(0.45),
        cardBorder: Color(hapiHex: 0xD0E0D2),
        glowColor: Color(hapiHex: 0x2F9468).opacity(0.08),
        halftoneColor: Color(hapiHex: 0x2F9468).opacity(0.08),
        codeBackground: Color(hapiHex: 0xE4EFE5),
        codeHeaderBackground: Color(hapiHex: 0xD8E7DA),
        inlineCodeBackground: Color(hapiHex: 0xE3EFE4),
        inlineCodeForeground: Color(hapiHex: 0x1E6E4B),
        quoteBar: Color(hapiHex: 0x2F9468),
        quoteBackground: Color(hapiHex: 0xF1F7F1),
        tableHeaderBackground: Color(hapiHex: 0xE0ECE1),
        diffAddedBackground: Color(hapiHex: 0xD5F0DF),
        diffAddedForeground: Color(hapiHex: 0x1C6B46),
        diffRemovedBackground: Color(hapiHex: 0xF8E3E4),
        diffRemovedForeground: Color(hapiHex: 0xA33539),
        hunkHeaderBackground: Color(hapiHex: 0xE3EFE6)
    )

    public static let eyeCareSageDark = HapiTheme(
        variant: .dark,
        skin: .eyeCareSage,
        surfaceStyle: .eyeCare,
        background: Color(hapiHex: 0x18201D),
        surface: Color(hapiHex: 0x222D29),
        textPrimary: Color(hapiHex: 0xE5EFE9),
        textSecondary: Color(hapiHex: 0x99ADA2),
        textHint: Color(hapiHex: 0x6F8278),
        divider: Color(hapiHex: 0x32423C),
        accent: Color(hapiHex: 0x7BC9A4),
        accentSecondary: Color(hapiHex: 0xE6BA6E),
        popYellow: Color(hapiHex: 0xECC478),
        popPurple: Color(hapiHex: 0x89B8C9),
        link: Color(hapiHex: 0x8FD6B4),
        success: Color(hapiHex: 0x7BC9A4),
        warning: Color(hapiHex: 0xE6B865),
        danger: Color(hapiHex: 0xE87C80),
        userBubbleStart: Color(hapiHex: 0x2E6E54),
        userBubbleEnd: Color(hapiHex: 0x235944),
        userBubbleForeground: Color(hapiHex: 0xF0FAF4),
        userBubbleBorder: Color(hapiHex: 0x7BC9A4).opacity(0.45),
        cardBorder: Color(hapiHex: 0x354740),
        glowColor: Color(hapiHex: 0x7BC9A4).opacity(0.10),
        halftoneColor: Color(hapiHex: 0x7BC9A4).opacity(0.09),
        codeBackground: Color(hapiHex: 0x1C2622),
        codeHeaderBackground: Color(hapiHex: 0x27342F),
        inlineCodeBackground: Color(hapiHex: 0x2C3B35),
        inlineCodeForeground: Color(hapiHex: 0x9BE0BE),
        quoteBar: Color(hapiHex: 0x7BC9A4),
        quoteBackground: Color(hapiHex: 0x1E2925),
        tableHeaderBackground: Color(hapiHex: 0x283630),
        diffAddedBackground: Color(hapiHex: 0x1B3329),
        diffAddedForeground: Color(hapiHex: 0x7BC9A4),
        diffRemovedBackground: Color(hapiHex: 0x382023),
        diffRemovedForeground: Color(hapiHex: 0xE87C80),
        hunkHeaderBackground: Color(hapiHex: 0x22332C)
    )

    public static let eyeCareSageOled: HapiTheme = {
        var theme = HapiTheme.eyeCareSageDark
        theme.variant = .oled
        theme.background = Color(hapiHex: 0x000000)
        theme.surface = Color(hapiHex: 0x121A15)
        theme.codeBackground = Color(hapiHex: 0x0B110D)
        theme.codeHeaderBackground = Color(hapiHex: 0x17211B)
        theme.quoteBackground = Color(hapiHex: 0x0F1612)
        theme.tableHeaderBackground = Color(hapiHex: 0x19241D)
        return theme
    }()

    // MARK: - Phantom Crimson (Persona 5 Bold Crimson & Velvet Charcoal)

    public static let phantomCrimsonLight = HapiTheme(
        variant: .light,
        skin: .phantomCrimson,
        surfaceStyle: .gameAccent,
        background: Color(hapiHex: 0xF5F1F2),
        surface: Color(hapiHex: 0xFFFFFF),
        textPrimary: Color(hapiHex: 0x1A1416),
        textSecondary: Color(hapiHex: 0x62575B),
        textHint: Color(hapiHex: 0x94878C),
        divider: Color(hapiHex: 0xE5DBDE),
        accent: Color(hapiHex: 0xDE283B),
        accentSecondary: Color(hapiHex: 0x262024),
        popYellow: Color(hapiHex: 0xF0B938),
        popPurple: Color(hapiHex: 0x8F5AC9),
        link: Color(hapiHex: 0xC41D2F),
        success: Color(hapiHex: 0x1E9664),
        warning: Color(hapiHex: 0xD98418),
        danger: Color(hapiHex: 0xDE283B),
        userBubbleStart: Color(hapiHex: 0xE62E41),
        userBubbleEnd: Color(hapiHex: 0xC21D30),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0xFF8A96).opacity(0.60),
        cardBorder: Color(hapiHex: 0xDECED3),
        glowColor: Color(hapiHex: 0xDE283B).opacity(0.12),
        halftoneColor: Color(hapiHex: 0xDE283B).opacity(0.14),
        codeBackground: Color(hapiHex: 0xEFEAEB),
        codeHeaderBackground: Color(hapiHex: 0xE6DEE0),
        inlineCodeBackground: Color(hapiHex: 0xF5E4E7),
        inlineCodeForeground: Color(hapiHex: 0xA81928),
        quoteBar: Color(hapiHex: 0xDE283B),
        quoteBackground: Color(hapiHex: 0xFAF4F5),
        tableHeaderBackground: Color(hapiHex: 0xEFE6E8),
        diffAddedBackground: Color(hapiHex: 0xD8F2E4),
        diffAddedForeground: Color(hapiHex: 0x156E47),
        diffRemovedBackground: Color(hapiHex: 0xFDE0E3),
        diffRemovedForeground: Color(hapiHex: 0xA81928),
        hunkHeaderBackground: Color(hapiHex: 0xF2E8EA)
    )

    public static let phantomCrimsonDark = HapiTheme(
        variant: .dark,
        skin: .phantomCrimson,
        surfaceStyle: .gameAccent,
        background: Color(hapiHex: 0x110D0E),
        surface: Color(hapiHex: 0x1D1618),
        textPrimary: Color(hapiHex: 0xF4EEF0),
        textSecondary: Color(hapiHex: 0xAD9FA3),
        textHint: Color(hapiHex: 0x7A6D71),
        divider: Color(hapiHex: 0x36292D),
        accent: Color(hapiHex: 0xF23D50),
        accentSecondary: Color(hapiHex: 0xF5D061),
        popYellow: Color(hapiHex: 0xF7D368),
        popPurple: Color(hapiHex: 0xB987FA),
        link: Color(hapiHex: 0xFF6B7B),
        success: Color(hapiHex: 0x45DB96),
        warning: Color(hapiHex: 0xF5BE4E),
        danger: Color(hapiHex: 0xFF4D60),
        userBubbleStart: Color(hapiHex: 0xD9293D),
        userBubbleEnd: Color(hapiHex: 0xAD1A2C),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0xFF7A88).opacity(0.55),
        cardBorder: Color(hapiHex: 0x473339),
        glowColor: Color(hapiHex: 0xF23D50).opacity(0.20),
        halftoneColor: Color(hapiHex: 0xF23D50).opacity(0.18),
        codeBackground: Color(hapiHex: 0x161113),
        codeHeaderBackground: Color(hapiHex: 0x241B1E),
        inlineCodeBackground: Color(hapiHex: 0x331E23),
        inlineCodeForeground: Color(hapiHex: 0xFF8C98),
        quoteBar: Color(hapiHex: 0xF23D50),
        quoteBackground: Color(hapiHex: 0x1A1416),
        tableHeaderBackground: Color(hapiHex: 0x261C1F),
        diffAddedBackground: Color(hapiHex: 0x142E23),
        diffAddedForeground: Color(hapiHex: 0x45DB96),
        diffRemovedBackground: Color(hapiHex: 0x3D141C),
        diffRemovedForeground: Color(hapiHex: 0xFF6675),
        hunkHeaderBackground: Color(hapiHex: 0x2B1D21)
    )

    public static let phantomCrimsonOled: HapiTheme = {
        var theme = HapiTheme.phantomCrimsonDark
        theme.variant = .oled
        theme.background = Color(hapiHex: 0x000000)
        theme.surface = Color(hapiHex: 0x140F11)
        theme.codeBackground = Color(hapiHex: 0x0B0809)
        theme.codeHeaderBackground = Color(hapiHex: 0x1C1517)
        theme.quoteBackground = Color(hapiHex: 0x100C0D)
        theme.tableHeaderBackground = Color(hapiHex: 0x1E1618)
        return theme
    }()

    // MARK: - Ink Wuxia (Chinese Ink-Wash, Celadon Mountains & Cinnabar Seal)

    public static let inkWuxiaLight = HapiTheme(
        variant: .light,
        skin: .inkWuxia,
        surfaceStyle: .gameAccent,
        background: Color(hapiHex: 0xF2F0EB),
        surface: Color(hapiHex: 0xFCFBF8),
        textPrimary: Color(hapiHex: 0x1D2221),
        textSecondary: Color(hapiHex: 0x5E6664),
        textHint: Color(hapiHex: 0x8E9694),
        divider: Color(hapiHex: 0xDDDAD2),
        accent: Color(hapiHex: 0x2A7E78),
        accentSecondary: Color(hapiHex: 0xC93E36),
        popYellow: Color(hapiHex: 0xD49D3B),
        popPurple: Color(hapiHex: 0x5B7399),
        link: Color(hapiHex: 0x206964),
        success: Color(hapiHex: 0x2A7E78),
        warning: Color(hapiHex: 0xC98224),
        danger: Color(hapiHex: 0xC93E36),
        userBubbleStart: Color(hapiHex: 0x2F857F),
        userBubbleEnd: Color(hapiHex: 0x236B66),
        userBubbleForeground: Color(hapiHex: 0xFCFBF8),
        userBubbleBorder: Color(hapiHex: 0x7BC4BE).opacity(0.55),
        cardBorder: Color(hapiHex: 0xD5D1C7),
        glowColor: Color(hapiHex: 0x2A7E78).opacity(0.10),
        halftoneColor: Color(hapiHex: 0x2A7E78).opacity(0.12),
        codeBackground: Color(hapiHex: 0xEAE8E1),
        codeHeaderBackground: Color(hapiHex: 0xE0DDD5),
        inlineCodeBackground: Color(hapiHex: 0xE5ECEB),
        inlineCodeForeground: Color(hapiHex: 0x1D5C57),
        quoteBar: Color(hapiHex: 0xC93E36),
        quoteBackground: Color(hapiHex: 0xF7F5F0),
        tableHeaderBackground: Color(hapiHex: 0xE6E4DC),
        diffAddedBackground: Color(hapiHex: 0xD8EFEA),
        diffAddedForeground: Color(hapiHex: 0x195E55),
        diffRemovedBackground: Color(hapiHex: 0xF7DFDD),
        diffRemovedForeground: Color(hapiHex: 0x9C2A24),
        hunkHeaderBackground: Color(hapiHex: 0xE6EBE9)
    )

    public static let inkWuxiaDark = HapiTheme(
        variant: .dark,
        skin: .inkWuxia,
        surfaceStyle: .gameAccent,
        background: Color(hapiHex: 0x111616),
        surface: Color(hapiHex: 0x1A2222),
        textPrimary: Color(hapiHex: 0xECEAE4),
        textSecondary: Color(hapiHex: 0x9DA8A6),
        textHint: Color(hapiHex: 0x6F7A78),
        divider: Color(hapiHex: 0x2B3838),
        accent: Color(hapiHex: 0x57BFB6),
        accentSecondary: Color(hapiHex: 0xE65C50),
        popYellow: Color(hapiHex: 0xE8BC66),
        popPurple: Color(hapiHex: 0x8BA6CC),
        link: Color(hapiHex: 0x70CFC7),
        success: Color(hapiHex: 0x57BFB6),
        warning: Color(hapiHex: 0xE8B458),
        danger: Color(hapiHex: 0xEB675B),
        userBubbleStart: Color(hapiHex: 0x286E69),
        userBubbleEnd: Color(hapiHex: 0x1E5753),
        userBubbleForeground: Color(hapiHex: 0xF4F7F6),
        userBubbleBorder: Color(hapiHex: 0x57BFB6).opacity(0.50),
        cardBorder: Color(hapiHex: 0x304040),
        glowColor: Color(hapiHex: 0x57BFB6).opacity(0.14),
        halftoneColor: Color(hapiHex: 0x57BFB6).opacity(0.14),
        codeBackground: Color(hapiHex: 0x151C1C),
        codeHeaderBackground: Color(hapiHex: 0x202B2B),
        inlineCodeBackground: Color(hapiHex: 0x243333),
        inlineCodeForeground: Color(hapiHex: 0x80DCD4),
        quoteBar: Color(hapiHex: 0xE65C50),
        quoteBackground: Color(hapiHex: 0x171F1F),
        tableHeaderBackground: Color(hapiHex: 0x212C2C),
        diffAddedBackground: Color(hapiHex: 0x142E2B),
        diffAddedForeground: Color(hapiHex: 0x57BFB6),
        diffRemovedBackground: Color(hapiHex: 0x381B1A),
        diffRemovedForeground: Color(hapiHex: 0xEB675B),
        hunkHeaderBackground: Color(hapiHex: 0x1B2B2B)
    )

    public static let inkWuxiaOled: HapiTheme = {
        var theme = HapiTheme.inkWuxiaDark
        theme.variant = .oled
        theme.background = Color(hapiHex: 0x000000)
        theme.surface = Color(hapiHex: 0x111717)
        theme.codeBackground = Color(hapiHex: 0x090D0D)
        theme.codeHeaderBackground = Color(hapiHex: 0x171F1F)
        theme.quoteBackground = Color(hapiHex: 0x0D1212)
        theme.tableHeaderBackground = Color(hapiHex: 0x182121)
        return theme
    }()

    // MARK: - Hollow Abyss (Hollow Knight Moonlit Void & Pale Soul Silver)

    public static let hollowAbyssLight = HapiTheme(
        variant: .light,
        skin: .hollowAbyss,
        surfaceStyle: .gameAccent,
        background: Color(hapiHex: 0xEDF1F6),
        surface: Color(hapiHex: 0xFFFFFF),
        textPrimary: Color(hapiHex: 0x18202B),
        textSecondary: Color(hapiHex: 0x596578),
        textHint: Color(hapiHex: 0x8A96A8),
        divider: Color(hapiHex: 0xD7DFE9),
        accent: Color(hapiHex: 0x456FB8),
        accentSecondary: Color(hapiHex: 0xD9843B),
        popYellow: Color(hapiHex: 0xE8A846),
        popPurple: Color(hapiHex: 0x7A73B8),
        link: Color(hapiHex: 0x355CA3),
        success: Color(hapiHex: 0x2B947E),
        warning: Color(hapiHex: 0xD9843B),
        danger: Color(hapiHex: 0xCC4555),
        userBubbleStart: Color(hapiHex: 0x38588F),
        userBubbleEnd: Color(hapiHex: 0x294370),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0x9BB8E8).opacity(0.60),
        cardBorder: Color(hapiHex: 0xCCD6E3),
        glowColor: Color(hapiHex: 0x456FB8).opacity(0.10),
        halftoneColor: Color(hapiHex: 0x456FB8).opacity(0.12),
        codeBackground: Color(hapiHex: 0xE6ECF3),
        codeHeaderBackground: Color(hapiHex: 0xDAE2EC),
        inlineCodeBackground: Color(hapiHex: 0xE5ECF5),
        inlineCodeForeground: Color(hapiHex: 0x2A4B85),
        quoteBar: Color(hapiHex: 0x456FB8),
        quoteBackground: Color(hapiHex: 0xF5F8FC),
        tableHeaderBackground: Color(hapiHex: 0xE1E8F2),
        diffAddedBackground: Color(hapiHex: 0xD8F0EA),
        diffAddedForeground: Color(hapiHex: 0x1A6B5A),
        diffRemovedBackground: Color(hapiHex: 0xF9E1E4),
        diffRemovedForeground: Color(hapiHex: 0x9E2A38),
        hunkHeaderBackground: Color(hapiHex: 0xE2EAF5)
    )

    public static let hollowAbyssDark = HapiTheme(
        variant: .dark,
        skin: .hollowAbyss,
        surfaceStyle: .gameAccent,
        background: Color(hapiHex: 0x0C1018),
        surface: Color(hapiHex: 0x151C2A),
        textPrimary: Color(hapiHex: 0xE8EEF6),
        textSecondary: Color(hapiHex: 0x96A4BA),
        textHint: Color(hapiHex: 0x67758C),
        divider: Color(hapiHex: 0x243047),
        accent: Color(hapiHex: 0x9CC4F5),
        accentSecondary: Color(hapiHex: 0xF2A252),
        popYellow: Color(hapiHex: 0xF5BC62),
        popPurple: Color(hapiHex: 0xA8A0EB),
        link: Color(hapiHex: 0xB0D2FA),
        success: Color(hapiHex: 0x62D9BA),
        warning: Color(hapiHex: 0xF2A252),
        danger: Color(hapiHex: 0xED6D7C),
        userBubbleStart: Color(hapiHex: 0x283C5E),
        userBubbleEnd: Color(hapiHex: 0x1D2D4A),
        userBubbleForeground: Color(hapiHex: 0xF2F7FC),
        userBubbleBorder: Color(hapiHex: 0x9CC4F5).opacity(0.50),
        cardBorder: Color(hapiHex: 0x2B3954),
        glowColor: Color(hapiHex: 0x9CC4F5).opacity(0.16),
        halftoneColor: Color(hapiHex: 0x9CC4F5).opacity(0.18),
        codeBackground: Color(hapiHex: 0x101521),
        codeHeaderBackground: Color(hapiHex: 0x192234),
        inlineCodeBackground: Color(hapiHex: 0x202B42),
        inlineCodeForeground: Color(hapiHex: 0xBED9FA),
        quoteBar: Color(hapiHex: 0x9CC4F5),
        quoteBackground: Color(hapiHex: 0x121826),
        tableHeaderBackground: Color(hapiHex: 0x1B2538),
        diffAddedBackground: Color(hapiHex: 0x122D2B),
        diffAddedForeground: Color(hapiHex: 0x62D9BA),
        diffRemovedBackground: Color(hapiHex: 0x361922),
        diffRemovedForeground: Color(hapiHex: 0xED6D7C),
        hunkHeaderBackground: Color(hapiHex: 0x192740)
    )

    public static let hollowAbyssOled: HapiTheme = {
        var theme = HapiTheme.hollowAbyssDark
        theme.variant = .oled
        theme.background = Color(hapiHex: 0x000000)
        theme.surface = Color(hapiHex: 0x0E131D)
        theme.codeBackground = Color(hapiHex: 0x080B12)
        theme.codeHeaderBackground = Color(hapiHex: 0x131A29)
        theme.quoteBackground = Color(hapiHex: 0x0B0F17)
        theme.tableHeaderBackground = Color(hapiHex: 0x151D2E)
        return theme
    }()

    // MARK: - Candy Switch (Nintendo Kirby / Animal Crossing Macaron Pop)

    public static let candySwitchLight = HapiTheme(
        variant: .light,
        skin: .candySwitch,
        surfaceStyle: .gameAccent,
        background: Color(hapiHex: 0xFCF4F8),
        surface: Color(hapiHex: 0xFFFFFF),
        textPrimary: Color(hapiHex: 0x241B24),
        textSecondary: Color(hapiHex: 0x6B5D6B),
        textHint: Color(hapiHex: 0x9C8E9C),
        divider: Color(hapiHex: 0xEEDCE7),
        accent: Color(hapiHex: 0xF0599B),
        accentSecondary: Color(hapiHex: 0x20B59A),
        popYellow: Color(hapiHex: 0xFFD23F),
        popPurple: Color(hapiHex: 0x9A72F2),
        link: Color(hapiHex: 0xD94184),
        success: Color(hapiHex: 0x20B59A),
        warning: Color(hapiHex: 0xE89B1E),
        danger: Color(hapiHex: 0xED4765),
        userBubbleStart: Color(hapiHex: 0xF565A4),
        userBubbleEnd: Color(hapiHex: 0xE04C8D),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0xFFB0D4).opacity(0.70),
        cardBorder: Color(hapiHex: 0xECCCE0),
        glowColor: Color(hapiHex: 0xF0599B).opacity(0.12),
        halftoneColor: Color(hapiHex: 0x20B59A).opacity(0.14),
        codeBackground: Color(hapiHex: 0xF7ECF2),
        codeHeaderBackground: Color(hapiHex: 0xF0DFE9),
        inlineCodeBackground: Color(hapiHex: 0xF8E6F0),
        inlineCodeForeground: Color(hapiHex: 0xB82E6C),
        quoteBar: Color(hapiHex: 0x20B59A),
        quoteBackground: Color(hapiHex: 0xF5FCF9),
        tableHeaderBackground: Color(hapiHex: 0xF5E6EF),
        diffAddedBackground: Color(hapiHex: 0xD4F7EE),
        diffAddedForeground: Color(hapiHex: 0x117360),
        diffRemovedBackground: Color(hapiHex: 0xFFE3EB),
        diffRemovedForeground: Color(hapiHex: 0xBA234A),
        hunkHeaderBackground: Color(hapiHex: 0xF4E8FA)
    )

    public static let candySwitchDark = HapiTheme(
        variant: .dark,
        skin: .candySwitch,
        surfaceStyle: .gameAccent,
        background: Color(hapiHex: 0x161221),
        surface: Color(hapiHex: 0x211B30),
        textPrimary: Color(hapiHex: 0xF4EFFA),
        textSecondary: Color(hapiHex: 0xB4A7C4),
        textHint: Color(hapiHex: 0x827594),
        divider: Color(hapiHex: 0x392E4F),
        accent: Color(hapiHex: 0xFF73B0),
        accentSecondary: Color(hapiHex: 0x45E6C3),
        popYellow: Color(hapiHex: 0xFFDA5C),
        popPurple: Color(hapiHex: 0xB594FF),
        link: Color(hapiHex: 0xFF94C3),
        success: Color(hapiHex: 0x45E6C3),
        warning: Color(hapiHex: 0xFFD252),
        danger: Color(hapiHex: 0xFF6680),
        userBubbleStart: Color(hapiHex: 0xE65596),
        userBubbleEnd: Color(hapiHex: 0xBD3E79),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0xFF9EC9).opacity(0.55),
        cardBorder: Color(hapiHex: 0x4D3D6B),
        glowColor: Color(hapiHex: 0xFF73B0).opacity(0.18),
        halftoneColor: Color(hapiHex: 0x45E6C3).opacity(0.16),
        codeBackground: Color(hapiHex: 0x1B1629),
        codeHeaderBackground: Color(hapiHex: 0x29213D),
        inlineCodeBackground: Color(hapiHex: 0x35294F),
        inlineCodeForeground: Color(hapiHex: 0xFFA6CE),
        quoteBar: Color(hapiHex: 0x45E6C3),
        quoteBackground: Color(hapiHex: 0x1E182B),
        tableHeaderBackground: Color(hapiHex: 0x2C2340),
        diffAddedBackground: Color(hapiHex: 0x12302B),
        diffAddedForeground: Color(hapiHex: 0x45E6C3),
        diffRemovedBackground: Color(hapiHex: 0x3D1729),
        diffRemovedForeground: Color(hapiHex: 0xFF6680),
        hunkHeaderBackground: Color(hapiHex: 0x2C2147)
    )

    public static let candySwitchOled: HapiTheme = {
        var theme = HapiTheme.candySwitchDark
        theme.variant = .oled
        theme.background = Color(hapiHex: 0x000000)
        theme.surface = Color(hapiHex: 0x161221)
        theme.codeBackground = Color(hapiHex: 0x0E0B14)
        theme.codeHeaderBackground = Color(hapiHex: 0x1E182B)
        theme.quoteBackground = Color(hapiHex: 0x120F1C)
        theme.tableHeaderBackground = Color(hapiHex: 0x201930)
        return theme
    }()

    // MARK: - Synthwave Arcade (80s Outrun Ultraviolet, Magenta & Cyan)

    public static let synthwaveLight = HapiTheme(
        variant: .light,
        skin: .synthwave,
        surfaceStyle: .gameAccent,
        background: Color(hapiHex: 0xF3EEF9),
        surface: Color(hapiHex: 0xFFFFFF),
        textPrimary: Color(hapiHex: 0x1F182E),
        textSecondary: Color(hapiHex: 0x625875),
        textHint: Color(hapiHex: 0x9288A6),
        divider: Color(hapiHex: 0xDFD5ED),
        accent: Color(hapiHex: 0xD9328E),
        accentSecondary: Color(hapiHex: 0x1B9CE0),
        popYellow: Color(hapiHex: 0xF5B52E),
        popPurple: Color(hapiHex: 0x7E57E6),
        link: Color(hapiHex: 0xBA2477),
        success: Color(hapiHex: 0x1AA37E),
        warning: Color(hapiHex: 0xDB841A),
        danger: Color(hapiHex: 0xE03A58),
        userBubbleStart: Color(hapiHex: 0xCC3599),
        userBubbleEnd: Color(hapiHex: 0x7A49D9),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0xF294D4).opacity(0.65),
        cardBorder: Color(hapiHex: 0xD3C4E8),
        glowColor: Color(hapiHex: 0xD9328E).opacity(0.12),
        halftoneColor: Color(hapiHex: 0x7E57E6).opacity(0.14),
        codeBackground: Color(hapiHex: 0xECE5F5),
        codeHeaderBackground: Color(hapiHex: 0xE2D8F0),
        inlineCodeBackground: Color(hapiHex: 0xEFE4F7),
        inlineCodeForeground: Color(hapiHex: 0x9E2068),
        quoteBar: Color(hapiHex: 0xD9328E),
        quoteBackground: Color(hapiHex: 0xF8F3FC),
        tableHeaderBackground: Color(hapiHex: 0xEAE1F5),
        diffAddedBackground: Color(hapiHex: 0xD4F5EA),
        diffAddedForeground: Color(hapiHex: 0x116E54),
        diffRemovedBackground: Color(hapiHex: 0xFCE0EB),
        diffRemovedForeground: Color(hapiHex: 0xA81E52),
        hunkHeaderBackground: Color(hapiHex: 0xEBE3FA)
    )

    public static let synthwaveDark = HapiTheme(
        variant: .dark,
        skin: .synthwave,
        surfaceStyle: .gameAccent,
        background: Color(hapiHex: 0x110B22),
        surface: Color(hapiHex: 0x1C1336),
        textPrimary: Color(hapiHex: 0xF2EDFA),
        textSecondary: Color(hapiHex: 0xAD9EC7),
        textHint: Color(hapiHex: 0x7B6C96),
        divider: Color(hapiHex: 0x35255C),
        accent: Color(hapiHex: 0xF744A8),
        accentSecondary: Color(hapiHex: 0x33E1F7),
        popYellow: Color(hapiHex: 0xFFD24D),
        popPurple: Color(hapiHex: 0xA87AFF),
        link: Color(hapiHex: 0x5CE8FA),
        success: Color(hapiHex: 0x3CE8A8),
        warning: Color(hapiHex: 0xFFC84D),
        danger: Color(hapiHex: 0xFF597A),
        userBubbleStart: Color(hapiHex: 0xD93294),
        userBubbleEnd: Color(hapiHex: 0x743BD9),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0x33E1F7).opacity(0.50),
        cardBorder: Color(hapiHex: 0x453075),
        glowColor: Color(hapiHex: 0xF744A8).opacity(0.20),
        halftoneColor: Color(hapiHex: 0x33E1F7).opacity(0.18),
        codeBackground: Color(hapiHex: 0x150E29),
        codeHeaderBackground: Color(hapiHex: 0x241945),
        inlineCodeBackground: Color(hapiHex: 0x2F1F59),
        inlineCodeForeground: Color(hapiHex: 0xFF87C9),
        quoteBar: Color(hapiHex: 0x33E1F7),
        quoteBackground: Color(hapiHex: 0x18102E),
        tableHeaderBackground: Color(hapiHex: 0x261A47),
        diffAddedBackground: Color(hapiHex: 0x12302B),
        diffAddedForeground: Color(hapiHex: 0x3CE8A8),
        diffRemovedBackground: Color(hapiHex: 0x3D142B),
        diffRemovedForeground: Color(hapiHex: 0xFF6688),
        hunkHeaderBackground: Color(hapiHex: 0x241A4D)
    )

    public static let synthwaveOled: HapiTheme = {
        var theme = HapiTheme.synthwaveDark
        theme.variant = .oled
        theme.background = Color(hapiHex: 0x000000)
        theme.surface = Color(hapiHex: 0x140D26)
        theme.codeBackground = Color(hapiHex: 0x0B0717)
        theme.codeHeaderBackground = Color(hapiHex: 0x1C1336)
        theme.quoteBackground = Color(hapiHex: 0x100A1F)
        theme.tableHeaderBackground = Color(hapiHex: 0x1E1438)
        return theme
    }()

    // MARK: - Vault Phosphor (Fallout Pip-Boy Bunker Green & Amber)

    public static let vaultPhosphorLight = HapiTheme(
        variant: .light,
        skin: .vaultPhosphor,
        surfaceStyle: .gameAccent,
        background: Color(hapiHex: 0xEAF3EC),
        surface: Color(hapiHex: 0xFFFFFF),
        textPrimary: Color(hapiHex: 0x15241A),
        textSecondary: Color(hapiHex: 0x54665A),
        textHint: Color(hapiHex: 0x84968A),
        divider: Color(hapiHex: 0xCEE0D3),
        accent: Color(hapiHex: 0x1B944F),
        accentSecondary: Color(hapiHex: 0xDB901F),
        popYellow: Color(hapiHex: 0xEBB334),
        popPurple: Color(hapiHex: 0x4E8A84),
        link: Color(hapiHex: 0x147A3F),
        success: Color(hapiHex: 0x1B944F),
        warning: Color(hapiHex: 0xD48415),
        danger: Color(hapiHex: 0xD1433B),
        userBubbleStart: Color(hapiHex: 0x1F9954),
        userBubbleEnd: Color(hapiHex: 0x167841),
        userBubbleForeground: Color(hapiHex: 0xFFFFFF),
        userBubbleBorder: Color(hapiHex: 0x7CE3A6).opacity(0.60),
        cardBorder: Color(hapiHex: 0xBFD9C6),
        glowColor: Color(hapiHex: 0x1B944F).opacity(0.11),
        halftoneColor: Color(hapiHex: 0x1B944F).opacity(0.12),
        codeBackground: Color(hapiHex: 0xE3EFE6),
        codeHeaderBackground: Color(hapiHex: 0xD6E7DA),
        inlineCodeBackground: Color(hapiHex: 0xE0F0E4),
        inlineCodeForeground: Color(hapiHex: 0x126635),
        quoteBar: Color(hapiHex: 0x1B944F),
        quoteBackground: Color(hapiHex: 0xF3FAF5),
        tableHeaderBackground: Color(hapiHex: 0xDCECE0),
        diffAddedBackground: Color(hapiHex: 0xCFF5DC),
        diffAddedForeground: Color(hapiHex: 0x106632),
        diffRemovedBackground: Color(hapiHex: 0xFCE2E0),
        diffRemovedForeground: Color(hapiHex: 0xA62620),
        hunkHeaderBackground: Color(hapiHex: 0xDDEFE2)
    )

    public static let vaultPhosphorDark = HapiTheme(
        variant: .dark,
        skin: .vaultPhosphor,
        surfaceStyle: .gameAccent,
        background: Color(hapiHex: 0x0A140E),
        surface: Color(hapiHex: 0x122118),
        textPrimary: Color(hapiHex: 0xE1F5E7),
        textSecondary: Color(hapiHex: 0x91B09B),
        textHint: Color(hapiHex: 0x62806C),
        divider: Color(hapiHex: 0x213D2B),
        accent: Color(hapiHex: 0x4AF283),
        accentSecondary: Color(hapiHex: 0xF5BC42),
        popYellow: Color(hapiHex: 0xFAD05A),
        popPurple: Color(hapiHex: 0x5CE6C8),
        link: Color(hapiHex: 0x6DF79D),
        success: Color(hapiHex: 0x4AF283),
        warning: Color(hapiHex: 0xF5BC42),
        danger: Color(hapiHex: 0xFA6B6B),
        userBubbleStart: Color(hapiHex: 0x1B6E3D),
        userBubbleEnd: Color(hapiHex: 0x14542E),
        userBubbleForeground: Color(hapiHex: 0xEBFFF1),
        userBubbleBorder: Color(hapiHex: 0x4AF283).opacity(0.55),
        cardBorder: Color(hapiHex: 0x264D35),
        glowColor: Color(hapiHex: 0x4AF283).opacity(0.18),
        halftoneColor: Color(hapiHex: 0x4AF283).opacity(0.16),
        codeBackground: Color(hapiHex: 0x0E1B13),
        codeHeaderBackground: Color(hapiHex: 0x172B1F),
        inlineCodeBackground: Color(hapiHex: 0x1C3626),
        inlineCodeForeground: Color(hapiHex: 0x7DFAA8),
        quoteBar: Color(hapiHex: 0x4AF283),
        quoteBackground: Color(hapiHex: 0x101E15),
        tableHeaderBackground: Color(hapiHex: 0x192E21),
        diffAddedBackground: Color(hapiHex: 0x10331E),
        diffAddedForeground: Color(hapiHex: 0x4AF283),
        diffRemovedBackground: Color(hapiHex: 0x381919),
        diffRemovedForeground: Color(hapiHex: 0xFA6B6B),
        hunkHeaderBackground: Color(hapiHex: 0x142E1F)
    )

    public static let vaultPhosphorOled: HapiTheme = {
        var theme = HapiTheme.vaultPhosphorDark
        theme.variant = .oled
        theme.background = Color(hapiHex: 0x000000)
        theme.surface = Color(hapiHex: 0x0D1811)
        theme.codeBackground = Color(hapiHex: 0x070E0A)
        theme.codeHeaderBackground = Color(hapiHex: 0x122218)
        theme.quoteBackground = Color(hapiHex: 0x0B140E)
        theme.tableHeaderBackground = Color(hapiHex: 0x14261B)
        return theme
    }()

    /// Convenience mapping from the system color scheme and active skin.
    public static func resolve(
        for colorScheme: ColorScheme,
        oledDark: Bool = false,
        skin: Skin = .default
    ) -> HapiTheme {
        switch (skin, colorScheme, oledDark) {
        case (.animePop, .dark, true): return .animePopOled
        case (.animePop, .dark, false): return .animePopDark
        case (.animePop, _, _): return .animePopLight
        case (.celestialRpg, .dark, true): return .celestialOled
        case (.celestialRpg, .dark, false): return .celestialDark
        case (.celestialRpg, _, _): return .celestialLight
        case (.cozyPixel, .dark, true): return .cozyPixelOled
        case (.cozyPixel, .dark, false): return .cozyPixelDark
        case (.cozyPixel, _, _): return .cozyPixelLight
        case (.retroPixel, .dark, true): return .retroPixelOled
        case (.retroPixel, .dark, false): return .retroPixelDark
        case (.retroPixel, _, _): return .retroPixelLight
        case (.cyberMecha, .dark, true): return .cyberMechaOled
        case (.cyberMecha, .dark, false): return .cyberMechaDark
        case (.cyberMecha, _, _): return .cyberMechaLight
        case (.sakuraShrine, .dark, true): return .sakuraOled
        case (.sakuraShrine, .dark, false): return .sakuraDark
        case (.sakuraShrine, _, _): return .sakuraLight
        case (.forestTales, .dark, true): return .forestOled
        case (.forestTales, .dark, false): return .forestDark
        case (.forestTales, _, _): return .forestLight
        case (.oceanDepths, .dark, true): return .oceanOled
        case (.oceanDepths, .dark, false): return .oceanDark
        case (.oceanDepths, _, _): return .oceanLight
        case (.sunsetArcade, .dark, true): return .sunsetOled
        case (.sunsetArcade, .dark, false): return .sunsetDark
        case (.sunsetArcade, _, _): return .sunsetLight
        case (.frostAurora, .dark, true): return .auroraOled
        case (.frostAurora, .dark, false): return .auroraDark
        case (.frostAurora, _, _): return .auroraLight
        case (.royalObsidian, .dark, true): return .obsidianOled
        case (.royalObsidian, .dark, false): return .obsidianDark
        case (.royalObsidian, _, _): return .obsidianLight
        case (.eyeCarePaper, .dark, true): return .eyeCarePaperOled
        case (.eyeCarePaper, .dark, false): return .eyeCarePaperDark
        case (.eyeCarePaper, _, _): return .eyeCarePaperLight
        case (.eyeCareSage, .dark, true): return .eyeCareSageOled
        case (.eyeCareSage, .dark, false): return .eyeCareSageDark
        case (.eyeCareSage, _, _): return .eyeCareSageLight
        case (.phantomCrimson, .dark, true): return .phantomCrimsonOled
        case (.phantomCrimson, .dark, false): return .phantomCrimsonDark
        case (.phantomCrimson, _, _): return .phantomCrimsonLight
        case (.inkWuxia, .dark, true): return .inkWuxiaOled
        case (.inkWuxia, .dark, false): return .inkWuxiaDark
        case (.inkWuxia, _, _): return .inkWuxiaLight
        case (.hollowAbyss, .dark, true): return .hollowAbyssOled
        case (.hollowAbyss, .dark, false): return .hollowAbyssDark
        case (.hollowAbyss, _, _): return .hollowAbyssLight
        case (.candySwitch, .dark, true): return .candySwitchOled
        case (.candySwitch, .dark, false): return .candySwitchDark
        case (.candySwitch, _, _): return .candySwitchLight
        case (.synthwave, .dark, true): return .synthwaveOled
        case (.synthwave, .dark, false): return .synthwaveDark
        case (.synthwave, _, _): return .synthwaveLight
        case (.vaultPhosphor, .dark, true): return .vaultPhosphorOled
        case (.vaultPhosphor, .dark, false): return .vaultPhosphorDark
        case (.vaultPhosphor, _, _): return .vaultPhosphorLight
        case (.default, .dark, true): return .oled
        case (.default, .dark, false): return .dark
        case (.default, _, _): return .light
        }
    }
}

extension Color {
    /// 0xRRGGBB constant color (sRGB, full opacity).
    init(hapiHex hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: 1.0
        )
    }
}

// MARK: - Environment plumbing

private struct HapiThemeKey: EnvironmentKey {
    static let defaultValue = HapiTheme.light
}

public extension EnvironmentValues {
    /// The active HAPI palette. Defaults to `.light`; the app is expected to
    /// inject the palette matching the system appearance at its root:
    ///
    ///     ContentView().hapiTheme(.resolve(for: colorScheme, oledDark: prefersOLED))
    var hapiTheme: HapiTheme {
        get { self[HapiThemeKey.self] }
        set { self[HapiThemeKey.self] = newValue }
    }
}

public extension View {
    /// Injects a HAPI palette for this subtree.
    func hapiTheme(_ theme: HapiTheme) -> some View {
        environment(\.hapiTheme, theme)
    }
}
