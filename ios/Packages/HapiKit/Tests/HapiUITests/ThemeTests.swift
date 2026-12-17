import SwiftUI
import HapiUI
import Testing

@Suite("HapiTheme")
struct ThemeTests {
    @Test func variantsAndDarkFlag() {
        #expect(HapiTheme.light.variant == .light)
        #expect(HapiTheme.dark.variant == .dark)
        #expect(HapiTheme.oled.variant == .oled)
        #expect(!HapiTheme.light.isDark)
        #expect(HapiTheme.dark.isDark)
        #expect(HapiTheme.oled.isDark)
    }

    @Test func oledUsesPureBlackBackground() {
        #expect(HapiTheme.oled.background == Color(.sRGB, red: 0, green: 0, blue: 0, opacity: 1))
        // Everything else inherits the dark palette.
        #expect(HapiTheme.oled.textPrimary == HapiTheme.dark.textPrimary)
        #expect(HapiTheme.oled.diffAddedBackground == HapiTheme.dark.diffAddedBackground)
    }

    @Test func palettesAreDistinct() {
        #expect(HapiTheme.light != HapiTheme.dark)
        #expect(HapiTheme.dark != HapiTheme.oled)
    }

    @Test func resolveMapsColorScheme() {
        #expect(HapiTheme.resolve(for: .light) == .light)
        #expect(HapiTheme.resolve(for: .dark) == .dark)
        #expect(HapiTheme.resolve(for: .dark, oledDark: true) == .oled)
        #expect(HapiTheme.resolve(for: .light, oledDark: true) == .light)
        #expect(HapiTheme.resolve(for: .light, skin: .animePop) == .animePopLight)
        #expect(HapiTheme.resolve(for: .dark, skin: .celestialRpg) == .celestialDark)
        #expect(HapiTheme.resolve(for: .dark, oledDark: true, skin: .celestialRpg) == .celestialOled)
        #expect(HapiTheme.resolve(for: .light, skin: .cozyPixel) == .cozyPixelLight)
        #expect(HapiTheme.resolve(for: .dark, skin: .cozyPixel) == .cozyPixelDark)
        #expect(HapiTheme.resolve(for: .light, skin: .retroPixel) == .retroPixelLight)
        #expect(HapiTheme.resolve(for: .dark, skin: .cyberMecha) == .cyberMechaDark)
        #expect(HapiTheme.resolve(for: .light, skin: .sakuraShrine) == .sakuraLight)
        #expect(HapiTheme.resolve(for: .dark, skin: .forestTales) == .forestDark)
        #expect(HapiTheme.resolve(for: .light, skin: .oceanDepths) == .oceanLight)
        #expect(HapiTheme.resolve(for: .dark, skin: .sunsetArcade) == .sunsetDark)
        #expect(HapiTheme.resolve(for: .light, skin: .frostAurora) == .auroraLight)
        #expect(HapiTheme.resolve(for: .dark, skin: .royalObsidian) == .obsidianDark)
        #expect(HapiTheme.resolve(for: .light, skin: .eyeCarePaper) == .eyeCarePaperLight)
        #expect(HapiTheme.resolve(for: .dark, skin: .eyeCarePaper) == .eyeCarePaperDark)
        #expect(HapiTheme.resolve(for: .light, skin: .eyeCareSage) == .eyeCareSageLight)
        #expect(HapiTheme.resolve(for: .dark, skin: .eyeCareSage) == .eyeCareSageDark)
        #expect(HapiTheme.resolve(for: .dark, skin: .phantomCrimson) == .phantomCrimsonDark)
        #expect(HapiTheme.resolve(for: .light, skin: .inkWuxia) == .inkWuxiaLight)
        #expect(HapiTheme.resolve(for: .dark, skin: .hollowAbyss) == .hollowAbyssDark)
        #expect(HapiTheme.resolve(for: .light, skin: .candySwitch) == .candySwitchLight)
        #expect(HapiTheme.resolve(for: .dark, skin: .synthwave) == .synthwaveDark)
        #expect(HapiTheme.resolve(for: .dark, skin: .vaultPhosphor) == .vaultPhosphorDark)
    }
}
