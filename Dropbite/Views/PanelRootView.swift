import SwiftUI

/// The whole panel: search field, tabs, the grid, and the hint bar.
struct PanelRootView: View {
    @ObservedObject var model: PanelViewModel
    @FocusState private var searchFocused: Bool
    @Namespace private var tabNamespace

    private let shape = RoundedRectangle(cornerRadius: Theme.panelRadius, style: .continuous)

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                header
                content
                footer
            }
            if let item = model.previewItem {
                PreviewOverlay(item: item, model: model)
                    .transition(.scale(scale: 0.96).combined(with: .opacity))
            }
            if model.isDropTargeted {
                DropOverlay(kind: model.buddyKind)
                    .transition(.opacity)
            }
            toast
        }
        .frame(width: PanelMetrics.width, height: PanelMetrics.height)
        .background(Theme.background.opacity(0.9))
        .background(VisualEffectBackground(material: .popover))
        .clipShape(shape)
        .overlay(shape.strokeBorder(Theme.hairline, lineWidth: 1))
        // The window itself has no shadow; this one follows the open animation.
        .shadow(color: .black.opacity(0.28), radius: 24, y: 12)
        .scaleEffect(model.isPresented ? 1 : 0.955)
        .opacity(model.isPresented ? 1 : 0)
        .padding(PanelMetrics.shadowMargin)
        .animation(Theme.smooth, value: model.previewItem?.id)
        .animation(Theme.smooth, value: model.isDropTargeted)
        .animation(Theme.pop, value: model.toast)
        .onAppear { searchFocused = true }
        .onChange(of: model.focusToken) { _ in searchFocused = true }
        // The accent follows the buddy, so a new character redraws everything.
        .id(model.buddyKind)
    }

    // MARK: - Header

    private var header: some View {
        VStack(spacing: 10) {
          HStack(spacing: 10) {
            // The same character that sits on screen. It opens up for a drop and
            // smiles when something was copied or pinned.
            BuddyArt(
                kind: model.buddyKind,
                open: model.isDropTargeted ? 1 : 0,
                happy: model.toast != nil,
                // It looks at the search field beside it.
                facesRight: true)
                .frame(width: 44, height: 44)
                .animation(Theme.pop, value: model.isDropTargeted)
                .animation(Theme.pop, value: model.toast)

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)

                TextField(L("Search screenshots, clipboard and pinned items"), text: $model.query)
                    .textFieldStyle(.plain)
                    .font(Theme.font(16))
                    .focused($searchFocused)
                    .accessibilityLabel(L("Search"))

                if !model.query.isEmpty {
                    Button {
                        model.query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                    .accessibilityLabel(L("Clear search"))
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background(RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: Theme.fieldRadius, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
            .animation(Theme.pop, value: model.query.isEmpty)
          }

            tabPicker
        }
        .padding(.horizontal, PanelMetrics.horizontalPadding)
        .padding(.top, PanelMetrics.horizontalPadding)
        .padding(.bottom, 4)
    }

    /// An iOS-style segmented control: the selected pill slides between segments.
    private var tabPicker: some View {
        HStack(spacing: 0) {
            ForEach(PanelTab.allCases, id: \.self) { tab in
                let isCurrent = tab == model.tab && !model.isSearching
                Button {
                    model.select(tab: tab)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.symbolName)
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(tab.title)
                            .font(Theme.font(12.5, isCurrent ? .semibold : .medium))
                    }
                    .foregroundStyle(isCurrent ? Color.primary : Color.secondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 26)
                    .background {
                        if isCurrent {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Theme.card)
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
                                .shadow(color: .black.opacity(0.06), radius: 2, y: 1)
                                .matchedGeometryEffect(id: "selected-tab", in: tabNamespace)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(isCurrent ? [.isSelected] : [])
                .help(L("%@ (⌘%ld)", tab.title, tab.rawValue + 1))
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.field))
        .animation(Theme.smooth, value: model.tab)
        .animation(Theme.smooth, value: model.isSearching)
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if model.sections.isEmpty {
            EmptyStateView(
                state: .make(
                    tab: model.tab, isSearching: model.isSearching, hasLoaded: model.hasLoaded,
                    buddy: model.buddyKind),
                kind: model.buddyKind)
        } else {
            grid
        }
    }

    private var grid: some View {
        let columns = Array(
            repeating: GridItem(.flexible(), spacing: PanelMetrics.gridSpacing),
            count: PanelMetrics.columns)
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(model.sections) { section in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(section.title)
                                .font(Theme.font(15, .semibold))
                                .tracking(-0.2)
                            Text("\(section.items.count)")
                                .font(Theme.font(12, .semibold))
                                .foregroundStyle(.tertiary)
                                .accessibilityHidden(true)
                        }
                        .padding(.top, 10)
                        .padding(.leading, 2)
                        .accessibilityAddTraits(.isHeader)

                        LazyVGrid(columns: columns, spacing: PanelMetrics.gridSpacing) {
                            ForEach(Array(section.items.enumerated()), id: \.element.id) { index, item in
                                ItemCardView(
                                    item: item,
                                    index: index,
                                    isSelected: model.isSelected(item),
                                    isNew: model.newItemIDs.contains(item.id),
                                    isPulsing: model.pulsingIDs.contains(item.id),
                                    model: model)
                                    .id(item.id)
                                    .transition(.asymmetric(
                                        insertion: .identity,
                                        removal: .scale(scale: 0.6).combined(with: .opacity)))
                            }
                        }
                    }
                }
                .padding(.horizontal, PanelMetrics.horizontalPadding)
                .padding(.bottom, 16)
            }
            .onChange(of: model.selection.cursor) { cursor in
                guard let cursor else { return }
                withAnimation(Theme.smooth) {
                    proxy.scrollTo(cursor)
                }
            }
        }
    }

    // MARK: - Toast

    @ViewBuilder
    private var toast: some View {
        if let message = model.toast {
            VStack {
                Spacer()
                HStack(spacing: 7) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.accent)
                    Text(message)
                        .font(Theme.font(12.5, .semibold))
                        .foregroundStyle(Theme.onInk)
                        .lineLimit(1)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Capsule(style: .continuous).fill(Theme.ink))
                .shadow(color: .black.opacity(0.18), radius: 12, y: 5)
                .padding(.bottom, 46)
            }
            .transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.8)))
            .allowsHitTesting(false)
            .accessibilityLabel(message)
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 14) {
            KeyHint(keys: "↩", label: L("Copy"))
            KeyHint(keys: "⌘↩", label: L("Paste"))
            KeyHint(keys: L("Space"), label: L("Preview"))
            KeyHint(keys: "⌘P", label: L("Pin"))
            KeyHint(keys: "⌫", label: L("Remove"))
            Spacer(minLength: 8)
            Text(statusText)
                .font(Theme.font(11, .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.horizontal, PanelMetrics.horizontalPadding + 2)
        .frame(height: 36)
        .overlay(alignment: .top) { Theme.hairline.frame(height: 1) }
        .accessibilityElement(children: .combine)
    }

    private var statusText: String {
        let selected = model.selection.selected.count
        if selected > 1 { return L("%ld selected", selected) }
        return model.itemCount == 1 ? L("1 item") : L("%ld items", model.itemCount)
    }
}

