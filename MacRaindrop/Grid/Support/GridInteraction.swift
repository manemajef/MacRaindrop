import AppKit
import Observation
import SwiftUI

/// Selection, keyboard focus, scroll reflow, Quick Look, drag, and context-menu mechanics for
/// `GridView`, kept out of the grid's layout file.
///
/// What SwiftUI doesn't provide for a grid, and this handles itself: click, ⌘-click and ⇧-click
/// selection, arrow keys, Return, Space (Quick Look), Escape, Delete, Copy, and Select All.
@Observable
final class GridController {
    /// The selected collection. Collection selection is singular and never mixed with bookmarks.
    var selectedCollection: RaindropCollection.ID?

    /// Where ⇧-click and ⇧-arrow extend the selection from.
    @ObservationIgnored var anchor: Raindrop.ID?
    /// The card the arrow keys move from.
    @ObservationIgnored var cursor: Raindrop.ID?
    /// The cards on screen, kept outside SwiftUI's observation so scrolling doesn't redraw the grid.
    @ObservationIgnored var visibleIDs: [Raindrop.ID] = []
    /// The AppKit view that takes keyboard focus for the grid.
    @ObservationIgnored let keys = GridKeys()

    func click(
        _ id: Raindrop.ID,
        raindrops: [Raindrop],
        selection: inout Set<Raindrop.ID>,
        open: (Raindrop.ID) -> Void
    ) {
        keys.focus()
        let event = NSApp.currentEvent
        let flags = event?.modifierFlags ?? []
        if event?.clickCount == 2 {
            open(id)
        } else if flags.contains(.command) {
            selectedCollection = nil
            selection.formSymmetricDifference([id])
            anchor = id
            cursor = id
        } else if flags.contains(.shift) {
            extend(to: id, in: raindrops, selection: &selection)
        } else {
            select(id, selection: &selection)
        }
    }

    func select(_ id: Raindrop.ID, selection: inout Set<Raindrop.ID>) {
        selectedCollection = nil
        selection = [id]
        anchor = id
        cursor = id
    }

    /// Selects from the anchor to `id`, replacing the selection, as Finder does.
    func extend(to id: Raindrop.ID, in raindrops: [Raindrop], selection: inout Set<Raindrop.ID>) {
        guard let anchor,
              let from = raindrops.firstIndex(where: { $0.id == anchor }),
              let to = raindrops.firstIndex(where: { $0.id == id })
        else { return select(id, selection: &selection) }
        selectedCollection = nil
        selection = Set(raindrops[min(from, to)...max(from, to)].map(\.id))
        cursor = id
    }

    func clearSelection(_ selection: inout Set<Raindrop.ID>) {
        selection = []
        selectedCollection = nil
    }

    /// Moves selection with the arrow keys and returns the card + anchor to scroll to if off-screen.
    func move(
        _ direction: MoveCommandDirection,
        extending: Bool,
        columns: Int,
        raindrops: [Raindrop],
        selection: inout Set<Raindrop.ID>
    ) -> (id: Raindrop.ID, anchor: UnitPoint)? {
        guard !raindrops.isEmpty else { return nil }
        let current = cursor.flatMap { id in raindrops.firstIndex { $0.id == id } }
        let next: Int
        if let current {
            switch direction {
            case .left: next = current - 1
            case .right: next = current + 1
            case .up: next = current - columns
            case .down: next = current + columns
            @unknown default: return nil
            }
        } else {
            next = 0
        }
        let id = raindrops[min(max(next, 0), raindrops.count - 1)].id
        if extending {
            extend(to: id, in: raindrops, selection: &selection)
        } else {
            select(id, selection: &selection)
        }
        // Only scroll as far as it takes to show the card, like a list.
        guard !visibleIDs.contains(id) else { return nil }
        let below = current.map { next > $0 } ?? true
        return (id, below ? .bottom : .top)
    }

    /// What Quick Look shows: the selected pages in grid order, starting at the arrow-key cursor.
    func quickLookItems(for selected: [Raindrop]) -> QuickLookItems {
        let shown = selected.filter { $0.url != nil }
        let current = shown.firstIndex { $0.id == cursor } ?? 0
        return QuickLookItems(urls: shown.compactMap(\.url), current: current)
    }

    /// Picks up a selection made elsewhere (the list, before switching to cards): the arrow keys
    /// move from it rather than from the first card. Returns the card to scroll to.
    func adopt(_ selection: Set<Raindrop.ID>, in raindrops: [Raindrop]) -> Raindrop.ID? {
        guard cursor == nil, let first = raindrops.first(where: { selection.contains($0.id) }) else { return nil }
        anchor = first.id
        cursor = first.id
        return first.id
    }

    /// A selected card currently on screen to keep anchored during a width reflow.
    func reflowAnchor(for selection: Set<Raindrop.ID>) -> Raindrop.ID? {
        let shown = visibleIDs.filter(selection.contains)
        return shown.first(where: { $0 == cursor }) ?? shown.first
    }
}

// MARK: - View Modifiers

