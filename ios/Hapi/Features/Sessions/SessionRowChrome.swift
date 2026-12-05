import HapiUI
import SwiftUI

/// Quiet activity indicator for session rows.
///
/// `ProgressView` is a UIKit-backed control: inside a recycled `List` cell it
/// stops animating when the cell is reconfigured, which read as a spinner
/// that "often fails". A `repeatForever` animation is equally fragile here —
/// cell reuse can drop the implicit transaction mid-flight, leaving a frozen
/// arc. This view instead derives the rotation from the timeline: every tick
/// computes the angle from the current date, so no animation state can be
/// lost. 125 ms ticks mirror the web's low-rate indicator ticker (8 Hz).
/// Reduced Motion keeps a static arc rather than a frozen mid-turn frame.
struct SessionSpinner: View {
    let color: Color
    /// Web marks running work in green and background-only work in blue.
    var lineWidth: CGFloat = 1.6

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// One turn per 2 s, the same period as the old system spinner.
    private static let turnDuration: TimeInterval = 2

    var body: some View {
        Group {
            if reduceMotion {
                ring(angle: 45)
            } else {
                TimelineView(.periodic(from: .now, by: 0.125)) { context in
                    ring(angle: Self.angle(at: context.date))
                }
            }
        }
        .padding(lineWidth / 2)
        .accessibilityLabel(Text("Running"))
    }

    private func ring(angle: Double) -> some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.25), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: 0.3)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(angle))
        }
    }

    private static func angle(at date: Date) -> Double {
        let turns = date.timeIntervalSinceReferenceDate / turnDuration
        return (turns - turns.rounded(.down)) * 360
    }
}

/// Web `sessionShare.activeShort` pill: a session whose public share link is
/// currently active.
struct SessionSharedBadge: View {
    @Environment(\.hapiTheme) private var theme
    let size: CGFloat

    private var tint: Color {
        theme.isDark ? Color(hex: 0x6EE7B7) : Color(hex: 0x047857)
    }

    var body: some View {
        Text("Shared")
            .font(.system(size: size * 0.78, weight: .medium))
            .foregroundStyle(tint)
            .padding(.horizontal, size * 0.34)
            .padding(.vertical, size * 0.12)
            .background(tint.opacity(0.12), in: Capsule())
            .fixedSize()
            .accessibilityLabel(Text("Active share"))
    }
}
