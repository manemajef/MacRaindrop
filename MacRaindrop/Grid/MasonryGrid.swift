//
//  MasonryGrid.swift
//  MacRaindrop
//
//  Created by Rotem Semah on 06/12/2026.
//

import SwiftUI

/// A lazy multi-column masonry grid.
///
/// SwiftUI's `Layout` protocol is eager and materializes every child at once, which stalls
/// scrolling and fires cover loads for the entire collection. Instead, this packs items into
/// `columnCount` independent `LazyVStack` columns using a fast estimated height so only visible
/// cards are materialized, while columns stay balanced and never shuffle mid-scroll.
struct MasonryGrid<Item: Identifiable, Content: View>: View {
    let items: [Item]
    let columnCount: Int
    var columnSpacing: CGFloat = 16
    var rowSpacing: CGFloat = 16
    /// Rough height estimate used to pick the shortest column for each item.
    var estimatedHeight: (Item) -> CGFloat
    @ViewBuilder var content: (Item) -> Content

    /// Cached index buckets, recomputed only when item IDs or column count change
    /// (not on selection edits or image loads).
    @State private var cachedKey: CacheKey?
    @State private var cachedBuckets: [[Int]] = []

    private struct CacheKey: Equatable {
        let ids: [Item.ID]
        let columnCount: Int
    }

    private var currentKey: CacheKey {
        CacheKey(ids: items.map(\.id), columnCount: max(1, columnCount))
    }

    private var buckets: [[Int]] {
        let key = currentKey
        if cachedKey == key {
            return cachedBuckets
        }
        return distribute(items, into: key.columnCount)
    }

    var body: some View {
        let buckets = self.buckets
        HStack(alignment: .top, spacing: columnSpacing) {
            ForEach(buckets.indices, id: \.self) { columnIndex in
                LazyVStack(spacing: rowSpacing) {
                    ForEach(buckets[columnIndex].map { items[$0] }) { item in
                        content(item)
                    }
                }
                .frame(maxWidth: .infinity)
                .scrollTargetLayout()
            }
        }
        .onChange(of: currentKey, initial: true) { _, key in
            cachedKey = key
            cachedBuckets = distribute(items, into: key.columnCount)
        }
    }

    private func distribute(_ items: [Item], into count: Int) -> [[Int]] {
        let columnCount = max(1, count)
        var buckets = Array(repeating: [Int](), count: columnCount)
        var heights = Array(repeating: CGFloat.zero, count: columnCount)

        for (index, item) in items.enumerated() {
            var shortest = 0
            // Strict comparison keeps the leading column when heights tie.
            for candidate in heights.indices.dropFirst() where heights[candidate] < heights[shortest] {
                shortest = candidate
            }
            buckets[shortest].append(index)
            heights[shortest] += estimatedHeight(item) + rowSpacing
        }

        return buckets
    }
}

