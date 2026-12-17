import SwiftUI

// MARK: - Skin Canvas Backgrounds (Airy, Calm Atmospheric Tints)

/// Renders the active skin's full-bleed atmospheric backdrop behind lists and
/// chats: curated tonal palette + gentle upper-edge motif that stays calm and
/// never competes with reading text.
public struct HapiCanvasBackground: View {
    @Environment(\.hapiTheme) private var theme

    public init() {}

    public var body: some View {
        ZStack {
            theme.background
            switch theme.skin {
            case .default:
                EmptyView()
            case .animePop:
                animePopCanvas
            case .celestialRpg:
                celestialCanvas
            case .cozyPixel:
                cozyTavernCanvas
            case .retroPixel:
                retroPixelCanvas
            case .cyberMecha:
                cyberMechaCanvas
            case .sakuraShrine:
                sakuraShrineCanvas
            case .forestTales:
                forestTalesCanvas
            case .oceanDepths:
                oceanDepthsCanvas
            case .sunsetArcade:
                sunsetArcadeCanvas
            case .frostAurora:
                frostAuroraCanvas
            case .royalObsidian:
                royalObsidianCanvas
            case .eyeCarePaper, .eyeCareSage:
                eyeCareSoftGlowCanvas
            case .phantomCrimson:
                phantomCrimsonCanvas
            case .inkWuxia:
                inkWuxiaCanvas
            case .hollowAbyss:
                hollowAbyssCanvas
            case .candySwitch:
                candySwitchCanvas
            case .synthwave:
                synthwaveCanvas
            case .vaultPhosphor:
                vaultPhosphorCanvas
            }
        }
        .allowsHitTesting(false)
    }

    // MARK: Anime Pop — soft sky-blue & coral glow + faint top-right halftone

    private var animePopCanvas: some View {
        Canvas { context, size in
            let wash = Gradient(colors: [
                theme.accent.opacity(theme.isDark ? 0.14 : 0.10),
                theme.accentSecondary.opacity(theme.isDark ? 0.06 : 0.05),
                .clear
            ])
            context.fill(
                Path(CGRect(x: 0, y: 0, width: size.width, height: 260)),
                with: .radialGradient(
                    wash,
                    center: CGPoint(x: size.width * 0.18, y: 24),
                    startRadius: 10,
                    endRadius: max(size.width * 0.85, 280)
                )
            )

            // Whisper-subtle halftone dots tucked in upper-right corner only
            let dotSpacing: CGFloat = 11
            let maxCol = Int(size.width / dotSpacing)
            let maxRow = min(Int(size.height / dotSpacing), 20)
            for row in 0...maxRow {
                for col in 0...maxCol {
                    let x = CGFloat(col) * dotSpacing
                    let y = CGFloat(row) * dotSpacing
                    let nx = x / max(size.width, 1)
                    let ny = y / max(CGFloat(maxRow) * dotSpacing, 1)
                    let weight = max(0, (nx * 0.85 + (1 - ny) * 0.75) - 0.78)
                    guard weight > 0.04 else { continue }
                    let r = min(1.8, weight * 2.1)
                    context.fill(
                        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                        with: .color(theme.halftoneColor.opacity(min(0.85, weight * 1.2)))
                    )
                }
            }
        }
    }

    // MARK: Celestial RPG — starry nebula wash + delicate top astrolabe arc

