//
//  StickyLeadingEdge.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/13/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

extension View {
    
    /// Holds the view at the leading edge of the enclosing horizontal scroll view, whichever way it scrolls.
    ///
    /// Used by the channel column and the ruler's corner.  It pins in both directions, so the bounce at the start of
    /// the timeline (swiping right past Now) doesn't pull the column away from the edge.
    func pinnedToLeadingEdge() -> some View {
        visualEffect { content, proxy in
            let minX = proxy.frame(in: .scrollView(axis: .horizontal)).minX
            return content.offset(x: -minX)
        }
    }
    
    /// Keeps the view from scrolling past `inset` points from the leading edge of the enclosing scroll view.
    ///
    /// Used by program titles, with `inset` = channel column width and `maxOffset` = room left in their block, so a
    /// program that started off screen keeps its title readable next to the channel column.  Unlike
    /// `pinnedToLeadingEdge()` it only pushes right; a title never moves left of its block.
    ///
    /// Dev Note: `visualEffect` runs while rendering, so the view stays put in the same frame the scroll happens.
    /// Reading the scroll offset into state and applying `.offset` would lag a frame behind and jitter.
    func stickyLeadingEdge(inset: CGFloat, maxOffset: CGFloat) -> some View {
        visualEffect { content, proxy in
            let minX = proxy.frame(in: .scrollView(axis: .horizontal)).minX
            let offset = min(max(inset - minX, 0), max(maxOffset, 0))
            return content.offset(x: offset)
        }
    }
}
