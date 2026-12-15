//
//  GuideGridView.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/13/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// The guide grid: one scroll view that scrolls both ways, with the time ruler pinned to the top and the channel
/// column pinned to the leading edge.
///
/// Dev Note: - Why one scroll view
/// Each row scrolling on its own (the old guide) means copying one row's offset to every other row and the ruler,
/// which lags a frame and fights momentum.  With one scroll view the ruler and every row share a single horizontal
/// offset, so a program's edges always line up with the ruler.
/// - Vertical: the ruler is the pinned section header of a lazy stack, so it stays at the top.
/// - Horizontal: the ruler and the rows scroll together; the channel cells and the ruler's corner are held at the
///   leading edge with `pinnedToLeadingEdge()`.
/// - Rows are lazy vertically; horizontally each row draws only the blocks in `GuideModel.visibleRange`.
struct GuideGridView: View {
    
    let metrics: GuideMetrics
    let model: GuideModel
    
    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    @State private var position = ScrollPosition()
    @State private var scrollToSelectedTask: Task<Void, Never>?
    /// The side safe areas (landscape: sensor housing and the opposite edge).  The grid is padded clear of them.
    @State private var sideSafeAreaInsets = EdgeInsets()
    /// The scroll view's height and furthest vertical offset, for placing the playing row on a snapped offset.
    @State private var verticalExtent: VerticalExtent?
    
    var body: some View {
        // A scroll view runs its content into the safe areas it touches.  In landscape that put programs (and touches)
        // beside the sensor housing, left of the channel column.  So the grid ignores the side safe areas (its scroll
        // view has none to run into) and is padded by their size instead, measured by a background that respects them.
        grid
            .clipped()
            .padding(.leading, sideSafeAreaInsets.leading)
            .padding(.trailing, sideSafeAreaInsets.trailing)
            .ignoresSafeArea(.container, edges: .horizontal)
            .background {
                Color.clear
                    .onGeometryChange(for: EdgeInsets.self) { proxy in
                        proxy.safeAreaInsets
                    } action: { insets in
                        sideSafeAreaInsets = insets
                    }
            }
    }
    
    private var grid: some View {
        let timeline = model.timeline
        
        return ScrollView([.horizontal, .vertical]) {
            LazyVStack(alignment: .leading, spacing: metrics.rowGap, pinnedViews: [.sectionHeaders]) {
                Section {
                    ForEach(swiftDataController.channelBundleMap.channelIds, id: \.self) { channelId in
                        GuideRowView(channelId: channelId, metrics: metrics, model: model)
                            .id(channelId)
                    }
                } header: {
                    GuideTimeRulerView(metrics: metrics, model: model)
                }
            }
            .scrollTargetLayout()
            .frame(width: metrics.channelColumnWidth + timeline.contentWidth, alignment: .leading)
            .padding(.bottom, metrics.rowGap)
        }
        .scrollPosition($position)
        .scrollTargetBehavior(GuideSnapScrollBehavior(halfHourWidth: timeline.pointsPerMinute * 30,
                                                      rowStride: metrics.rowHeight + metrics.rowGap))
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .onScrollGeometryChange(for: GridScrollGeometry.self) { geometry in
            GridScrollGeometry(visibleRect: geometry.visibleRect,
                               containerHeight: geometry.containerSize.height,
                               maxOffsetY: geometry.contentSize.height - geometry.containerSize.height)
        } action: { _, scrollGeometry in
            model.updateVisibleRect(minX: scrollGeometry.visibleRect.minX, width: scrollGeometry.visibleRect.width)
            let extent = VerticalExtent(containerHeight: scrollGeometry.containerHeight,
                                        maxOffsetY: scrollGeometry.maxOffsetY)
            if extent != verticalExtent {
                verticalExtent = extent
            }
        }
        .onChange(of: model.jumpToNowRequest) { _, _ in
            withAnimation(.smooth) {
                position.scrollTo(x: 0)
            }
        }
        .onChange(of: swiftDataController.channelBundleMap.mapCount) { _, _ in
            scrollToSelected()
        }
        .onAppear {
            scrollToSelected()
        }
    }
    
