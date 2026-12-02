import SwiftUI

/// A short label in a capsule: a tag, a collection.
///
/// The pill owns its shape, padding and font; the screen picks the rest through the environment,
/// so one call site fits a card, a row or the inspector:
/// - **Size** follows `controlSize`: `.small` is a card's caption, `.regular` a form's callout,
///   `.large` a floating control over a cover.
/// - **Background** follows `pillStyle(_:)`: a quiet fill (the default), Liquid Glass, or
///   `.plain` for none, so your own `.background(_:in: .capsule)` or `.glassEffect()` goes
///   on the outside and fits, the capsule being both views' default shape.
/// - **Color** follows `pillTint(_:)`, which tints the fill or the glass. Foreground styles pass
///   through, except on tinted glass, where text turns white to stay readable.
///
/// Variants: `Pill("swift")`, `Pill("Reading", systemImage: "folder")`, `Pill { any label }`,
/// `Pill("swift", onRemove: …)` with an × button, and `PillMenu` for a pill that opens a menu.
struct Pill<Content: View, Trailing: View>: View {
    @Environment(\.pillStyle) private var style
    @Environment(\.pillTint) private var tint
    @Environment(\.pillIsInteractive) private var isInteractive
    @Environment(\.controlSize) private var controlSize

    private let content: Content
    private let trailing: Trailing

    /// A pill with any label, and an accessory at the end such as a button or a chevron.
    init(@ViewBuilder content: () -> Content, @ViewBuilder trailing: () -> Trailing) {
        self.content = content()
        self.trailing = trailing()
    }

    var body: some View {
        let metrics = Metrics(controlSize)
        let hasTrailing = Trailing.self != EmptyView.self

        HStack(spacing: metrics.spacing) {
            content
                .lineLimit(1)
                .truncationMode(.tail)
                .labelIconToTitleSpacing(metrics.spacing)
            trailing
        }
        .font(metrics.font)
        .padding(.leading, metrics.horizontal)
        // An accessory has its own whitespace, so less padding after it looks even.
        .padding(.trailing, hasTrailing ? metrics.horizontal - 2 : metrics.horizontal)
        .padding(.vertical, metrics.vertical)
        .modifier(PillBackground(style: style, tint: tint, isInteractive: isInteractive))
        .contentShape(.capsule)
    }

    /// Font and spacing for each control size, so a pill sits right beside text of that size.
    private struct Metrics {
        var font: Font
        var horizontal: CGFloat
        var vertical: CGFloat
        var spacing: CGFloat

        init(_ size: ControlSize) {
            switch size {
            case .mini, .small: (font, horizontal, vertical, spacing) = (.caption, 6, 2, 3)
            case .large, .extraLarge: (font, horizontal, vertical, spacing) = (.body, 12, 4, 6)
            default: (font, horizontal, vertical, spacing) = (.callout, 8, 3, 4)
            }
        }
    }
}

extension Pill where Trailing == EmptyView {
    /// A pill with any label: a `Label`, a `SiteLabel`, a `Text` with formatting.
    init(@ViewBuilder content: () -> Content) {
        self.init(content: content) { EmptyView() }
    }
}

extension Pill where Content == Text, Trailing == EmptyView {
    /// A pill with a line of text, such as a tag.
    init(_ title: some StringProtocol) {
        self.init { Text(title) }
    }
}

extension Pill where Content == Label<Text, Image>, Trailing == EmptyView {
    /// A pill with an icon and a title, such as a collection.
    init(_ title: some StringProtocol, systemImage: String) {
        self.init { Label(title, systemImage: systemImage) }
    }
}

extension Pill where Content == Text, Trailing == PillRemoveButton {
    /// A pill with text and an × button at the end that calls `onRemove`, such as an editable tag.
    init(_ title: String, onRemove: @escaping () -> Void) {
        self.init {
            Text(title)
        } trailing: {
            PillRemoveButton(help: "Remove \(title)", action: onRemove)
        }
    }
}

/// The × at the end of a removable pill.
struct PillRemoveButton: View {
    var help: String
    var action: () -> Void

    var body: some View {
        Button("Remove", systemImage: "xmark", action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .imageScale(.small)
            .foregroundStyle(.secondary)
            .help(help)
    }
}

/// A pill that opens a menu, with a chevron at the end, such as the collection a bookmark is in
/// with the collections to move it to.
///
/// Its glass, when `pillStyle` is glass, responds to the pointer like a glass button's.
struct PillMenu<Content: View, MenuItems: View>: View {
    private let content: Content
    private let items: MenuItems

    init(@ViewBuilder content: () -> Content, @ViewBuilder items: () -> MenuItems) {
        self.content = content()
        self.items = items()
    }