extension View {
    /// Attaches keyboard navigation, Quick Look, scroll-reflow tracking, and drag container
    /// support to the grid's `ScrollView`.
    func gridBehavior(
        _ controller: GridController,
        raindrops: [Raindrop],
        selection: Binding<Set<Raindrop.ID>>,
        openCollection: @escaping (RaindropCollection.ID) -> Void
    ) -> some View {
        modifier(GridBehaviorModifier(
            controller: controller,
            raindrops: raindrops,
            selection: selection,
            openCollection: openCollection
        ))
    }

    /// Clicking empty space between cards clears selection and focuses the grid, as in Finder.
    func gridDeselectBackground(
        _ controller: GridController,
        selection: Binding<Set<Raindrop.ID>>
    ) -> some View {
        background {
            Color.clear.contentShape(.rect).onTapGesture {
                controller.clearSelection(&selection.wrappedValue)
                controller.keys.focus()
            }
        }
    }

    /// Attaches click/modifier selection, drag, context menu, and accessibility actions to a card.
    func gridCardBehavior(
        _ raindrop: Raindrop,
        controller: GridController,
        raindrops: [Raindrop],
        selection: Binding<Set<Raindrop.ID>>
    ) -> some View {
        modifier(GridCardBehaviorModifier(
            raindrop: raindrop,
            controller: controller,
            raindrops: raindrops,
            selection: selection
        ))
    }
}

private struct GridBehaviorModifier: ViewModifier {
    @Environment(LibraryStore.self) private var store
    @Environment(ActionPrompts.self) private var prompts
    @Environment(\.openURL) private var openURL

    let controller: GridController
    let raindrops: [Raindrop]
    @Binding var selection: Set<Raindrop.ID>
    let openCollection: (RaindropCollection.ID) -> Void

    @State private var position = ScrollPosition(idType: Raindrop.ID.self)
    @State private var width: CGFloat = 0

    private var columns: Int {
        let available = max(1, width - 2 * GridView.Style.inset)
        return max(1, Int((available + GridView.Style.columnSpacing) / (GridView.Style.minCardWidth + GridView.Style.columnSpacing)))
    }

    private var selected: [Raindrop] {
        raindrops.filter { selection.contains($0.id) }
    }

    func body(content: Content) -> some View {
        content
            // Keeps the top card in place while the grid reflows for a new width.
            .scrollPosition($position, anchor: .top)
            .onScrollTargetVisibilityChange(idType: Raindrop.ID.self, threshold: 0.95) {
                controller.visibleIDs = $0
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { newWidth in
                width = newWidth
                if let id = controller.reflowAnchor(for: selection) {
                    position.scrollTo(id: id)
                }
            }
            .background {
                GridKeyResponder(keys: controller.keys, actions: GridKeyActions(
                    move: { direction, extending in
                        if let scroll = controller.move(
                            direction,
                            extending: extending,
                            columns: columns,
                            raindrops: raindrops,
                            selection: &selection
                        ) {
                            withAnimation { position.scrollTo(id: scroll.id, anchor: scroll.anchor) }
                        }
                    },
                    open: openSelection,
                    preview: { controller.quickLookItems(for: selected) },
                    delete: { prompts.delete(selected, in: store) },
                    clear: { controller.clearSelection(&selection) },
                    selectAll: {
                        controller.selectedCollection = nil
                        selection = Set(raindrops.map(\.id))
                    },
                    copy: { selected.compactMap(\.url) }
                ))
            }
            .raindropDragContainer(selection: selection)
            // An open Quick Look panel follows the selection, as in Finder.
            .onChange(of: selection) { controller.keys.view?.reloadPreview() }
            .onChange(of: raindrops) { controller.keys.view?.reloadPreview() }
            .onDisappear { controller.keys.view?.closePreview() }
            .onAppear {
                if let id = controller.adopt(selection, in: raindrops) {
                    position.scrollTo(id: id, anchor: .center)
                }
            }
    }

    private func openSelection() {
        if let selectedCollection = controller.selectedCollection {
            return openCollection(selectedCollection)
        }
        for raindrop in selected {
            if let url = raindrop.url { openURL(url) }
        }
    }
}

private struct GridCardBehaviorModifier: ViewModifier {
    @Environment(LibraryStore.self) private var store
    @Environment(\.openURL) private var openURL

    let raindrop: Raindrop
    let controller: GridController
    let raindrops: [Raindrop]
    @Binding var selection: Set<Raindrop.ID>

    func body(content: Content) -> some View {
        content
            .onTapGesture {
                controller.click(raindrop.id, raindrops: raindrops, selection: &selection) { id in
                    if let url = store.raindrop(id: id)?.url { openURL(url) }
                }
            }
            .draggable(containerItemID: raindrop.id)
            .contextMenu {
                let ids = selection.contains(raindrop.id) ? selection : [raindrop.id]
                RaindropActions(raindrops: ids.compactMap(store.raindrop(id:)))
            }
            .accessibilityAction {
                controller.keys.focus()
                controller.select(raindrop.id, selection: &selection)
            }
            .accessibilityAction(named: "Open") {
                if let url = store.raindrop(id: raindrop.id)?.url { openURL(url) }
            }
    }
}