    private var celestialCanvas: some View {
        Canvas { context, size in
            let nebula = Gradient(colors: [
                theme.popPurple.opacity(theme.isDark ? 0.18 : 0.10),
                theme.accent.opacity(theme.isDark ? 0.08 : 0.05),
                .clear
            ])
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .radialGradient(
                    nebula,
                    center: CGPoint(x: size.width * 0.76, y: 80),
                    startRadius: 10,
                    endRadius: max(size.width * 0.90, 300)
                )
            )

            // Delicate top-left astrolabe arc
            let center = CGPoint(x: size.width * 0.24, y: 12)
            for (r, op) in [(146.0 as CGFloat, theme.isDark ? 0.16 : 0.12), (112.0, theme.isDark ? 0.10 : 0.08)] {
                context.stroke(
                    Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                    with: .color(theme.halftoneColor.opacity(op * 3.5)),
                    lineWidth: 0.75
                )
            }

            // Quiet scattered star specks
            let stars: [(CGFloat, CGFloat, CGFloat)] = [
                (0.68, 78, 3.0), (0.84, 114, 2.2), (0.58, 126, 1.8),
                (0.90, 210, 2.2), (0.14, 240, 2.0), (0.86, 460, 2.0)
            ]
            for (nx, y, r) in stars {
                guard y < size.height else { continue }
                context.fill(
                    Self.fourPointStar(center: CGPoint(x: size.width * nx, y: y), radius: r),
                    with: .color(theme.accent.opacity(theme.isDark ? 0.34 : 0.22))
                )
            }
        }
    }

    // MARK: Cozy Tavern — warm lantern glow & whisper-soft timber warmth

    private var cozyTavernCanvas: some View {
        Canvas { context, size in
            let glow = Gradient(colors: [
                theme.popYellow.opacity(theme.isDark ? 0.14 : 0.18),
                theme.accent.opacity(theme.isDark ? 0.05 : 0.06),
                .clear
            ])
            context.fill(
                Path(CGRect(x: 0, y: 0, width: size.width, height: 260)),
                with: .linearGradient(
                    glow,
                    startPoint: CGPoint(x: size.width * 0.5, y: 0),
                    endPoint: CGPoint(x: size.width * 0.5, y: 260)
                )
            )
        }
    }

    // MARK: Retro Pixel — clean handheld tint + faint upper dot-matrix

    private var retroPixelCanvas: some View {
        Canvas { context, size in
            let wash = Gradient(colors: [
                theme.accent.opacity(theme.isDark ? 0.12 : 0.09),
                .clear
            ])
            context.fill(
                Path(CGRect(x: 0, y: 0, width: size.width, height: 220)),
                with: .linearGradient(
                    wash,
                    startPoint: CGPoint(x: size.width * 0.5, y: 0),
                    endPoint: CGPoint(x: size.width * 0.5, y: 220)
                )
            )

            let step: CGFloat = 16
            let cols = Int(size.width / step)
            let rows = min(Int(size.height / step), 14)
            for r in 0...rows {
                let fade = max(0, 1.0 - CGFloat(r) / CGFloat(max(rows, 1)))
                guard fade > 0.12 else { continue }
                for c in 0...cols {
                    let rect = CGRect(x: CGFloat(c) * step + 4, y: CGFloat(r) * step + 4, width: 1.8, height: 1.8)
                    context.fill(
                        Path(rect),
                        with: .color(theme.halftoneColor.opacity(fade * 0.65))
                    )
                }
            }
        }
    }

    // MARK: Neon Mecha — sleek top cyan/orange atmospheric wash

    private var cyberMechaCanvas: some View {
        Canvas { context, size in
            let wash = Gradient(colors: [
                theme.accent.opacity(theme.isDark ? 0.14 : 0.08),
                theme.accentSecondary.opacity(theme.isDark ? 0.05 : 0.04),
                .clear
            ])
            context.fill(
                Path(CGRect(x: 0, y: 0, width: size.width, height: 260)),
                with: .radialGradient(
                    wash,
                    center: CGPoint(x: size.width * 0.80, y: 20),
                    startRadius: 12,
                    endRadius: max(size.width * 0.85, 280)
                )
            )
        }
    }

    // MARK: Sakura Shrine — soft blush moon wash & sparse drifting petals

    private var sakuraShrineCanvas: some View {
        Canvas { context, size in
            let wash = Gradient(colors: [
                theme.accent.opacity(theme.isDark ? 0.14 : 0.10),
                .clear
            ])
            context.fill(
                Path(CGRect(x: 0, y: 0, width: size.width, height: 260)),
                with: .radialGradient(
                    wash,
                    center: CGPoint(x: size.width * 0.82, y: 40),
                    startRadius: 10,
                    endRadius: max(size.width * 0.80, 260)
                )
            )

            let petals: [(CGFloat, CGFloat, CGFloat, Double)] = [
                (0.16, 76, 7.0, -0.4), (0.76, 72, 7.5, 0.35), (0.88, 128, 6.0, -0.55)
            ]
            for (nx, y, r, angle) in petals {
                guard y < size.height else { continue }
                var petal = Path()
                petal.move(to: CGPoint(x: 0, y: -r))
                petal.addQuadCurve(to: CGPoint(x: 0, y: r), control: CGPoint(x: r * 0.85, y: 0))
                petal.addQuadCurve(to: CGPoint(x: 0, y: -r), control: CGPoint(x: -r * 0.85, y: 0))
                let t = CGAffineTransform(translationX: size.width * nx, y: y).rotated(by: angle)
                context.fill(
                    petal.applying(t),
                    with: .color(theme.halftoneColor.opacity(0.75))
                )
            }
        }
    }

    // MARK: Forest Tales — sunlit meadow wash & soft firefly glow

    private var forestTalesCanvas: some View {
        Canvas { context, size in
            let wash = Gradient(colors: [
                theme.accent.opacity(theme.isDark ? 0.14 : 0.10),
                theme.popYellow.opacity(theme.isDark ? 0.05 : 0.06),
                .clear
            ])
            context.fill(
                Path(CGRect(x: 0, y: 0, width: size.width, height: 260)),
                with: .radialGradient(
                    wash,
                    center: CGPoint(x: size.width * 0.22, y: 24),
                    startRadius: 12,
                    endRadius: max(size.width * 0.85, 280)
                )
            )

            let orbs: [(CGFloat, CGFloat, CGFloat, Color)] = [
                (0.20, 82, 3.2, theme.popYellow),
                (0.78, 72, 3.8, theme.accent),
                (0.87, 122, 2.8, theme.popYellow)
            ]
            for (nx, y, r, color) in orbs {
                guard y < size.height else { continue }
                let cx = size.width * nx
                context.fill(
                    Path(ellipseIn: CGRect(x: cx - r * 2.2, y: y - r * 2.2, width: r * 4.4, height: r * 4.4)),
                    with: .color(color.opacity(theme.isDark ? 0.10 : 0.08))
                )
                context.fill(
                    Path(ellipseIn: CGRect(x: cx - r, y: y - r, width: r * 2, height: r * 2)),
                    with: .color(color.opacity(theme.isDark ? 0.42 : 0.34))
                )
            }
        }
    }

    // MARK: Ocean Depths — seafoam caustic wash & faint rising bubbles

    private var oceanDepthsCanvas: some View {
        Canvas { context, size in
            let wash = Gradient(colors: [
                theme.accent.opacity(theme.isDark ? 0.16 : 0.12),
                theme.popPurple.opacity(theme.isDark ? 0.06 : 0.04),
                .clear
            ])
            context.fill(
                Path(CGRect(x: 0, y: 0, width: size.width, height: 280)),
                with: .radialGradient(
                    wash,
                    center: CGPoint(x: size.width * 0.72, y: 20),
                    startRadius: 10,
                    endRadius: max(size.width * 0.85, 280)
                )
            )

            let bubbles: [(CGFloat, CGFloat, CGFloat)] = [
                (0.16, 82, 5.5), (0.23, 110, 3.0), (0.78, 76, 6.5), (0.86, 118, 3.8)
            ]
            for (nx, y, r) in bubbles {
                guard y < size.height else { continue }
                let cx = size.width * nx
                context.stroke(
                    Path(ellipseIn: CGRect(x: cx - r, y: y - r, width: r * 2, height: r * 2)),
                    with: .color(theme.accent.opacity(theme.isDark ? 0.32 : 0.24)),
                    lineWidth: 0.9
                )
            }
        }
    }

    // MARK: Sunset Arcade — warm apricot-to-violet dusk horizon glow

    private var sunsetArcadeCanvas: some View {
        Canvas { context, size in
            let horizon = Gradient(colors: [
                theme.accent.opacity(theme.isDark ? 0.18 : 0.13),
                theme.accentSecondary.opacity(theme.isDark ? 0.10 : 0.07),
                .clear
            ])
            context.fill(
                Path(CGRect(x: 0, y: 0, width: size.width, height: 270)),
                with: .linearGradient(
                    horizon,
                    startPoint: CGPoint(x: size.width * 0.25, y: 0),
                    endPoint: CGPoint(x: size.width * 0.75, y: 270)
                )
            )
        }
    }

    // MARK: Frost Aurora — northern lights curtain & delicate snow specks

    private var frostAuroraCanvas: some View {
        Canvas { context, size in
            let aurora = Gradient(colors: [
                theme.accent.opacity(theme.isDark ? 0.16 : 0.10),
                theme.accentSecondary.opacity(theme.isDark ? 0.12 : 0.08),
                .clear
            ])
            context.fill(
                Path(CGRect(x: 0, y: 0, width: size.width, height: 280)),
                with: .radialGradient(
                    aurora,
                    center: CGPoint(x: size.width * 0.30, y: 16),
                    startRadius: 12,
                    endRadius: max(size.width * 0.90, 290)
                )
            )

            let flakes: [(CGFloat, CGFloat, CGFloat)] = [
                (0.18, 76, 2.2), (0.62, 68, 2.5), (0.82, 98, 2.0), (0.90, 146, 1.8)
            ]
            for (nx, y, r) in flakes {
                guard y < size.height else { continue }
                let cx = size.width * nx
                context.fill(
                    Path(ellipseIn: CGRect(x: cx - r, y: y - r, width: r * 2, height: r * 2)),
                    with: .color(theme.accent.opacity(theme.isDark ? 0.36 : 0.28))
                )
            }
        }
    }

    // MARK: Royal Obsidian — subtle champagne-gold luxury sheen

    private var royalObsidianCanvas: some View {
        Canvas { context, size in
            let sheen = Gradient(colors: [
                theme.accent.opacity(theme.isDark ? 0.12 : 0.08),
                theme.accentSecondary.opacity(theme.isDark ? 0.04 : 0.03),
                .clear
            ])
            context.fill(
                Path(CGRect(x: 0, y: 0, width: size.width, height: 250)),
                with: .radialGradient(
                    sheen,
                    center: CGPoint(x: size.width * 0.80, y: 12),
                    startRadius: 10,
                    endRadius: max(size.width * 0.85, 280)
                )
            )
        }
    }

    // MARK: Eye Care — whisper-soft morning light / tea mist wash

    private var eyeCareSoftGlowCanvas: some View {
        Canvas { context, size in
            let wash = Gradient(colors: [
                theme.accent.opacity(theme.isDark ? 0.10 : 0.08),
                theme.popYellow.opacity(theme.isDark ? 0.04 : 0.05),
                .clear
            ])
            context.fill(
                Path(CGRect(x: 0, y: 0, width: size.width, height: 240)),
                with: .radialGradient(
                    wash,
                    center: CGPoint(x: size.width * 0.28, y: 12),
                    startRadius: 10,
                    endRadius: max(size.width * 0.85, 260)
                )
            )
        }
    }

    // MARK: Phantom Crimson — Persona diagonal velvet crimson wash

    private var phantomCrimsonCanvas: some View {
        Canvas { context, size in
            var slash = Path()
            slash.move(to: CGPoint(x: 0, y: 0))
            slash.addLine(to: CGPoint(x: size.width, y: 0))
            slash.addLine(to: CGPoint(x: size.width, y: 120))
            slash.addLine(to: CGPoint(x: 0, y: 190))
            slash.closeSubpath()
            let grad = Gradient(colors: [
                theme.accent.opacity(theme.isDark ? 0.20 : 0.12),
                theme.accent.opacity(0.02),
                .clear
            ])
            context.fill(
                slash,
                with: .linearGradient(grad, startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: size.width * 0.6, y: 190))
            )
        }
    }

    // MARK: Ink Wuxia — soft celadon distant mountain mist

    private var inkWuxiaCanvas: some View {
        Canvas { context, size in
            var ridge = Path()
            ridge.move(to: CGPoint(x: 0, y: 145))
            ridge.addQuadCurve(to: CGPoint(x: size.width * 0.45, y: 96), control: CGPoint(x: size.width * 0.22, y: 84))
            ridge.addQuadCurve(to: CGPoint(x: size.width, y: 132), control: CGPoint(x: size.width * 0.74, y: 112))
            ridge.addLine(to: CGPoint(x: size.width, y: 0))
            ridge.addLine(to: CGPoint(x: 0, y: 0))
            ridge.closeSubpath()
            let mist = Gradient(colors: [
                theme.accent.opacity(theme.isDark ? 0.14 : 0.10),
                .clear
            ])
            context.fill(
                ridge,
                with: .linearGradient(mist, startPoint: CGPoint(x: size.width * 0.5, y: 0), endPoint: CGPoint(x: size.width * 0.5, y: 150))
            )
        }
    }

    // MARK: Hollow Abyss — moonlit silver halo & drifting soul motes

    private var hollowAbyssCanvas: some View {
        Canvas { context, size in
            let moon = Gradient(colors: [
                theme.accent.opacity(theme.isDark ? 0.15 : 0.10),
                .clear
            ])
            context.fill(
                Path(CGRect(x: 0, y: 0, width: size.width, height: 280)),
                with: .radialGradient(
                    moon,
                    center: CGPoint(x: size.width * 0.75, y: 24),
                    startRadius: 8,
                    endRadius: max(size.width * 0.85, 280)
                )
            )
            let motes: [(CGFloat, CGFloat, CGFloat)] = [
                (0.18, 84, 2.2), (0.72, 72, 2.8), (0.86, 118, 2.0), (0.32, 138, 1.8)
            ]
            for (nx, y, r) in motes {
                guard y < size.height else { continue }
                let cx = size.width * nx
                context.fill(
                    Path(ellipseIn: CGRect(x: cx - r, y: y - r, width: r * 2, height: r * 2)),
                    with: .color(theme.accent.opacity(theme.isDark ? 0.42 : 0.28))
                )
            }
        }
    }

    // MARK: Candy Switch — pastel strawberry-mint glow & tiny joy dots

    private var candySwitchCanvas: some View {
        Canvas { context, size in
            let leftGlow = Gradient(colors: [
                theme.accent.opacity(theme.isDark ? 0.14 : 0.11),
                .clear
            ])
            context.fill(
                Path(CGRect(x: 0, y: 0, width: size.width, height: 250)),
                with: .radialGradient(leftGlow, center: CGPoint(x: size.width * 0.18, y: 24), startRadius: 8, endRadius: 220)
            )
            let rightGlow = Gradient(colors: [
                theme.accentSecondary.opacity(theme.isDark ? 0.12 : 0.10),
                .clear
            ])
            context.fill(
                Path(CGRect(x: 0, y: 0, width: size.width, height: 250)),
                with: .radialGradient(rightGlow, center: CGPoint(x: size.width * 0.84, y: 36), startRadius: 8, endRadius: 210)
            )
        }
    }

    // MARK: Synthwave — outrun magenta-to-cyan dusk horizon wash

    private var synthwaveCanvas: some View {
        Canvas { context, size in
            let outrun = Gradient(colors: [
                theme.accent.opacity(theme.isDark ? 0.18 : 0.11),
                theme.accentSecondary.opacity(theme.isDark ? 0.11 : 0.07),
                .clear
            ])
            context.fill(
                Path(CGRect(x: 0, y: 0, width: size.width, height: 280)),
                with: .linearGradient(outrun, startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: size.width, y: 260))
            )
        }
    }

    // MARK: Vault Phosphor — subtle CRT phosphor top glow & faint scanlines

    private var vaultPhosphorCanvas: some View {
        Canvas { context, size in
            let phosphor = Gradient(colors: [
                theme.accent.opacity(theme.isDark ? 0.13 : 0.08),
                .clear
            ])
            context.fill(
                Path(CGRect(x: 0, y: 0, width: size.width, height: 240)),
                with: .linearGradient(phosphor, startPoint: CGPoint(x: size.width * 0.5, y: 0), endPoint: CGPoint(x: size.width * 0.5, y: 240))
            )
            // Whisper-faint CRT scanlines confined to the top 140pt behind the nav bar
            var y: CGFloat = 4
            while y < 140 {
                let fade = max(0, 1.0 - y / 140.0)
                var line = Path()
                line.move(to: CGPoint(x: 0, y: y))
                line.addLine(to: CGPoint(x: size.width, y: y))
                context.stroke(
                    line,
                    with: .color(theme.halftoneColor.opacity(fade * 0.35)),
                    lineWidth: 0.6
                )
                y += 6
            }
        }
    }

    static func fourPointStar(center: CGPoint, radius: CGFloat) -> Path {
        let inner = radius * 0.28
        var path = Path()
        path.move(to: CGPoint(x: center.x, y: center.y - radius))
        path.addLine(to: CGPoint(x: center.x + inner, y: center.y - inner))
        path.addLine(to: CGPoint(x: center.x + radius, y: center.y))
        path.addLine(to: CGPoint(x: center.x + inner, y: center.y + inner))
        path.addLine(to: CGPoint(x: center.x, y: center.y + radius))
        path.addLine(to: CGPoint(x: center.x - inner, y: center.y + inner))
        path.addLine(to: CGPoint(x: center.x - radius, y: center.y))
        path.addLine(to: CGPoint(x: center.x - inner, y: center.y - inner))
        path.closeSubpath()
        return path
    }
}

