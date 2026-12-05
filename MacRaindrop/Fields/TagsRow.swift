import SwiftUI

/// A raindrop's tags as a form row: `#`, the tags as pills with a remove button, a field for
/// adding one, and `+` at the end.
///
/// Typing offers the library's matching tags in the system's completion menu, ranked by
/// `TagMatcher`. Return adds what's typed, and Delete in an empty field removes the last tag.
/// Every change goes to `commit` with the whole list, so each is one write.
///
/// The field keeps Return to itself, so it never also saves a sheet around it. In a sheet, give
/// it `onSubmitEmpty`: Return in the empty field then saves, as it would in any other field.
struct TagsRow: View {
    let tags: [String]
    /// Every known tag, most used first.
    let knownTags: [String]
    var prompt = "Add tag"
    /// What Return does with nothing typed, such as saving the sheet the row is in.
    var onSubmitEmpty: (() -> Void)?
    let commit: ([String]) -> Void

    @State private var text = ""
    @FocusState private var isFocused: Bool

    private var suggestions: [String] {
        TagMatcher(known: knownTags).matches(for: text, excluding: tags)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            // The row's label, lined up with the icons of the rows around it.
            RowIcon(systemImage: "number")

            FlowLayout(spacing: 6) {
                ForEach(tags, id: \.self) { tag in
                    Pill(tag, onRemove: { commit(tags.filter { $0 != tag }) })
                        .pillTint(.accentColor)
                        .transition(.scale(scale: 0.8).combined(with: .opacity))
                }
                // A prompt with the label hidden: in a form, a text field's title is drawn as a
                // label beside it rather than as its placeholder.
                TextField(text: $text, prompt: Text(prompt)) { Text(prompt) }
                    .labelsHidden()
                    .textFieldStyle(.plain)
                    .focused($isFocused)
                    // `FlowLayout` places each item at its ideal width, which for a text field is
                    // wide enough to push it onto a line of its own.
                    .frame(minWidth: 80, idealWidth: 90)
                    .textInputSuggestions {
                        ForEach(suggestions, id: \.self) { tag in
                            Text(tag).textInputCompletion(tag)
                        }
                    }
                    .onSubmit(addTypedTag)
                    // Return here adds a tag, and never also submits a sheet around the row.
                    .submitScope()
                    .onKeyPress(.delete) {
                        guard text.isEmpty, let last = tags.last else { return .ignored }
                        commit(tags.filter { $0 != last })
                        return .handled
                    }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

//            Button("Add Tag", systemImage: "plus") {
//                if text.trimmingCharacters(in: .whitespaces).isEmpty {
//                    isFocused = true
//                } else {
//                    addTypedTag()
//                }
//            }
//            .labelStyle(.iconOnly)
//            .buttonStyle(.plain)
//            .font(.callout.weight(.semibold))
//            .foregroundStyle(.secondary)
//            .help("Add Tag")
        }
        .animation(.snappy, value: tags)
    }

    /// Adds the field's text as a tag, dropping spaces around it and any leading `#`. With
    /// nothing typed, hands Return to `onSubmitEmpty`.
    private func addTypedTag() {
        let tag = text.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        if text.isEmpty { onSubmitEmpty?() }
        text = ""
        guard !tag.isEmpty, !tags.contains(tag) else { return }
        commit(tags + [tag])
    }
}

#Preview {
    @Previewable @State var tags = ["design", "swiftui", "to-read"]
    Form {
        Section {
            TagsRow(tags: tags, knownTags: ["design", "development", "swift", "swiftui", "to-read", "reading"]) {
                tags = $0
            }
        }
    }
    .formStyle(.grouped)
    .pillStyle(.glass)
    .frame(width: 300)
}
