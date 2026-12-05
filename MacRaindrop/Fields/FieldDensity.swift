import SwiftUI

/// How much room the shared raindrop fields take: regular in the inspector and sheets, compact
/// in Quick Search's detail. Set once on a screen with `fieldDensity(_:)`; each field picks its
/// sizes, fonts and line limits from it.
enum FieldDensity: Sendable {
    case regular, compact
}

extension EnvironmentValues {
    @Entry var fieldDensity: FieldDensity = .regular
}

extension View {
    func fieldDensity(_ density: FieldDensity) -> some View {
        environment(\.fieldDensity, density)
    }
}
