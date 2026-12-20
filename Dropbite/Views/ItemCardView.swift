import Quartz
import SwiftUI

/// One item in the grid: a rounded card that pops in, lifts when selected and
/// bounces when it is copied.
struct ItemCardView: View {
    let item: DropbiteItem
    /// Position inside its section, used to stagger the pop-in.
    let index: Int
    let isSelected: Bool
    let isNew: Bool
    let isPulsing: Bool
    let model: PanelViewModel

    @State private var appeared = false
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let shape = RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            preview
                .frame(maxWidth: .infinity)
                .frame(height: PanelMetrics.previewHeight)
                .clipped()
                .opacity(item.isMissing ? 0.4 : 1)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(ItemPresentation.caption(for: item))
                    .font(Theme.font(11.5, .semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(ItemPresentation.detail(for: item))
                    .font(Theme.font(10, .medium))
                    .foregroundStyle(item.isMissing ? Color.orange : Color.secondary)
                    .lineLimit(1)
                    .truncationMode(.head)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
        .background(Theme.card)
        .clipShape(shape)
        .overlay(shape.strokeBorder(isSelected ? Theme.accentDeep : Theme.hairline, lineWidth: isSelected ? 2.5 : 1))
        .overlay(alignment: .topLeading) { newBadge }
        .overlay(alignment: .topTrailing) { pinBadge }
        .overlay(alignment: .topTrailing) { stateBadge.offset(y: PanelMetrics.previewHeight - 30) }
        .shadow(
            color: Color.black.opacity(isSelected ? 0.2 : 0.04),
            radius: isSelected ? 10 : 2, y: isSelected ? 5 : 1)
        .scaleEffect(scale)
        .opacity(appeared ? 1 : 0)
        .animation(Theme.pop, value: isSelected)
        .animation(Theme.pop, value: hovering)
        .animation(Theme.pop, value: isPulsing)
        .animation(Theme.pop, value: item.isPinned)
        .overlay(ItemInteractionView(item: item, model: model))
        .onHover { hovering = $0 }
        .onAppear {
            guard !appeared else { return }
            if reduceMotion {
                appeared = true
            } else {
                withAnimation(Theme.pop.delay(Double(min(index, 11)) * 0.024 / Theme.motionSpeed)) { appeared = true }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ItemPresentation.accessibilityLabel(for: item))
        .accessibilityHint(L("Press Return to copy, Command Return to paste, Space to preview."))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
        .accessibilityAction { model.activate(item) }
    }

    private var scale: CGFloat {
        if !appeared { return 0.82 }
        if isPulsing { return 1.09 }
        if isSelected { return 1.035 }
        return hovering ? 1.018 : 1
    }

    // MARK: - Preview

    @ViewBuilder
    private var preview: some View {
        switch item.kind {
        case .text:
            Text(item.text ?? "")
                .font(.system(size: 11))
                .lineSpacing(1.5)
                .lineLimit(6)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(10)
                .background(Theme.field)
        case .link:
            VStack(alignment: .leading, spacing: 7) {
                SiteBadge(site: KindGrouper.site(of: item))
                Text(item.text ?? "")
                    .font(.system(size: 10.5))
                    .lineLimit(3)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(10)
            .background(Theme.field)
        case .screenshot, .recording, .image:
            ThumbnailView(item: item, core: model.core, fills: true)
                .background(Theme.field)
        case .file:
            ThumbnailView(item: item, core: model.core, fills: false)
                .padding(12)
                .background(Theme.field)
        }
    }

    // MARK: - Badges

    @ViewBuilder
    private var newBadge: some View {
        if isNew {
            NewDot().padding(8)
        }
    }

    @ViewBuilder
    private var pinBadge: some View {
        if item.isPinned {
            Image(systemName: "pin.fill")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(Theme.onAccent)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Theme.accent))
                .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
                .padding(7)
                .transition(.scale(scale: 0.1).combined(with: .opacity))
        }
    }

    @ViewBuilder
    private var stateBadge: some View {
        if item.isMissing {
            smallBadge("exclamationmark", color: .orange)
        } else if item.kind == .recording {
            smallBadge("video.fill", color: .black.opacity(0.55))
        } else if item.hasKeptCopy {
            smallBadge("arrow.down", color: .black.opacity(0.55))
        }
    }

    private func smallBadge(_ symbol: String, color: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 9, weight: .heavy))
            .foregroundStyle(.white)
            .frame(width: 20, height: 20)
            .background(Circle().fill(color))
            .padding(7)
    }
}

