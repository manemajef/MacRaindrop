import SwiftUI

/// Picks creation month, built-in filters, and tags to narrow the current collection or sidebar
/// item, mirroring Raindrop's web and iOS filter sheet.
///
/// Changes apply live as options are toggled; Reset clears everything, and Done closes the sheet.
struct FilterEditorSheet: View {
    private enum Style {
        static let width: CGFloat = 360
        static let height: CGFloat = 500
        static let emptyHeight: CGFloat = 260
        static let iconWidth: CGFloat = 20
    }

    @Environment(\.dismiss) private var dismiss
    let options: FilterOptions
    @Binding var filter: RaindropFilter

    /// Available months plus the currently selected one, so a selected month never disappears.
    private var visibleMonths: [FilterOptions.MonthCount] {
        guard let selected = filter.createdMonth,
              !options.months.contains(where: { $0.month == selected })
        else { return options.months }
        return ([FilterOptions.MonthCount(month: selected, count: 0)] + options.months)
            .sorted { $0.month > $1.month }
    }

    /// Available main filters plus any currently selected one, in Raindrop's order.
    private var visibleAttributes: [FilterOptions.AttributeCount] {
        let counts = Dictionary(uniqueKeysWithValues: options.attributes.map { ($0.attribute, $0.count) })
        return RaindropFilter.Attribute.mainFilters.compactMap { attribute in
            if let count = counts[attribute] {
                return FilterOptions.AttributeCount(attribute: attribute, count: count)
            }
            if filter.attributes.contains(attribute) {
                return FilterOptions.AttributeCount(attribute: attribute, count: 0)
            }
            return nil
        }
    }

    /// Available tags plus any currently selected one, most used first.
    private var visibleTags: [FilterOptions.TagCount] {
        let missing = filter.tags
            .filter { tag in !options.tags.contains(where: { $0.name == tag }) }
            .sorted()
            .map { FilterOptions.TagCount(name: $0, count: 0) }
        return options.tags + missing
    }

    /// Shown when a location has both tagged and untagged bookmarks, or while active.
    private var showsUntagged: Bool {
        filter.attributes.contains(.untagged) || (options.untaggedCount > 0 && !options.tags.isEmpty)
    }

    private var hasAnyOptions: Bool {
        !visibleMonths.isEmpty || !visibleAttributes.isEmpty || !visibleTags.isEmpty || showsUntagged
    }

    var body: some View {
        Group {
            if hasAnyOptions {
                form
            } else {
                ContentUnavailableView(
                    "No Filters",
                    systemImage: "line.horizontal.3.decrease.circle",
                    description: Text("Nothing to filter here yet.")
                )
            }
        }
        .safeAreaBar(edge: .top) { header }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .frame(width: Style.width, height: hasAnyOptions ? Style.height : Style.emptyHeight)
        .onExitCommand { dismiss() }
    }

