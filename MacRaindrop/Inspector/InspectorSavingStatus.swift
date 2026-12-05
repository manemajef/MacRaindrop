import SwiftUI

/// Subtle bottom status bar shown while edits are syncing to the server.
struct InspectorSavingStatus: View {
    private enum Style {
        static let spacing: CGFloat = 6
        static let font: Font = .callout
        static let verticalPadding: CGFloat = 6
    }

    var body: some View {
        HStack(spacing: Style.spacing) {
            ProgressView().controlSize(.small)
            Text("Saving…")
        }
        .font(Style.font)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity)
        .padding(.vertical, Style.verticalPadding)
        .background(.bar)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

#Preview("Saving Status") {
    Color.clear
        .safeAreaInset(edge: .bottom) { InspectorSavingStatus() }
        .frame(width: 325, height: 120)
}
