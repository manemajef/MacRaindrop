import SwiftUI

/// A raindrop's tags as accent-tinted pills, in one line. Size and background come from the
/// screen's `controlSize` and `pillStyle`.
struct TagList: View {
    let tags: [String]
    /// Between pills.
    var spacing: CGFloat = 4
    /// Tint for each pill's fill or glass. Pass `nil` for untinted neutral or clear-glass pills.
    var tint: Color? = .accentColor

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(tags, id: \.self) { tag in
                Pill(tag)
            }
        }
        .pillTint(tint)
        .foregroundStyle(.secondary)
    }
}

#Preview("Tag List") {
    VStack(alignment: .leading, spacing: 12) {
        TagList(tags: ["design", "swiftui", "to-read", "macos"])
        TagList(tags: ["design", "swiftui", "to-read", "macos"])
            .pillStyle(.glass)
    }
    .controlSize(.small)
    .padding()
}
