//
//  GuideGridLayout.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/15/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import UIKit

/// The tvOS guide grid's supplementary and decoration view kinds.
enum GuideGridElementKind {
    /// The time ruler, pinned to the top (supplementary).
    static let ruler = "GuideGridRuler"
    /// The date over the channel column, pinned to the top left (supplementary).
    static let corner = "GuideGridCorner"
    /// The red current-time line through the rows (decoration).
    static let nowLine = "GuideGridNowLine"
    /// The opaque strip behind the channel column, so blocks scrolling under it don't show through (decoration).
    static let columnBackground = "GuideGridColumnBackground"
    /// The playing channel's row tint (decoration).  Item 0 runs behind the blocks, item 1 behind the channel cell.
    static let playingRow = "GuideGridPlayingRow"
}

/// What the layout needs to know about the guide's rows.
@MainActor
protocol GuideGridLayoutDataSource: AnyObject {
    /// One row per channel.
    var rowCount: Int { get }
    /// The row's programs, sorted by start time.  `nil` while loading; empty for a channel with no guide information.
    func programs(inRow row: Int) -> [ProgramSlot]?
    /// The playing channel's row, if it's in the guide.
    var playingRow: Int? { get }
}

/// Layout attributes with what the guide's cells need beyond a frame.
final class GuideGridLayoutAttributes: UICollectionViewLayoutAttributes {

    /// Program blocks: true when the block is cut off at the channel column's edge (its leading corners are square,
    /// as if it ran on under the column).
    var isClippedLeading = false

    /// Program blocks airing now: the width of the progress bar, which ends at the now line.  0 otherwise.
    var progressWidth: CGFloat = 0

    /// The ruler: the grid's horizontal scroll offset.  The ruler stays put and draws its marks shifted by this.
    var contentOffsetX: CGFloat = 0

    // UIKit copies and compares attributes on the main thread, where the layout makes them.

    override func copy(with zone: NSZone? = nil) -> Any {
        let copy = super.copy(with: zone)
        if let copy = copy as? GuideGridLayoutAttributes {
            MainActor.assumeIsolated {
                copy.isClippedLeading = isClippedLeading
                copy.progressWidth = progressWidth
                copy.contentOffsetX = contentOffsetX
            }
        }
        return copy
    }

    override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? GuideGridLayoutAttributes else {
            return false
        }
        let isSame = MainActor.assumeIsolated {
            other.isClippedLeading == isClippedLeading
                && other.progressWidth == progressWidth
                && other.contentOffsetX == contentOffsetX
        }
        return isSame && super.isEqual(object)
    }
}

/// The tvOS guide grid: one row per channel (one section each), the time ruler pinned along the top and the channel
/// column pinned to the leading edge.  All rows scroll together, so a block's edges always line up with the ruler.
///
/// Items in a section: item 0 is the channel cell, then one item per program (or one "No guide information" item
/// for a channel with no programs).  Until a row's programs load, it has the channel cell only.
///
/// Content coordinates (the same as the SwiftUI guide's):
/// - x: `leadingInset`, then the channel column, then the timeline (`timelineMinX` is the timeline origin).
/// - y: the ruler (`headerHeight`), a gap, then rows every `rowStride`.
///
/// Dev Note: - Blocks cut off at the channel column
/// The column is pinned over the timeline, so a block that started earlier runs on under it.  The visible part of
/// such a block is laid out as its frame (starting at the column's edge, `isClippedLeading`).  That keeps its title
/// in view without moving it every frame, and gives the focus engine the frame people see: Right from the channel
/// cell lands on the block shown next to it, not one further on.  A block hidden entirely under the column keeps its
/// real frame, just left of the column's edge, so Left from the first block shown still finds the earlier program
/// (the grid then scrolls it into view) before the channel cell, which sits a row gap further away.
///
/// The pinned views and cut-off blocks depend on the scroll offset, so the layout is invalidated on every bounds
/// change.  That's cheap: rows and blocks in a rect are found directly (rows by division, blocks by binary search),
/// nothing is cached for the whole grid, and a TV screen shows about 60 elements.
@MainActor
final class GuideGridLayout: UICollectionViewLayout {

    weak var dataSource: GuideGridLayoutDataSource?