    private var header: some View {
        ZStack {
            Text("Filter")
                .font(.headline)

            HStack {
                if !filter.isEmpty {
                    Button("Reset") {
                        withAnimation(.snappy(duration: 0.2)) {
                            filter.reset()
                        }
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.capsule)
                } else {
                    Button("Dismiss", systemImage: "xmark") {
                        dismiss()
                           
                    }
                    .controlSize(.extraLarge)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    
                    
                }

                Spacer()

                Button("Done", systemImage: "checkmark") { dismiss() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(.circle)
                    .controlSize(.extraLarge)
                    .keyboardShortcut(.defaultAction)
                    .help("Done")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .animation(.snappy(duration: 0.2), value: filter.isEmpty)
    }

    private var form: some View {
        Form {
            if !visibleMonths.isEmpty || filter.activeCount > 1 {
                Section {
                    if !visibleMonths.isEmpty {
                        Picker(selection: $filter.createdMonth) {
                            Text("Any time").tag(CreatedMonth?.none)
                            Divider()
                            ForEach(visibleMonths, id: \.month) { entry in
                                Text(entry.month.title).tag(Optional(entry.month))
                            }
                        } label: {
                            Label {
                                Text("Created")
                            } icon: {
                                FilterIcon(systemImage: "calendar", tint: .blue)
                                    .frame(width: Style.iconWidth)
                            }
                        }
                    }

                    // Appears once two or more criteria are active, matching Raindrop's `match:OR`.
                    if filter.activeCount > 1 {
                        Picker(selection: $filter.matchMode) {
                            Text("All filters").tag(RaindropFilter.MatchMode.all)
                            Text("Any filter").tag(RaindropFilter.MatchMode.any)
                        } label: {
                            Label {
                                Text("Match")
                            } icon: {
                                Image(systemName: "line.3.horizontal.decrease")
                                    .foregroundStyle(.secondary)
                                    .frame(width: Style.iconWidth)
                            }
                        }
                    }
                }
            }

            if !visibleAttributes.isEmpty {
                Section {
                    ForEach(visibleAttributes, id: \.attribute) { item in
                        FilterOptionRow(
                            title: item.attribute.title,
                            systemImage: item.attribute.systemImage,
                            tint: item.attribute.tint,
                            count: item.count,
                            isSelected: filter.attributes.contains(item.attribute),
                            iconWidth: Style.iconWidth
                        ) {
                            filter.toggle(item.attribute)
                        }
                    }
                }
            }

            if !visibleTags.isEmpty || showsUntagged {
                Section("Tags") {
                    ForEach(visibleTags, id: \.name) { tag in
                        FilterOptionRow(
                            title: tag.name,
                            systemImage: "number",
                            tint: .blue,
                            count: tag.count,
                            isSelected: filter.tags.contains(tag.name),
                            iconWidth: Style.iconWidth
                        ) {
                            filter.toggle(tag: tag.name)
                        }
                    }

                    if showsUntagged {
                        FilterOptionRow(
                            title: RaindropFilter.Attribute.untagged.title,
                            systemImage: RaindropFilter.Attribute.untagged.systemImage,
                            tint: RaindropFilter.Attribute.untagged.tint,
                            count: options.untaggedCount,
                            isSelected: filter.attributes.contains(.untagged),
                            iconWidth: Style.iconWidth
                        ) {
                            filter.toggle(.untagged)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .animation(.snappy(duration: 0.2), value: filter.activeCount > 1)

    
    }
}

/// One selectable row in `FilterEditorSheet`: colored icon, label, bookmark count, and checkmark.
private struct FilterOptionRow: View {
    let title: String
    let systemImage: String
    let tint: Color
    let count: Int
    let isSelected: Bool
    let iconWidth: CGFloat
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Label {
                    Text(title)
                        .lineLimit(1)
                        .foregroundStyle(.primary)
                } icon: {
                    FilterIcon(systemImage: systemImage, tint: tint)
                        .frame(width: iconWidth)
                }

                Spacer(minLength: 8)

                Text(count, format: .number)
                    .foregroundStyle(isSelected || isHovered ? .primary : .secondary)
                    .monospacedDigit()

                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.tint)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(isHovered ? Color.primary.opacity(0.05) : .clear, in: .rect(cornerRadius: 6))
            .padding(.horizontal, -6)
            .padding(.vertical, -3)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.snappy(duration: 0.15), value: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Previews

private extension FilterOptions {
    /// Rich sample options modeled on Raindrop's iOS filter sheet.
    static let preview = FilterOptions(
        months: [
            MonthCount(month: CreatedMonth(year: 2026, month: 12), count: 14),
            MonthCount(month: CreatedMonth(year: 2026, month: 11), count: 42),
            MonthCount(month: CreatedMonth(year: 2026, month: 10), count: 68),
            MonthCount(month: CreatedMonth(year: 2026, month: 9), count: 31),
        ],
        attributes: [
            AttributeCount(attribute: .favorites, count: 26),
            AttributeCount(attribute: .highlights, count: 6),
            AttributeCount(attribute: .articles, count: 168),
            AttributeCount(attribute: .videos, count: 25),
            AttributeCount(attribute: .documents, count: 7),
            AttributeCount(attribute: .images, count: 7),
            AttributeCount(attribute: .files, count: 3),
            AttributeCount(attribute: .broken, count: 1),
            AttributeCount(attribute: .duplicates, count: 6),
        ],
        tags: [
            TagCount(name: "swift", count: 22),
            TagCount(name: "mac", count: 21),
            TagCount(name: "tutorial", count: 18),
            TagCount(name: "typst", count: 18),
            TagCount(name: "latex", count: 16),
            TagCount(name: "tool", count: 14),
            TagCount(name: "swiftUI", count: 13),
        ],
        untaggedCount: 44
    )
}

#Preview("Filter") {
    @Previewable @State var filter = RaindropFilter()
    FilterEditorSheet(options: .preview, filter: $filter)
}

#Preview("Filter — Active") {
    @Previewable @State var filter = RaindropFilter(
        createdMonth: CreatedMonth(year: 2026, month: 12),
        attributes: [.favorites],
        tags: ["swift"]
    )
    FilterEditorSheet(options: .preview, filter: $filter)
}

#Preview("Filter — Sample Library") {
    @Previewable @State var filter = RaindropFilter()
    let store = LibraryStore.preview
    FilterEditorSheet(options: store.filterOptions(for: .all), filter: $filter)
}

#Preview("Filter — Empty") {
    @Previewable @State var filter = RaindropFilter()
    FilterEditorSheet(options: FilterOptions(), filter: $filter)
}
