import SwiftUI

/// A raindrop's tags as accent-tinted pills, in one line. Size and background come from the
/// screen's `controlSize` and `pillStyle`.
struct TagList: View {
    let tags: [String]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(tags, id: \.self) { tag in
                Pill(tag)
            }
        }
        .pillTint(.accentColor)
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