    var metrics: GuideMetrics = .tv {
        didSet {
            if metrics != oldValue { invalidateLayout() }
        }
    }

    /// Maps time to x.  `nil` until the guide has a size.
    var timeline: GuideTimeline? {
        didSet {
            if timeline != oldValue { invalidateLayout() }
        }
    }

    /// The current time: the now line and progress bars.
    var now: Date = .now {
        didSet {
            if now != oldValue { invalidateLayout() }
        }
    }

    /// Space before the channel column, so a focused channel cell's lift isn't clipped by the grid's edge.
    let leadingInset: CGFloat

    init(leadingInset: CGFloat) {
        self.leadingInset = leadingInset
        super.init()
    }

    required init?(coder: NSCoder) {
        logFatal("init(coder:) has not been implemented")
    }

    override class var layoutAttributesClass: AnyClass {
        return GuideGridLayoutAttributes.self
    }

    //MARK: - Geometry

    /// The ruler's height, with the room above it.
    var headerHeight: CGFloat { metrics.rulerTopPadding + metrics.rulerHeight }

    /// One row plus the gap below it.
    var rowStride: CGFloat { metrics.rowHeight + metrics.rowGap }

    /// Content x of the timeline's origin: the channel column's trailing edge, unscrolled.
    var timelineMinX: CGFloat { leadingInset + metrics.channelColumnWidth }

    /// Width of 30 minutes on the timeline.
    var halfHourWidth: CGFloat { (timeline?.pointsPerMinute ?? 1) * 30 }

    /// The top of `row` in content coordinates.
    func rowTop(_ row: Int) -> CGFloat {
        return headerHeight + metrics.rowGap + CGFloat(row) * rowStride
    }

    /// The row at content y `y`, if it's in a row (not in a gap or past the end).
    func row(atY y: CGFloat) -> Int? {
        let offset = y - headerHeight - metrics.rowGap
        guard offset >= 0 else { return nil }
        let row = Int(offset / rowStride)
        guard row < (dataSource?.rowCount ?? 0), offset - CGFloat(row) * rowStride <= metrics.rowHeight else { return nil }
        return row
    }

    /// A program's frame before it's cut at the channel column: its start and end times on the timeline, less the
    /// block inset on each side.
    func naturalFrame(of program: ProgramSlot, row: Int) -> CGRect {
        guard let timeline else { return .zero }
        let minX = timelineMinX + timeline.x(for: program.startTime) + metrics.blockInset
        let maxX = timelineMinX + timeline.x(for: program.endTime) - metrics.blockInset
        return CGRect(x: minX, y: rowTop(row), width: max(maxX - minX, 1), height: metrics.rowHeight)
    }

    override var collectionViewContentSize: CGSize {
        let rowCount = dataSource?.rowCount ?? 0
        let width = timelineMinX + (timeline?.contentWidth ?? 0)
        // rowTop(rowCount) is the last row's bottom plus a gap.
        return CGSize(width: width, height: rowTop(rowCount))
    }

    override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool {
        return true
    }

    //MARK: - Attributes

    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        guard let dataSource, let collectionView, timeline != nil else { return [] }
        let bounds = collectionView.bounds
        var result: [UICollectionViewLayoutAttributes] = []

        // Rows overlapping the rect.
        let rowCount = dataSource.rowCount
        if rowCount > 0 {
            let firstRow = max(Int(floor((rect.minY - headerHeight - metrics.rowGap) / rowStride)), 0)
            let lastRow = min(Int(floor((rect.maxY - headerHeight) / rowStride)), rowCount - 1)
            if firstRow <= lastRow {
                for row in firstRow...lastRow {
                    result.append(channelAttributes(row: row, bounds: bounds))
                    result.append(contentsOf: programAttributes(row: row, in: rect, bounds: bounds))
                }
            }
        }

