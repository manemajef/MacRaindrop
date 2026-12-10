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
    struct ScrollRequest: Equatable {
        let token = UUID()
        let id: Raindrop.ID
        let anchor: UnitPoint?
        let animated: Bool
    }

    /// The selected collections. Never mixed with bookmarks, since the two have different actions.
    var selectedCollections: Set<RaindropCollection.ID> = []
    /// Observed only by `GridScrollAnchorModifier` so scrolling never invalidates the rest of the grid.
    var scrollRequest: ScrollRequest?
    /// Width at which `GridView`'s inner layout renders. Held steady while the viewport width is
    /// actively animating (e.g. sidebar/inspector collapse) so SwiftUI does not re-measure cards
    /// above the viewport on every slide frame, then snapped once when the slide settles.
    var settledWidth: CGFloat = 0
    /// Active column count rendered by `GridView`, updated atomically alongside `settledWidth`.
    var displayColumns = 0

    /// Where ⇧-click and ⇧-arrow extend the selection from.
    @ObservationIgnored var anchor: Raindrop.ID?
    /// Where ⇧-click extends the collection selection from.
    @ObservationIgnored var collectionAnchor: RaindropCollection.ID?
    /// The card the arrow keys move from.
    @ObservationIgnored var cursor: Raindrop.ID?
    /// The cards on screen, kept outside SwiftUI's observation so scrolling doesn't redraw the grid.
    @ObservationIgnored var visibleIDs: [Raindrop.ID] = []
    /// Current grid viewport width, used to compute column counts for keyboard navigation and prefetching.
    @ObservationIgnored var viewportWidth: CGFloat = 0
    /// Minimum card width of the active grid arrangement, kept in sync for column calculations.
    @ObservationIgnored var minCardWidth: CGFloat = GridView.Style.minCardWidth
    /// Cover URLs currently scheduled for background prefetching.
    @ObservationIgnored private var prefetchedURLs: Set<URL> = []
    /// Debounced column-count commit while the viewport is actively resizing/animating.
    @ObservationIgnored private var reflowTask: Task<Void, Never>?
    /// The AppKit view that takes keyboard focus for the grid.
    @ObservationIgnored let keys = GridKeys()

    var columns: Int {
        displayColumns > 0 ? displayColumns : GridView.Style.columnCount(for: viewportWidth, minCardWidth: minCardWidth)
    }

    /// Tracks viewport width without invalidating SwiftUI on every animation frame, committing
    /// width and column-count changes once the resize/collapse settles so sidebar and inspector
    /// animations stay smooth even when hundreds of cards are scrolled above the viewport.
    func updateViewportWidth(
        _ newWidth: CGFloat,
        minCardWidth: CGFloat,
        selection: Set<Raindrop.ID>
    ) {
        guard newWidth > 0 else { return }
        viewportWidth = newWidth
        self.minCardWidth = minCardWidth

        // First layout pass: adopt immediately with no delay.
        if settledWidth == 0 {
            reflowTask?.cancel()
            reflowTask = nil
            settledWidth = newWidth
            displayColumns = GridView.Style.columnCount(for: newWidth, minCardWidth: minCardWidth)
            return
        }

        if abs(newWidth - settledWidth) < 0.5 {
            reflowTask?.cancel()
            reflowTask = nil
            return
        }

        reflowTask?.cancel()
        reflowTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(70))
            guard !Task.isCancelled, let self else { return }
            self.commitWidth(newWidth, selection: selection)
        }
    }

    /// Immediately recalculates columns when switching between grid layouts (e.g. cards ↔ masonry).
    func updateMinCardWidth(_ newMinCardWidth: CGFloat) {
        minCardWidth = newMinCardWidth
        reflowTask?.cancel()
        reflowTask = nil
        let width = settledWidth > 0 ? settledWidth : viewportWidth
        guard width > 0 else { return }
        let desired = GridView.Style.columnCount(for: width, minCardWidth: newMinCardWidth)
        if displayColumns != desired {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                displayColumns = desired
            }
        }
    }

    func cancelPendingReflow() {
        reflowTask?.cancel()
        reflowTask = nil
    }

    private func commitWidth(_ newWidth: CGFloat, selection: Set<Raindrop.ID>) {
        reflowTask = nil
        let desiredColumns = GridView.Style.columnCount(for: newWidth, minCardWidth: minCardWidth)
        let columnsChanged = displayColumns != desiredColumns
        let anchor = columnsChanged ? reflowAnchor(for: selection) : nil

        withAnimation(.smooth(duration: 0.18)) {
            settledWidth = newWidth
            displayColumns = desiredColumns
        }

        if let anchor {
            scrollTo(anchor, animated: true)
        }
    }

    func scrollTo(_ id: Raindrop.ID, anchor: UnitPoint? = nil, animated: Bool = false) {
        scrollRequest = ScrollRequest(id: id, anchor: anchor, animated: animated)
    }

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
            selectedCollections = []
            selection.formSymmetricDifference([id])
            anchor = id
            cursor = id
        } else if flags.contains(.shift) {
            extend(to: id, in: raindrops, selection: &selection)
        } else {
            select(id, selection: &selection)
        }
    }

    /// Click, ⌘-click and ⇧-click on a collection chip, as on a card. Selecting a collection clears
    /// the bookmark selection, and a double click opens the collection.
    func clickCollection(
        _ id: RaindropCollection.ID,
        in collections: [RaindropCollection],
        selection: inout Set<Raindrop.ID>,
        open: (RaindropCollection.ID) -> Void
    ) {
        keys.focus()
        let event = NSApp.currentEvent
        let flags = event?.modifierFlags ?? []
        if event?.clickCount == 2 { return open(id) }
        selection = []
        if flags.contains(.command) {
            selectedCollections.formSymmetricDifference([id])
            collectionAnchor = id
        } else if flags.contains(.shift),
                  let anchor = collectionAnchor,
                  let from = collections.firstIndex(where: { $0.id == anchor }),
                  let to = collections.firstIndex(where: { $0.id == id }) {
            selectedCollections = Set(collections[min(from, to)...max(from, to)].map(\.id))
        } else {
            selectedCollections = [id]
            collectionAnchor = id
        }
    }

    func select(_ id: Raindrop.ID, selection: inout Set<Raindrop.ID>) {
        selectedCollections = []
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
        selectedCollections = []
        selection = Set(raindrops[min(from, to)...max(from, to)].map(\.id))
        cursor = id
    }

    func clearSelection(_ selection: inout Set<Raindrop.ID>) {
        selection = []
        selectedCollections = []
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

    /// Updates visible card IDs and prefetches covers a few rows ahead and behind so cards
    /// entering the viewport hit the memory cache on their first frame.
    func updateVisible(_ ids: [Raindrop.ID], in raindrops: [Raindrop]) {
        visibleIDs = ids
        guard !ids.isEmpty, !raindrops.isEmpty else { return }

        let visible = Set(ids)
        var first = raindrops.count
        var last = -1
        for index in raindrops.indices where visible.contains(raindrops[index].id) {
            if index < first { first = index }
            if index > last { last = index }
        }
        guard first <= last else { return }

        let row = max(columns, 1)
        let start = max(0, first - row * 2)
        let end = min(raindrops.count - 1, last + row * 4)

        var window = Set<URL>()
        var offscreen = Set<URL>()
        for index in start...end {
            guard let url = raindrops[index].coverURL else { continue }
            window.insert(url)
            if !visible.contains(raindrops[index].id) {
                offscreen.insert(url)
            }
        }

        // Only cancel prefetches that have left the window — not ones that just scrolled into view.
        let stale = prefetchedURLs.subtracting(window)
        if !stale.isEmpty { ImagePipeline.shared.cancelPrefetch(Array(stale)) }
        let fresh = offscreen.subtracting(prefetchedURLs)
        if !fresh.isEmpty { ImagePipeline.shared.prefetch(Array(fresh)) }
        prefetchedURLs = prefetchedURLs.intersection(window).union(fresh)
    }

    func cancelPrefetches() {
        guard !prefetchedURLs.isEmpty else { return }
        ImagePipeline.shared.cancelPrefetch(Array(prefetchedURLs))
        prefetchedURLs.removeAll()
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
        minCardWidth: CGFloat = GridView.Style.minCardWidth,
        openCollection: @escaping (RaindropCollection.ID) -> Void
    ) -> some View {
        modifier(GridBehaviorModifier(
            controller: controller,
            raindrops: raindrops,
            selection: selection,
            minCardWidth: minCardWidth,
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

/// Owns `@State private var position` in isolation so SwiftUI's continuous scroll-position updates
/// don't re-evaluate `GridBehaviorModifier` (key responder, drag container) on every row scroll.
private struct GridScrollAnchorModifier: ViewModifier {
    let controller: GridController
    @State private var position = ScrollPosition(idType: Raindrop.ID.self)

    func body(content: Content) -> some View {
        content
            // Keeps the top card in place while the grid reflows for a new width.
            .scrollPosition($position, anchor: .top)
            .onChange(of: controller.scrollRequest) { _, request in
                guard let request else { return }
                if request.animated {
                    withAnimation { position.scrollTo(id: request.id, anchor: request.anchor) }
                } else {
                    position.scrollTo(id: request.id, anchor: request.anchor)
                }
            }
    }
}

private struct GridBehaviorModifier: ViewModifier {
    @Environment(LibraryStore.self) private var store
    @Environment(ActionPrompts.self) private var prompts
    @Environment(\.openURL) private var openURL

    let controller: GridController
    let raindrops: [Raindrop]
    @Binding var selection: Set<Raindrop.ID>
    let minCardWidth: CGFloat
    let openCollection: (RaindropCollection.ID) -> Void

    private var selected: [Raindrop] {
        raindrops.filter { selection.contains($0.id) }
    }

    func body(content: Content) -> some View {
        content
            .modifier(GridScrollAnchorModifier(controller: controller))
            .onScrollTargetVisibilityChange(idType: Raindrop.ID.self, threshold: 0.95) {
                controller.updateVisible($0, in: raindrops)
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { newWidth in
                controller.updateViewportWidth(
                    newWidth,
                    minCardWidth: minCardWidth,
                    selection: selection
                )
            }
            .onChange(of: minCardWidth) { _, newMinWidth in
                controller.updateMinCardWidth(newMinWidth)
            }
            .background {
                GridKeyResponder(keys: controller.keys, actions: GridKeyActions(
                    move: { direction, extending in
                        if let scroll = controller.move(
                            direction,
                            extending: extending,
                            columns: controller.columns,
                            raindrops: raindrops,
                            selection: &selection
                        ) {
                            controller.scrollTo(scroll.id, anchor: scroll.anchor, animated: true)
                        }
                    },
                    open: openSelection,
                    preview: { controller.quickLookItems(for: selected) },
                    delete: { prompts.delete(selected, in: store) },
                    clear: { controller.clearSelection(&selection) },
                    selectAll: {
                        controller.selectedCollections = []
                        selection = Set(raindrops.map(\.id))
                    },
                    copy: { selected.compactMap(\.url) }
                ))
            }
            .raindropDragContainer(selection: selection)
            // An open Quick Look panel follows the selection, as in Finder.
            .onChange(of: selection) { controller.keys.view?.reloadPreview() }
            .onChange(of: raindrops) { controller.keys.view?.reloadPreview() }
            .onDisappear {
                controller.cancelPendingReflow()
                controller.cancelPrefetches()
                controller.keys.view?.closePreview()
            }
            .onAppear {
                if let id = controller.adopt(selection, in: raindrops) {
                    controller.scrollTo(id, anchor: .center)
                }
            }
    }

    private func openSelection() {
        // Return opens a collection only when it's the one selected: several have no one place to go.
        if !controller.selectedCollections.isEmpty {
            if controller.selectedCollections.count == 1, let id = controller.selectedCollections.first {
                openCollection(id)
            }
            return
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