    /// Scrolls the playing channel's row to about the middle, with the timeline at Now.
    ///
    /// The offset is snapped like a scroll gesture's (`GuideSnapScrollBehavior`), since the behavior only applies to
    /// gestures.  Otherwise the guide would open with a row half under the ruler, and the first swipe, even a
    /// horizontal one, would also shift the rows to snap them.
    private func scrollToSelected() {
        scrollToSelectedTask?.cancel()
        scrollToSelectedTask = Task { @MainActor in
            // Let the lazy stack lay out first.
            try? await Task.sleep(for: .milliseconds(250))
            guard not(Task.isCancelled) else { return }
            guard let channelId = swiftDataController.selectedChannel?.id else { return }
            
            guard let verticalExtent,
                  let rowIndex = swiftDataController.channelBundleMap.channelIds.firstIndex(of: channelId) else {
                position.scrollTo(id: channelId, anchor: UnitPoint(x: 0, y: 0.5))
                return
            }
            // Row tops sit at rulerHeight + gap + index × stride in the content.  Center the row in the area below the
            // pinned ruler, then snap.
            let stride = metrics.rowHeight + metrics.rowGap
            let rulerHeight = metrics.rulerHeight + metrics.rulerTopPadding
            let rowsAreaHeight = verticalExtent.containerHeight - rulerHeight
            let centeredY = metrics.rowGap + CGFloat(rowIndex) * stride + metrics.rowHeight / 2 - rowsAreaHeight / 2
            let y = GuideSnapScrollBehavior.snap(centeredY, step: stride, max: verticalExtent.maxOffsetY)
            position.scrollTo(x: 0, y: y)
        }
    }
    
    /// What the grid reads from its scroll view: the visible rect for culling, and the vertical extent for snapping.
    private struct GridScrollGeometry: Equatable {
        let visibleRect: CGRect
        let containerHeight: CGFloat
        let maxOffsetY: CGFloat
    }
    
    private struct VerticalExtent: Equatable {
        let containerHeight: CGFloat
        let maxOffsetY: CGFloat
    }
}

/// Where a guide scroll comes to rest: a half-hour mark at the time ruler's left edge, and a row's top just below the
/// ruler.
///
/// The system asks this when a scroll gesture ends (with the spot its deceleration would stop at) and when the
/// scroll view resizes, so the snap happens as part of the glide, not as a second movement.
///
/// Dev Note: - Why plain multiples work
/// - Horizontal: content x = 0 is the timeline origin, which is a half-hour mark, and the channel column is pinned
///   over the leading edge.  An offset of n half-hour widths puts mark n right at the column's edge.
/// - Vertical: the ruler is pinned over the top and rows repeat every row height + gap.  An offset of n strides puts
///   row n right below the ruler, the same as the unscrolled grid shows row 0.
/// - Ends: within one step of the end, the scroll goes all the way to the end instead.  That keeps the last row fully
///   on screen (the top row is the one cut, not the last), and keeps the last programs reachable.
private struct GuideSnapScrollBehavior: ScrollTargetBehavior {
    
    /// Width of 30 minutes on the timeline.
    let halfHourWidth: CGFloat
    /// One row plus the gap below it.
    let rowStride: CGFloat
    
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let maxX = context.contentSize.width - context.containerSize.width
        let maxY = context.contentSize.height - context.containerSize.height
        target.rect.origin.x = Self.snap(target.rect.origin.x, step: halfHourWidth, max: maxX)
        target.rect.origin.y = Self.snap(target.rect.origin.y, step: rowStride, max: maxY)
    }
    
    /// `offset` rounded to the nearest multiple of `step`, or `max` when that multiple is within one step of it.
    static func snap(_ offset: CGFloat, step: CGFloat, max: CGFloat) -> CGFloat {
        guard step > 0, max > 0 else {
            return offset
        }
        let snapped = (offset / step).rounded() * step
        if snapped + step > max {
            return max
        }
        return Swift.max(snapped, 0)
    }
}