        // Pinned and decoration views (all inside the visible bounds).
        result.append(contentsOf: pinnedAttributes(bounds: bounds).filter { $0.frame.intersects(rect) })
        return result
    }

    override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        guard let collectionView else { return nil }
        let bounds = collectionView.bounds
        if indexPath.item == 0 {
            return channelAttributes(row: indexPath.section, bounds: bounds)
        }
        guard let programs = dataSource?.programs(inRow: indexPath.section) else { return nil }
        if programs.isEmpty {
            return noGuideAttributes(row: indexPath.section, bounds: bounds)
        }
        let index = indexPath.item - 1
        guard programs.indices.contains(index) else { return nil }
        return programAttributes(programs[index], indexPath: indexPath, bounds: bounds)
    }

    override func layoutAttributesForSupplementaryView(ofKind elementKind: String,
                                                       at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        guard let collectionView else { return nil }
        return pinnedAttributes(bounds: collectionView.bounds).first {
            $0.representedElementKind == elementKind && $0.indexPath == indexPath
        }
    }

    override func layoutAttributesForDecorationView(ofKind elementKind: String,
                                                    at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        guard let collectionView else { return nil }
        return pinnedAttributes(bounds: collectionView.bounds).first {
            $0.representedElementKind == elementKind && $0.indexPath == indexPath
        }
    }

    //MARK: - Private API

    private enum ZIndex {
        static let playingRow = -1
        static let program = 0
        static let nowLine = 2
        static let columnBackground = 3
        static let playingRowColumn = 4
        static let channel = 5
        static let ruler = 6
        static let corner = 7
    }

    /// The channel cell, pinned to the leading edge.  It ends a row gap before the timeline (see the Dev Note).
    private func channelAttributes(row: Int, bounds: CGRect) -> GuideGridLayoutAttributes {
        let attributes = GuideGridLayoutAttributes(forCellWith: IndexPath(item: 0, section: row))
        attributes.frame = CGRect(x: bounds.minX + leadingInset,
                                  y: rowTop(row),
                                  width: metrics.channelColumnWidth - metrics.rowGap,
                                  height: metrics.rowHeight)
        attributes.zIndex = ZIndex.channel
        return attributes
    }

    /// The program blocks of `row` that overlap `rect`.
    private func programAttributes(row: Int, in rect: CGRect, bounds: CGRect) -> [GuideGridLayoutAttributes] {
        guard let timeline, let programs = dataSource?.programs(inRow: row) else { return [] }
        if programs.isEmpty {
            let attributes = noGuideAttributes(row: row, bounds: bounds)
            return attributes.frame.intersects(rect) ? [attributes] : []
        }

        // First program ending after the rect's start (programs are sorted and don't overlap).
        let startDate = timeline.date(forX: rect.minX - timelineMinX)
        let endDate = timeline.date(forX: rect.maxX - timelineMinX)
        var low = 0
        var high = programs.count
        while low < high {
            let mid = (low + high) / 2
            if programs[mid].endTime <= startDate {
                low = mid + 1
            } else {
                high = mid
            }
        }

        var result: [GuideGridLayoutAttributes] = []
        var index = low
        while index < programs.count, programs[index].startTime < endDate {
            let attributes = programAttributes(programs[index], indexPath: IndexPath(item: index + 1, section: row), bounds: bounds)
            if attributes.frame.intersects(rect) {
                result.append(attributes)
            }
            index += 1
        }
        return result
    }

    private func programAttributes(_ program: ProgramSlot, indexPath: IndexPath, bounds: CGRect) -> GuideGridLayoutAttributes {
        let attributes = GuideGridLayoutAttributes(forCellWith: indexPath)
        let natural = naturalFrame(of: program, row: indexPath.section)
        let (frame, isClipped) = clippedAtColumn(natural, bounds: bounds)
        attributes.frame = frame
        attributes.isClippedLeading = isClipped
        attributes.zIndex = ZIndex.program
        if program.isAiring(at: now), let timeline {
            let nowX = timelineMinX + timeline.x(for: now)
            attributes.progressWidth = min(max(nowX - frame.minX, 0), frame.width)
        }
        return attributes
    }

    /// The one block of a row with no guide information: the whole timeline.
    private func noGuideAttributes(row: Int, bounds: CGRect) -> GuideGridLayoutAttributes {
        let attributes = GuideGridLayoutAttributes(forCellWith: IndexPath(item: 1, section: row))
        let width = (timeline?.contentWidth ?? 0) - metrics.blockInset * 2
        let natural = CGRect(x: timelineMinX + metrics.blockInset, y: rowTop(row), width: max(width, 1), height: metrics.rowHeight)
        let (frame, isClipped) = clippedAtColumn(natural, bounds: bounds)
        attributes.frame = frame
        attributes.isClippedLeading = isClipped
        attributes.zIndex = ZIndex.program
        return attributes
    }

    /// `frame` cut to start at the channel column's edge, when it runs under the column and enough of it shows.
    /// A block hidden (or nearly) under the column keeps its frame (see the Dev Note).
    ///
    /// Nothing is laid out left of the timeline's origin.  There's no time to scroll back to, so a block that started
    /// earlier begins at the origin, cut off, and focus can't land on a block left of the ruler.
    private func clippedAtColumn(_ frame: CGRect, bounds: CGRect) -> (frame: CGRect, isClipped: Bool) {
        var frame = frame
        var startsBeforeOrigin = false
        let originMinX = timelineMinX + metrics.blockInset
        if frame.minX < originMinX {
            frame.size.width = max(frame.maxX - originMinX, 1)
            frame.origin.x = originMinX
            startsBeforeOrigin = true
        }
        
        let columnEdge = max(bounds.minX, 0) + timelineMinX
        let visibleMinX = columnEdge + metrics.blockInset
        guard frame.minX < visibleMinX else {
            return (frame, startsBeforeOrigin)
        }
        guard frame.maxX - visibleMinX >= metrics.cornerRadius * 2 else {
            return (frame, startsBeforeOrigin)
        }
        var clipped = frame
        clipped.origin.x = visibleMinX
        clipped.size.width = frame.maxX - visibleMinX
        return (clipped, true)
    }

    /// The ruler, corner, column background, now line and playing row tint.
    private func pinnedAttributes(bounds: CGRect) -> [GuideGridLayoutAttributes] {
        var result: [GuideGridLayoutAttributes] = []
        let columnWidth = timelineMinX

        let ruler = GuideGridLayoutAttributes(forSupplementaryViewOfKind: GuideGridElementKind.ruler,
                                              with: IndexPath(item: 0, section: 0))
        ruler.frame = CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: headerHeight)
        ruler.contentOffsetX = bounds.minX
        ruler.zIndex = ZIndex.ruler
        result.append(ruler)

        let corner = GuideGridLayoutAttributes(forSupplementaryViewOfKind: GuideGridElementKind.corner,
                                               with: IndexPath(item: 0, section: 0))
        corner.frame = CGRect(x: bounds.minX, y: bounds.minY, width: columnWidth, height: headerHeight)
        corner.zIndex = ZIndex.corner
        result.append(corner)

        let column = GuideGridLayoutAttributes(forDecorationViewOfKind: GuideGridElementKind.columnBackground,
                                               with: IndexPath(item: 0, section: 0))
        column.frame = CGRect(x: bounds.minX, y: bounds.minY, width: columnWidth, height: bounds.height)
        column.zIndex = ZIndex.columnBackground
        result.append(column)

        if let timeline, now >= timeline.origin {
            let nowLine = GuideGridLayoutAttributes(forDecorationViewOfKind: GuideGridElementKind.nowLine,
                                                    with: IndexPath(item: 0, section: 0))
            nowLine.frame = CGRect(x: timelineMinX + timeline.x(for: now) - 1,
                                   y: bounds.minY + headerHeight,
                                   width: 2,
                                   height: max(bounds.height - headerHeight, 0))
            nowLine.zIndex = ZIndex.nowLine
            result.append(nowLine)
        }

        if let playingRow = dataSource?.playingRow {
            let top = rowTop(playingRow)
            let behindBlocks = GuideGridLayoutAttributes(forDecorationViewOfKind: GuideGridElementKind.playingRow,
                                                         with: IndexPath(item: 0, section: 0))
            behindBlocks.frame = CGRect(x: bounds.minX, y: top, width: bounds.width, height: metrics.rowHeight)
            behindBlocks.zIndex = ZIndex.playingRow
            result.append(behindBlocks)

            let behindChannel = GuideGridLayoutAttributes(forDecorationViewOfKind: GuideGridElementKind.playingRow,
                                                          with: IndexPath(item: 1, section: 0))
            behindChannel.frame = CGRect(x: bounds.minX, y: top, width: columnWidth, height: metrics.rowHeight)
            behindChannel.zIndex = ZIndex.playingRowColumn
            result.append(behindChannel)
        }
        return result
    }
}
