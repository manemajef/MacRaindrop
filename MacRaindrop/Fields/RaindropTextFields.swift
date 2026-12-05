import SwiftUI

/// A raindrop's text fields, for keyboard focus.
nonisolated enum RaindropField: Hashable, Sendable {
    case title, excerpt, note, link
}

/// A raindrop's title and description as full-width fields, as at the top of the inspector.
struct TitleDescriptionFields: View {
    private enum Style {
        static let titleFont: Font = .title3.weight(.semibold)
        static let titleLines = 1...6
        static let excerptLines = 1...10
    }

    let title: String
    let excerpt: String
    var titlePrompt = "Title"
    var focus: FocusState<RaindropField?>.Binding
    let onCommitTitle: (String) -> Void
    let onCommitExcerpt: (String) -> Void

    var body: some View {
        CommitTextField(
            value: title, prompt: titlePrompt, axis: .vertical, field: .title, focus: focus,
            commit: onCommitTitle
        )
        .font(Style.titleFont)
        .lineLimit(Style.titleLines)
        .fullWidthField()

        CommitTextField(
            value: excerpt, prompt: "Description", axis: .vertical, field: .excerpt, focus: focus,
            commit: onCommitExcerpt
        )
        .foregroundStyle(Color.fieldSecondary)
        .lineLimit(Style.excerptLines)
        .fullWidthField()
    }
}

/// A raindrop's note as a full-width field, gray, and lighter while empty.
struct NoteField: View {
    private enum Style {
        static let noteLines = 1...12
    }

    let note: String
    let isEmptyInServerCopy: Bool
    var focus: FocusState<RaindropField?>.Binding
    let onCommit: (String) -> Void

    var body: some View {
        CommitTextField(
            value: note, prompt: "Add notes", axis: .vertical, field: .note, focus: focus,
            commit: onCommit
        )
        .foregroundStyle(isEmptyInServerCopy ? Color.fieldTertiary : Color.fieldSecondary)
        .lineLimit(Style.noteLines)
        .fullWidthField()
    }
}

/// A raindrop's URL as a form row: gray and single-line until clicked, then expands to show the
/// full address.
struct URLRow: View {
    private enum Style {
        static let collapsedLines = 1...1
        static let expandedLines = 1...6
    }

    let link: String
    var prompt = "https://"
    var focus: FocusState<RaindropField?>.Binding
    let onCommit: (String) -> Void

    private var isFocused: Bool { focus.wrappedValue == .link }

    var body: some View {
        // The label, then the field across the rest of the row, so a short link starts at the
        // leading edge rather than the trailing one, where a form puts a labeled field's value,
        // and a long one stays beside the label rather than wrapping below it.
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            RowLabel(title: "URL", systemImage: "link")
            CommitTextField(
                value: link, prompt: prompt, axis: .vertical, field: .link, focus: focus,
                displayedValue: { $0.withoutScheme },
                commit: onCommit
            )
            // Gray until clicked, like an address bar.
            .foregroundStyle(isFocused ? Color.fieldPrimary : Color.fieldSecondary)
            // One line until clicked, then room to read and edit the whole URL. No truncation
            // mode: any truncation makes the field single-line, so it couldn't grow.
            .lineLimit(isFocused ? Style.expandedLines : Style.collapsedLines)
            .fullWidthField()
            .animation(.snappy, value: isFocused)
        }
    }
}

// MARK: - Previews

#Preview("Raindrop Text Fields") {
    @Previewable @State var title = "Designing Fluid Interfaces"
    @Previewable @State var excerpt = "Explore the gestures and motion design behind modern Apple interfaces."
    @Previewable @State var note = ""
    @Previewable @State var link = "https://developer.apple.com/videos/play/wwdc2018/803/"
    @Previewable @FocusState var focus: RaindropField?

    Form {
        Section {
            VStack {
                TitleDescriptionFields(
                    title: title,
                    excerpt: excerpt,
                    focus: $focus,
                    onCommitTitle: { title = $0 },
                    onCommitExcerpt: { excerpt = $0 }
                )
            }
            NoteField(note: note, isEmptyInServerCopy: note.isEmpty, focus: $focus) {
                note = $0
            }
        }
        Section {
            URLRow(link: link, focus: $focus) { link = $0 }
        }
    }
    .formStyle(.grouped)
    .frame(width: 325, height: 320)
}
