import SwiftUI

extension View {
    /// Lays a label-less field out like Reminders' title and notes: the full row, text leading.
    /// A grouped form otherwise treats it as a row's value and right-aligns it.
    func fullWidthField() -> some View {
        labelsHidden()
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A form row's icon: gray, in a fixed-width column so the icons of every row line up,
/// whatever each symbol's width.
struct RowIcon: View {
    let systemImage: String

    var body: some View {
        Image(systemName: systemImage)
            .foregroundStyle(.secondary)
            .frame(width: 20)
            .accessibilityHidden(true)
    }
}

/// A form row's label as Reminders draws them: a gray icon in a fixed-width column, so the icons
/// of every row line up, then the title.
struct RowLabel: View {
    let title: String
    let systemImage: String

    var body: some View {
        Label {
            // Primary even when the row's value is styled otherwise, like the URL's gray.
            Text(title).foregroundStyle(Color.fieldPrimary)
        } icon: {
            RowIcon(systemImage: systemImage)
        }
    }
}

extension Color {
    // Concrete NSColor-backed colors for editable fields: AppKit's field editor ignores
    // hierarchical SwiftUI styles like `.secondary`, turning text primary while and after editing.
    static let fieldPrimary = Color(nsColor: .labelColor)
    static let fieldSecondary = Color(nsColor: .secondaryLabelColor)
    static let fieldTertiary = Color(nsColor: .tertiaryLabelColor)
}