    var body: some View {
        Menu {
            items
        } label: {
            Pill {
                content
            } trailing: {
                // The plain button style hides the menu's own indicator.
                Image(systemName: "chevron.down")
                    .imageScale(.small)
                    .fontWeight(.bold)
                    .foregroundStyle(.secondary)
            }
        }
        // A menu ignores the bordered and glass button styles and draws nearly clear, so the
        // pill draws its own background inside a plain one.
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .environment(\.pillIsInteractive, true)
    }
}

extension PillMenu where Content == Label<Text, Image> {
    init(_ title: some StringProtocol, systemImage: String, @ViewBuilder items: () -> MenuItems) {
        self.init(content: { Label(title, systemImage: systemImage) }, items: items)
    }
}

// MARK: - Style

/// What's drawn behind a pill. Set it with `pillStyle(_:)` on a pill or anything containing one.
struct PillStyle: Sendable {
    fileprivate enum Kind: Sendable {
        case plain
        case fill
        case frosted
        case glass(Glass)
    }

    fileprivate var kind: Kind

    /// Nothing behind the text, for a background of your own on the outside.
    static let plain = PillStyle(kind: .plain)
    /// The system's neutral fill, or a light wash of the pill's tint. Right for content such as
    /// cards and rows, where there's nothing behind the pill for glass to show.
    static let fill = PillStyle(kind: .fill)
    /// Lightweight translucent white fill with a hairline border — the look of unfocused glass
    /// without any blur cost. Adapts to `colorScheme` so pills stay legible on colored surfaces.
    static let frosted = PillStyle(kind: .frosted)
    /// Regular Liquid Glass, tinted with the pill's tint. Right over covers and in the inspector.
    static let glass = PillStyle(kind: .glass(.regular))
    /// A particular glass, such as `.clear`. The pill's tint, if any, is added to it.
    static func glass(_ glass: Glass) -> PillStyle { PillStyle(kind: .glass(glass)) }
}

extension EnvironmentValues {
    @Entry var pillStyle = PillStyle.fill
    @Entry var pillTint: Color? = nil
    /// Set by `PillMenu`, so its glass reacts to the pointer.
    @Entry var pillIsInteractive = false
}

extension View {
    /// What pills in this view draw behind their text.
    func pillStyle(_ style: PillStyle) -> some View {
        environment(\.pillStyle, style)
    }

    /// The color of pills in this view's fill or glass. Nil for the neutral look.
    func pillTint(_ tint: Color?) -> some View {
        environment(\.pillTint, tint)
    }
}

private struct PillBackground: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    let style: PillStyle
    let tint: Color?
    let isInteractive: Bool

    func body(content: Content) -> some View {
        switch style.kind {
        case .plain:
            content
        case .fill:
            if let tint {
                content.background(tint.opacity(0.15), in: .capsule)
            } else {
                content.background(.fill.tertiary, in: .capsule)
            }
        case .frosted:
            let fillOpacity = colorScheme == .light ? 0.28 : 0.09
            let borderOpacity = colorScheme == .light ? 0.09 : 0.15
            content
                .background(.white.opacity(fillOpacity), in: .capsule)
                .overlay {
                    Capsule()
                        .strokeBorder(.black.opacity(borderOpacity), lineWidth: 0.5)
                }
        case .glass(let glass):
            if let tint {
                content
                    .foregroundStyle(.white)
                    .glassEffect(glass.tint(tint).interactive(isInteractive), in: .capsule)
            } else {
                content.glassEffect(glass.interactive(isInteractive), in: .capsule)
            }
        }
    }
}

// MARK: - Previews

#Preview("Styles and Sizes") {
    @Previewable @State var tags = ["design", "swiftui", "to-read"]
    let styles: [(String, PillStyle)] = [("Fill", .fill), ("Frosted", .frosted), ("Glass", .glass)]

    VStack(alignment: .leading, spacing: 16) {
        ForEach(styles, id: \.0) { name, style in
            Text(name).font(.headline)
            ForEach([ControlSize.small, .regular, .large], id: \.self) { size in
                HStack(spacing: 4) {
                    Pill("Reading", systemImage: "folder")
                    ForEach(tags, id: \.self) { tag in
                        Pill(tag, onRemove: { tags.removeAll { $0 == tag } })
                            .pillTint(.accentColor)
                    }
                    PillMenu("Move", systemImage: "tray") {
                        Button("Unsorted") {}
                    }
                }
                .controlSize(size)
            }
            .pillStyle(style)
        }

        Text("Plain, with a background of your own").font(.headline)
        Pill("custom")
            .pillStyle(.plain)
            .foregroundStyle(.orange)
            .background(.orange.opacity(0.15), in: .capsule)
            .overlay(Capsule().strokeBorder(.orange.opacity(0.5)))
    }
    .padding()
    .background {
        LinearGradient(colors: [.purple.opacity(0.4), .orange.opacity(0.3)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}