/// A key cap and what it does, shown in the hint bar.
struct KeyHint: View {
    let keys: String
    let label: String

    var body: some View {
        HStack(spacing: 5) {
            Text(keys)
                .font(Theme.font(10, .semibold))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
            Text(label)
                .font(Theme.font(11, .medium))
        }
        .foregroundStyle(.secondary)
    }
}

/// Shown while something is dragged over the panel.
private struct DropOverlay: View {
    let kind: BuddyKind
    @State private var lifted = false

    var body: some View {
        ZStack {
            Theme.background.opacity(0.9)
            RoundedRectangle(cornerRadius: Theme.panelRadius - 10, style: .continuous)
                .strokeBorder(Theme.accentDeep.opacity(0.7), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [8, 8]))
                .padding(12)
            VStack(spacing: 10) {
                BuddyArt(kind: kind, open: lifted ? 1 : 0.2, look: CGSize(width: 0, height: -0.6))
                    .frame(width: 132, height: 132)
                    .scaleEffect(lifted ? 1 : 0.6, anchor: .bottom)
                Text(L("Feed it to %@", kind.name))
                    .font(Theme.font(19, .semibold))
                Text(L("Drop to pin. Files stay where they are; Dropbite keeps a link."))
                    .font(Theme.font(12.5))
                    .foregroundStyle(.secondary)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            withAnimation(Theme.pop) { lifted = true }
        }
    }
}

/// The message shown when a tab or a search has nothing to display.
struct EmptyStateText {
    let symbol: String
    let title: String
    let message: String

    static func make(tab: PanelTab, isSearching: Bool, hasLoaded: Bool, buddy: BuddyKind = .dino) -> EmptyStateText {
        if !hasLoaded {
            return EmptyStateText(symbol: "tray", title: L("Loading…"), message: "")
        }
        if isSearching {
            return EmptyStateText(
                symbol: "magnifyingglass",
                title: L("No results"),
                message: L("Search looks at clipboard text, file names and the text inside your screenshots."))
        }
        switch tab {
        case .screenshots:
            return EmptyStateText(
                symbol: "camera.viewfinder",
                title: L("No screenshots yet"),
                message: L("Take a screenshot with ⇧⌘4 and it appears here. The file stays where macOS saved it."))
        case .clipboard:
            return EmptyStateText(
                symbol: "doc.on.clipboard",
                title: L("Nothing copied yet"),
                message: L("Text, images and files you copy show up here. Passwords from password managers are never recorded."))
        case .pinned:
            return EmptyStateText(
                symbol: "pin.fill",
                title: L("%@ is hungry", buddy.name),
                message: L("Drag files, folders, images, text or links onto %@ or this panel, or press ⌘P on any item. Pinned items never expire.", buddy.name))
        }
    }
}

/// An empty tab: the buddy, waiting, and one line of direction.
private struct EmptyStateView: View {
    let state: EmptyStateText
    let kind: BuddyKind
    @State private var floating = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 12) {
            BuddyArt(kind: kind, look: CGSize(width: 0, height: 0.4))
                .frame(width: 96, height: 96)
                .overlay(alignment: .topTrailing) {
                    Image(systemName: state.symbol)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.onInk)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Theme.ink))
                        .offset(x: 10, y: 2)
                }
                .scaleEffect(floating ? 1 : 0.7, anchor: .bottom)
                .accessibilityHidden(true)
            Text(state.title)
                .font(Theme.font(17, .semibold))
            Text(state.message)
                .font(Theme.font(12.5))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .frame(maxWidth: 360)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .onAppear {
            // One pop on arrival. Nothing here keeps animating, so an empty panel costs nothing.
            if reduceMotion {
                floating = true
            } else {
                withAnimation(Theme.pop) { floating = true }
            }
        }
    }
}

/// A translucent window background that follows light and dark mode.
struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
    }
}