// MARK: - Frameless Tonal Surface & Bubble Chrome Modifiers

/// Borderless soft tonal card (tool calls, reasoning, permissions, status).
public struct HapiCardChromeModifier: ViewModifier {
    @Environment(\.hapiTheme) private var theme
    let cornerRadius: CGFloat
    let accentBarColor: Color?
    let showBar: Bool

    public func body(content: Content) -> some View {
        let radius = theme.hasCustomSkin ? max(cornerRadius, 12) : cornerRadius
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if theme.hasCustomSkin {
            content
                .background(shape.fill(theme.surface.opacity(theme.isDark ? 0.82 : 0.88)))
                .clipShape(shape)
        } else {
            content
                .background(theme.surface)
                .clipShape(shape)
        }
    }
}

/// User message bubble: crisp gradient fill with soft glow, zero harsh outline.
public struct HapiUserBubbleChromeModifier: ViewModifier {
    @Environment(\.hapiTheme) private var theme

    public func body(content: Content) -> some View {
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: 16,
            bottomLeadingRadius: 16,
            bottomTrailingRadius: 4,
            topTrailingRadius: 16,
            style: .continuous
        )
        if theme.hasCustomSkin {
            content
                .foregroundStyle(theme.userBubbleForeground)
                .background(
                    shape.fill(
                        LinearGradient(
                            colors: [theme.userBubbleStart, theme.userBubbleEnd],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                )
                .clipShape(shape)
                .shadow(color: theme.glowColor, radius: 6, y: 2)
        } else {
            content
                .foregroundStyle(theme.userBubbleForeground)
                .background(shape.fill(theme.userBubbleStart))
                .overlay(shape.strokeBorder(theme.userBubbleBorder, lineWidth: 1))
                .clipShape(shape)
        }
    }
}

/// Soft borderless tinted avatar tile.
public struct HapiAvatarFrameModifier: ViewModifier {
    @Environment(\.hapiTheme) private var theme
    let size: CGFloat
    let tint: Color?
    let isArchived: Bool

