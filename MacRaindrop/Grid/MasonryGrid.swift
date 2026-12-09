//
//  MasonryGrid.swift
//  MacRaindrop
//
//  Created by Rotem Semah on 06/12/2026.
//

import SwiftUI

struct MasonryGrid: Layout {
    var minColumnWidth: CGFloat = 180
    var columnSpacing: CGFloat = 16
    var rowSpacing: CGFloat = 16
    
    func sizeThatFits(
        proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) -> CGSize {
        let proposedWidth = proposal.width ?? minColumnWidth
        let width = proposedWidth.isFinite ? max(0, proposedWidth) : minColumnWidth
        let plan = arrange(width: width, subviews: subviews)
        return CGSize(width: width, height: plan.height)
    }
    
    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize,
        subviews: Subviews, cache: inout ()
    ) {
        let plan = arrange(width: bounds.width, subviews: subviews)
        
        for (subview, origin) in zip(subviews, plan.origins) {
            subview.place(
                at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                anchor: .topLeading,
                proposal: plan.cardProposal
            )
        }
    }
    
    private func arrange(width: CGFloat, subviews: Subviews)
    -> (origins: [CGPoint], height: CGFloat, cardProposal: ProposedViewSize)
    {
        let count = max(1, Int((width + columnSpacing) / (minColumnWidth + columnSpacing)))
        let cardWidth = (width - CGFloat(count - 1) * columnSpacing) / CGFloat(count)
        let cardProposal = ProposedViewSize(width: cardWidth, height: nil)
        var nextY = Array(repeating: CGFloat.zero, count: count)
        
        let origins = subviews.map { subview in
            var column = 0
            // Strict comparison keeps the leading column when heights tie.
            for candidate in nextY.indices.dropFirst() where nextY[candidate] < nextY[column] {
                column = candidate
            }
            
            let origin = CGPoint(
                x: CGFloat(column) * (cardWidth + columnSpacing),
                y: nextY[column]
            )
            nextY[column] += subview.sizeThatFits(cardProposal).height + rowSpacing
            return origin
        }
        
        return (origins, max(0, (nextY.max() ?? 0) - rowSpacing), cardProposal)
    }
}

