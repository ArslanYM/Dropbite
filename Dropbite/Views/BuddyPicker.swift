import SwiftUI

/// A row of characters to choose from. Each one opens its mouth under the pointer.
struct BuddyPicker: View {
    @Binding var selection: BuddyKind

    var body: some View {
        HStack(spacing: 8) {
            ForEach(BuddyKind.allCases) { kind in
                BuddyChoice(kind: kind, isSelected: kind == selection) {
                    selection = kind
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }
}

private struct BuddyChoice: View {
    let kind: BuddyKind
    let isSelected: Bool
    let choose: () -> Void

    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        Button(action: choose) {
            VStack(spacing: 4) {
                BuddyArt(kind: kind, open: hovering ? 1 : 0, happy: isSelected && !hovering)
                    .frame(width: 58, height: 58)
                Text(kind.name)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                Text(kind.species)
                    .font(.system(size: 10, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(shape.fill(BuddyPalette.of(kind).body.opacity(isSelected ? 0.2 : 0)))
            .overlay(shape.strokeBorder(
                isSelected ? BuddyPalette.of(kind).shade : Color.primary.opacity(0.1),
                lineWidth: isSelected ? 2 : 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Theme.pop, value: hovering)
        .animation(Theme.pop, value: isSelected)
        .accessibilityLabel(L("%@ the %@", kind.name, kind.species))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}