    public func body(content: Content) -> some View {
        if theme.hasCustomSkin {
            let boxSize = size + 6
            let base = tint ?? theme.accent
            let corner: CGFloat = theme.skin == .celestialRpg ? boxSize * 0.5 : 10
            let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
            content
                .frame(width: boxSize, height: boxSize)
                .background(
                    shape.fill(base.opacity(isArchived ? 0.08 : (theme.isDark ? 0.18 : 0.12)))
                )
        } else {
            content
                .frame(width: size, height: size)
        }
    }
}

// MARK: - Borderless Grouped Section Panel (Session List)

public enum HapiPanelPosition: Equatable, Hashable, Sendable {
    case single
    case top
    case middle
    case bottom

    public var isTop: Bool { self == .single || self == .top }
    public var isBottom: Bool { self == .single || self == .bottom }

    public static func forIndex(_ index: Int, count: Int) -> HapiPanelPosition {
        if count <= 1 { return .single }
        if index <= 0 { return .top }
        if index >= count - 1 { return .bottom }
        return .middle
    }
}

/// Clean, borderless translucent grouped surface row for the session list:
/// zero outer outline boxes, zero vertical gaps between sibling rows,
/// whisper-thin inset hairline dividers, and gentle running-row tint.
public struct HapiGroupedRowChromeModifier: ViewModifier {
    @Environment(\.hapiTheme) private var theme
    let position: HapiPanelPosition
    let accentBarColor: Color?
    let isHighlighted: Bool
    let dividerLeadingInset: CGFloat

