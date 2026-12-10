import SwiftUI

/// A single tag rendered as a `Pill`.
///
/// Pass `onClick` to make it navigate to that tag on click. Without `onClick` (such as in
/// non-interactive previews), it stays a plain pill with no button or focus target.
struct TagLabel: View {
    let tag: String
    var onClick: (() -> Void)? = nil

    @State private var isHovered = false

    var body: some View {
        if let onClick {
            Button(action: onClick) {
                hoveredPill
            }
            .buttonStyle(.plain)
            .environment(\.pillIsInteractive, true)
            .onHover { isHovered = $0 }
            .pointerStyle(.link)
            .help("Show #\(tag)")
        } else {
            Pill(tag)
        }
    }

    @ViewBuilder
    private var hoveredPill: some View {
        if isHovered {
            Pill(tag)
                .overlay {
                    Capsule()
                        .fill(.primary.opacity(0.08))
                        .allowsHitTesting(false)
                }
                .foregroundStyle(.primary)
        } else {
            Pill(tag)
        }
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 12) {
        HStack(spacing: 4) {
            TagLabel(tag: "design")
            TagLabel(tag: "swiftui") {}
        }
        HStack(spacing: 4) {
            TagLabel(tag: "design")
            TagLabel(tag: "swiftui") {}
        }
        .pillStyle(.frosted)
    }
    .controlSize(.small)
    .foregroundStyle(.secondary)
    .padding()
}
