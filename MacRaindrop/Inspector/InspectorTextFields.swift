import SwiftUI

/// Editable title and description fields at the top of the inspector.
struct InspectorSummaryFields: View {
    private enum Style {
        static let titleFont: Font = .title3.weight(.semibold)
        static let titleLines = 1...6
        static let excerptLines = 1...10
    }

    let title: String
    let excerpt: String
    var focus: FocusState<InspectorFieldID?>.Binding
    let onCommitTitle: (String) -> Void
    let onCommitExcerpt: (String) -> Void

    var body: some View {
        CommitTextField(
            value: title, prompt: "Title", axis: .vertical, field: .title, focus: focus,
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

/// Editable note field in the inspector's first section.
struct InspectorNoteField: View {
    private enum Style {
        static let noteLines = 1...12
    }

    let note: String
    let isEmptyInServerCopy: Bool
    var focus: FocusState<InspectorFieldID?>.Binding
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

/// Editable URL row: gray and single-line until clicked, then expands to show the full address.
struct InspectorURLRow: View {
    private enum Style {
        static let collapsedLines = 1...1
        static let expandedLines = 1...6
    }

    let link: String
    var focus: FocusState<InspectorFieldID?>.Binding
    let onCommit: (String) -> Void

    private var isFocused: Bool { focus.wrappedValue == .link }

    var body: some View {
        CommitTextField(
            value: link, prompt: "https://", axis: .vertical, field: .link, focus: focus,
            displayedValue: { $0.withoutScheme },
            commit: onCommit
        ) {
            InspectorRowLabel(title: "URL", systemImage: "link")
        }
        // Gray until clicked, like an address bar.
        .foregroundStyle(isFocused ? Color.fieldPrimary : Color.fieldSecondary)
        // One line until clicked, then room to read and edit the whole URL. No truncation mode:
        // any truncation makes the field single-line, so it couldn't grow.
        .lineLimit(isFocused ? Style.expandedLines : Style.collapsedLines)
        // Leading either way, so clicking in changes as little as possible besides the scheme.
        .multilineTextAlignment(.leading)
        .animation(.snappy, value: isFocused)
    }
}

// MARK: - Previews

#Preview("Inspector Fields") {
    @Previewable @State var title = "Designing Fluid Interfaces"
    @Previewable @State var excerpt = "Explore the gestures and motion design behind modern Apple interfaces."
    @Previewable @State var note = ""
    @Previewable @State var link = "https://developer.apple.com/videos/play/wwdc2018/803/"
    @Previewable @FocusState var focus: InspectorFieldID?

    Form {
        Section {
            VStack {
                InspectorSummaryFields(
                    title: title,
                    excerpt: excerpt,
                    focus: $focus,
                    onCommitTitle: { title = $0 },
                    onCommitExcerpt: { excerpt = $0 }
                )
            }
            InspectorNoteField(note: note, isEmptyInServerCopy: note.isEmpty, focus: $focus) {
                note = $0
            }
        }
        Section {
            InspectorURLRow(link: link, focus: $focus) { link = $0 }
        }
    }
    .formStyle(.grouped)
    .frame(width: 325, height: 320)
}
