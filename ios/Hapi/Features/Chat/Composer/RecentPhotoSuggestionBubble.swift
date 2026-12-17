import HapiClient
import HapiUI
import SwiftUI
import UIKit

/// Hosts the floating quick-attach bubble above a chat composer dock and manages
/// its foreground / screenshot observation lifecycle.
struct RecentPhotoSuggestionOverlay: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    let interactor: ChatInteractor

    @State private var controller = RecentPhotoSuggestionController()
    @State private var isVisible = false

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottomTrailing) {
                bubble
            }
            .onAppear {
                isVisible = true
                if scenePhase == .active {
                    controller.activate()
                }
            }
            .onDisappear {
                isVisible = false
                controller.deactivate()
            }
            .onChange(of: scenePhase) {
                if scenePhase == .active {
                    if isVisible { controller.activate() }
                } else {
                    controller.deactivate()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.userDidTakeScreenshotNotification)) { _ in
                if isVisible, scenePhase == .active {
                    controller.handleScreenshotTaken()
                }
            }
    }

    private var bubble: some View {
        Group {
            if let suggestion = controller.suggestion,
               !interactor.isSending,
               !interactor.scratchlistBusy,
               interactor.slashSuggestions.isEmpty {
                RecentPhotoSuggestionBubble(
                    suggestion: suggestion,
                    isAttaching: controller.isAttaching,
                    onSelect: attachSuggestion,
                    onDismiss: { controller.dismiss() }
                )
                .transition(.scale(scale: 0.9, anchor: .bottomTrailing).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .hapiReadingColumn()
        .padding(.bottom, 6)
        .animation(.snappy, value: controller.suggestion?.assetId)
    }

    private func attachSuggestion() {
        controller.attach(
            using: { loaded in
                let result = await AttachmentPreparer.prepare(
                    data: loaded.data,
                    filename: loaded.filename,
                    mimeType: loaded.mimeType
                )
                await AttachmentPreparer.ingest(result, into: interactor)
            },
            onFailure: {
                interactor.postNotice(String(localized: "Couldn't read the recent photo"))
            }
        )
    }
}

/// Floating quick-attach thumbnail card anchored above the composer's bottom-right
/// action area (WeChat "photo you may want to send" pattern). Tapping attaches
/// the photo to the composer tray without auto-sending; tapping `×` dismisses it.
struct RecentPhotoSuggestionBubble: View {
    @Environment(\.hapiTheme) private var theme

    let suggestion: RecentPhotoSuggestion
    let isAttaching: Bool
    let onSelect: () -> Void
    let onDismiss: () -> Void

    private var titleKey: LocalizedStringKey {
        suggestion.isScreenshot ? "Recent screenshot" : "Recent photo"
    }

    private var attachAccessibilityLabel: LocalizedStringKey {
        suggestion.isScreenshot ? "Attach recent screenshot" : "Attach recent photo"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 4) {
                Text(titleKey)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 2)
                Button {
                    HapiHaptics.light()
                    onDismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isAttaching)
                .accessibilityLabel("Dismiss photo suggestion")
                .accessibilityIdentifier("composer.recent-photo.dismiss")
            }

            Button {
                HapiHaptics.light()
                onSelect()
            } label: {
                ZStack {
                    if let image = UIImage(data: suggestion.thumbnailData) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 100, height: 112)
                            .clipped()
                            .opacity(isAttaching ? 0.45 : 1)
                    } else {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(.fill.secondary)
                            .frame(width: 100, height: 112)
                        Image(systemName: "photo")
                            .foregroundStyle(.secondary)
                    }
                    if isAttaching {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
                .frame(width: 100, height: 112)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(isAttaching)
            .accessibilityLabel(attachAccessibilityLabel)
            .accessibilityIdentifier("composer.recent-photo.attach")
        }
        .frame(width: 100)
        .padding(8)
        .modifier(RecentPhotoBubbleSurface(theme: theme))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("composer.recent-photo")
    }
}

private struct RecentPhotoBubbleSurface: ViewModifier {
    let theme: HapiTheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        if theme.hasCustomSkin {
            content
                .background(shape.fill(theme.surface.opacity(theme.isDark ? 0.94 : 0.97)))
                .clipShape(shape)
                .overlay(shape.strokeBorder(Color(uiColor: .separator).opacity(0.45), lineWidth: 0.5))
                .shadow(
                    color: theme.isDark ? Color.black.opacity(0.32) : Color.black.opacity(0.10),
                    radius: 10,
                    y: 3
                )
        } else if #available(iOS 26.0, *) {
            content
                .background(shape.fill(.regularMaterial.opacity(0.75)))
                .clipShape(shape)
                .glassEffect(.regular, in: shape)
                .shadow(color: .black.opacity(0.10), radius: 10, y: 3)
        } else {
            content
                .background(.regularMaterial, in: shape)
                .clipShape(shape)
                .overlay(shape.strokeBorder(Color(uiColor: .separator), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.12), radius: 10, y: 3)
        }
    }
}
