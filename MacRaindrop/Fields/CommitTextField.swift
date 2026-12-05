import SwiftUI

/// A standard text field that keeps what's typed to itself until Return or leaving the field,
/// then hands it to `commit` if it changed. Escape puts the saved value back.
///
/// The label is the field's label, as for any `TextField`; a grouped form shows it beside the
/// field, and `.labelsHidden()` leaves just the prompt.
///
/// `displayedValue` shows a shorter form while the field isn't being edited, such as a URL
/// without its scheme; clicking in shows the real value.
struct CommitTextField<Field: Hashable, Label: View>: View {
    let value: String
    var prompt: String
    var axis: Axis = .horizontal
    /// This field's value in `focus`.
    let field: Field
    var focus: FocusState<Field?>.Binding
    var displayedValue: (String) -> String = { $0 }
    let commit: (String) -> Void
    @ViewBuilder var label: () -> Label

    @State private var text = ""
    /// Whether `text` holds the real value being edited, rather than the displayed form.
    @State private var isEditing = false

    private var isFocused: Bool { focus.wrappedValue == field }

    var body: some View {
        TextField(text: $text, prompt: Text(prompt), axis: axis, label: label)
            .focused(focus, equals: field)
            .onAppear { text = displayedValue(value) }
            // Saved, here or elsewhere: show it, unless it's being typed in.
            .onChange(of: value) { if !isEditing { text = displayedValue(value) } }
            .onChange(of: isFocused) { _, isFocused in
                if isFocused {
                    isEditing = true
                    text = value
                } else {
                    commitIfChanged()
                    isEditing = false
                    text = displayedValue(value)
                }
            }
            .onSubmit(commitIfChanged)
            .onExitCommand {
                text = value
                focus.wrappedValue = nil
            }
            // Selecting another bookmark removes the field without it losing focus first.
            .onDisappear(perform: commitIfChanged)
    }

    /// Only while editing: otherwise `text` may be the displayed form, which isn't an edit.
    private func commitIfChanged() {
        if isEditing, text != value { commit(text) }
    }
}

extension CommitTextField where Label == EmptyView {
    /// A field with only a prompt, for a form row of its own.
    init(
        value: String, prompt: String, axis: Axis = .horizontal,
        field: Field, focus: FocusState<Field?>.Binding,
        displayedValue: @escaping (String) -> String = { $0 },
        commit: @escaping (String) -> Void
    ) {
        self.init(
            value: value, prompt: prompt, axis: axis, field: field, focus: focus,
            displayedValue: displayedValue, commit: commit
        ) {
            EmptyView()
        }
    }
}