    public func body(content: Content) -> some View {
        let radius: CGFloat = 14
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: position.isTop ? radius : 0,
            bottomLeadingRadius: position.isBottom ? radius : 0,
            bottomTrailingRadius: position.isBottom ? radius : 0,
            topTrailingRadius: position.isTop ? radius : 0,
            style: .continuous
        )
        content
            .background {
                shape.fill(theme.surface.opacity(theme.hasCustomSkin ? (theme.isDark ? 0.78 : 0.86) : 1.0))
                    .overlay {
                        if theme.hasCustomSkin && isHighlighted {
                            shape.fill(theme.accent.opacity(theme.isDark ? 0.08 : 0.05))
                        }
                    }
            }
            .overlay(alignment: .bottom) {
                if !position.isBottom {
                    Rectangle()
                        .fill(theme.divider.opacity(theme.hasCustomSkin ? 0.65 : 1.0))
                        .frame(height: 0.6)
                        .padding(.leading, dividerLeadingInset)
                        .padding(.trailing, 12)
                        .allowsHitTesting(false)
                }
            }
            .clipShape(shape)
    }
}

public extension View {
    func hapiCardChrome(
        cornerRadius: CGFloat = 12,
        accentBarColor: Color? = nil,
        showBar: Bool = true
    ) -> some View {
        modifier(HapiCardChromeModifier(
            cornerRadius: cornerRadius,
            accentBarColor: accentBarColor,
            showBar: showBar
        ))
    }

    func hapiGroupedRowChrome(
        position: HapiPanelPosition,
        accentBarColor: Color? = nil,
        isHighlighted: Bool = false,
        dividerLeadingInset: CGFloat = 58
    ) -> some View {
        modifier(HapiGroupedRowChromeModifier(
            position: position,
            accentBarColor: accentBarColor,
            isHighlighted: isHighlighted,
            dividerLeadingInset: dividerLeadingInset
        ))
    }

    func hapiUserBubbleChrome() -> some View {
        modifier(HapiUserBubbleChromeModifier())
    }

    func hapiAvatarFrame(size: CGFloat, tint: Color? = nil, isArchived: Bool = false) -> some View {
        modifier(HapiAvatarFrameModifier(size: size, tint: tint, isArchived: isArchived))
    }
}