/// The marker on screenshots that arrived since the panel was last opened.
private struct NewDot: View {
    @State private var pulsing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle()
                .fill(Theme.accent.opacity(0.35))
                .frame(width: 10, height: 10)
                .scaleEffect(pulsing ? 2.2 : 1)
                .opacity(pulsing ? 0 : 1)
            Circle()
                .fill(Theme.accent)
                .frame(width: 10, height: 10)
                .overlay(Circle().strokeBorder(Theme.card, lineWidth: 1.5))
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) {
                pulsing = true
            }
        }
    }
}

/// Shows an item's thumbnail, loading it in the background.
struct ThumbnailView: View {
    let item: DropbiteItem
    let core: DropbiteCore
    /// True to fill the frame (pictures); false to fit inside it (file icons).
    var fills = true

    @State private var image: NSImage?

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if let image = image ?? core.cachedThumbnail(for: item) {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.medium)
                        .aspectRatio(contentMode: fills ? .fill : .fit)
                        .transition(.opacity)
                } else {
                    Image(systemName: placeholderSymbol)
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
        .animation(.easeOut(duration: 0.2), value: image != nil)
        .task(id: taskIdentity) {
            let loaded = await core.thumbnail(for: item)
            if !Task.isCancelled { image = loaded }
        }
    }

    /// Reload when the item's files or kept copy change.
    private var taskIdentity: String {
        "\(item.id)|\(item.blobHash ?? "")|\(item.isMissing)"
    }

    private var placeholderSymbol: String {
        switch item.kind {
        case .recording: return "video"
        case .file: return "doc"
        default: return "photo"
        }
    }
}

/// The Quick Look preview, shown over the grid inside the panel.
struct PreviewOverlay: View {
    let item: DropbiteItem
    let model: PanelViewModel

    @State private var resolvedURL: URL?
    @State private var didResolve = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title)
                        .font(Theme.font(14, .bold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(ItemPresentation.timestamp(for: item.createdAt, now: Date(), calendar: .current))
                        .font(Theme.font(11, .medium))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                KeyHint(keys: L("Space"), label: L("Close"))
                Button {
                    model.perform(.closePreview)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Theme.field))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Close preview"))
            }
            .padding(.horizontal, PanelMetrics.horizontalPadding)
            .frame(height: 56)

            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.card)
                .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                .padding([.horizontal, .bottom], PanelMetrics.horizontalPadding)
        }
        .background(Theme.background)
        .task(id: item.id) {
            // Finding the file touches the disk, so it happens off the main thread.
            let item = self.item
            let core = model.core
            resolvedURL = nil
            didResolve = false
            let url = await Task.detached(priority: .userInitiated) { core.exportURLs(for: item).first }.value
            guard !Task.isCancelled else { return }
            resolvedURL = url
            didResolve = true
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Preview of %@", item.title))
    }

    @ViewBuilder
    private var content: some View {
        switch item.kind {
        case .text, .link:
            ScrollView {
                Text(item.text ?? "")
                    .font(.system(size: 13, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
            }
        case .screenshot, .recording, .image, .file:
            if let url = resolvedURL {
                QuickLookPreview(url: url)
            } else if !didResolve {
                ProgressView().controlSize(.small)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(.orange)
                    Text(L("The original file is missing"))
                        .font(Theme.font(15, .bold))
                    Text(L("It was moved or deleted. You can remove this entry from Dropbite."))
                        .font(Theme.font(12.5))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// Wraps `QLPreviewView`, the same renderer the Finder uses for Quick Look.
struct QuickLookPreview: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> QLPreviewView {
        let view = QLPreviewView(frame: .zero, style: .normal) ?? QLPreviewView()
        view.autostarts = true
        view.previewItem = url as NSURL
        return view
    }

    func updateNSView(_ view: QLPreviewView, context: Context) {
        if (view.previewItem as? NSURL)?.absoluteURL != url.absoluteURL {
            view.previewItem = url as NSURL
        }
    }

    static func dismantleNSView(_ view: QLPreviewView, coordinator: ()) {
        view.close()
    }
}

/// A link's site as a colored initial. The same site always gets the same color, so
/// links that belong together are easy to spot. Nothing is fetched from the site.
struct SiteBadge: View {
    let site: String

    var body: some View {
        Group {
            if let initial = site.first(where: { $0.isLetter || $0.isNumber }) {
                Text(String(initial).uppercased())
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
            } else {
                Image(systemName: "link").font(.system(size: 12, weight: .bold))
            }
        }
        .foregroundStyle(.white)
        .frame(width: 26, height: 26)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(hue: Self.hue(for: site), saturation: 0.62, brightness: 0.78)))
        .accessibilityHidden(true)
    }

    /// A stable hue from the site name. `hashValue` changes between launches, so it is not used.
    static func hue(for site: String) -> Double {
        var hash: UInt32 = 2_166_136_261
        for byte in site.utf8 {
            hash = (hash ^ UInt32(byte)) &* 16_777_619
        }
        return Double(hash % 360) / 360
    }
}
