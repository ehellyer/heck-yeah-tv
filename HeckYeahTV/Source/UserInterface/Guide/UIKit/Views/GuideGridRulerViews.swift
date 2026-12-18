//
//  GuideGridRulerViews.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/15/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import UIKit

/// Base for the grid's pinned and decoration views: draws in `zIndex` order using `zPosition`.
///
/// The cells raise their `zPosition` while focused (see GuideGridProgramCell and GuideGridChannelCell), so every view
/// in the grid sets it explicitly.  Otherwise a cell that had been focused could draw over the pinned ruler and corner.
class GuideGridReusableView: UICollectionReusableView {
    override func apply(_ layoutAttributes: UICollectionViewLayoutAttributes) {
        super.apply(layoutAttributes)
        layer.zPosition = CGFloat(layoutAttributes.zIndex)
    }
}

/// The tvOS guide's time ruler: half-hour labels and ticks on the same scale as the blocks, and the red current-time
/// pill.  Matches the SwiftUI guide's GuideTimeRulerView; labels come from `GuidePresentation`.
///
/// The layout pins it to the top of the visible area and passes the horizontal scroll offset, and the ruler draws
/// only the marks in view.  The corner (date and Now) covers its leading part.
final class GuideGridRulerView: GuideGridReusableView {

    static let reuseIdentifier = "GuideGridRulerView"

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(resource: .guideRuler)
        clipsToBounds = true

        bottomLine.backgroundColor = UIColor(resource: .guideRulerLine)
        addSubview(bottomLine)

        nowLine.backgroundColor = UIColor(resource: .guideNowLine)
        addSubview(nowLine)

        nowPill.backgroundColor = UIColor(resource: .guideNowLine)
        nowPill.textColor = UIColor(resource: .guideNowPillText)
        nowPill.textAlignment = .center
        nowPill.clipsToBounds = true
        addSubview(nowPill)
    }

    required init?(coder: NSCoder) {
        logFatal("init(coder:) has not been implemented")
    }

    /// - Parameter timelineMinX: Content x of the timeline's origin (`GuideGridLayout.timelineMinX`).
    func configure(timeline: GuideTimeline, now: Date, metrics: GuideMetrics, timelineMinX: CGFloat) {
        self.timeline = timeline
        self.now = now
        self.metrics = metrics
        self.timelineMinX = timelineMinX
        nowPill.font = .systemFont(ofSize: metrics.rulerFontSize * 0.85, weight: .bold)
        nowPill.text = GuidePresentation.shortTime(now)
        nowPill.accessibilityLabel = GuidePresentation.nowPillAccessibilityLabel(now)
        setNeedsLayout()
    }

    override func apply(_ layoutAttributes: UICollectionViewLayoutAttributes) {
        super.apply(layoutAttributes)
        if let attributes = layoutAttributes as? GuideGridLayoutAttributes, attributes.contentOffsetX != contentOffsetX {
            contentOffsetX = attributes.contentOffsetX
            setNeedsLayout()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let top = metrics.rulerTopPadding
        let band = metrics.rulerLabelBandHeight
        bottomLine.frame = CGRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1)

        guard let timeline else {
            labels.forEach { $0.isHidden = true }
            ticks.forEach { $0.isHidden = true }
            nowLine.isHidden = true
            nowPill.isHidden = true
            return
        }

        // Marks from a little before the leading edge (a label starts right of its mark) to the trailing edge.
        let startX = max(contentOffsetX - 300, 0)
        let endX = max(contentOffsetX + bounds.width - timelineMinX, startX)
        let marks = timeline.halfHourMarks(in: DateInterval(start: timeline.date(forX: startX), end: timeline.date(forX: endX)))
        ensurePool(count: marks.count)

        for (index, mark) in marks.enumerated() {
            let x = timelineMinX + timeline.x(for: mark) - contentOffsetX
            let isHour = GuidePresentation.isHourMark(mark)
            let tickStyle = GuidePresentation.rulerTick(isHour: isHour)
            let tickHeight = metrics.rulerHeight * tickStyle.heightFraction

            let tick = ticks[index]
            tick.isHidden = false
            tick.backgroundColor = UIColor(resource: .guideRulerTick).withAlphaComponent(tickStyle.opacity)
            tick.frame = CGRect(x: x, y: top + metrics.rulerHeight - tickHeight, width: 1, height: tickHeight)

            let label = labels[index]
            label.isHidden = false
            label.text = GuidePresentation.rulerLabel(for: mark)
            label.font = .systemFont(ofSize: metrics.rulerFontSize, weight: isHour ? .bold : .medium)
            label.textColor = UIColor(isHour ? GuideColors.text : GuideColors.secondaryText)
            let width = label.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: band)).width
            label.frame = CGRect(x: x + metrics.rulerFontSize * 0.4, y: top, width: width, height: band)
        }
        for index in marks.count..<labels.count {
            labels[index].isHidden = true
            ticks[index].isHidden = true
        }

        // The current time: a red line below the labels and a pill, nudged right to stay clear of the channel column,
        // and hidden once the line itself is under it.
        let nowX = timelineMinX + timeline.x(for: now) - contentOffsetX
        let isNowVisible = now >= timeline.origin && nowX >= timelineMinX
        nowLine.isHidden = not(isNowVisible)
        nowPill.isHidden = not(isNowVisible)
        guard isNowVisible else { return }

        let lowerBandHeight = metrics.rulerHeight - band
        nowLine.frame = CGRect(x: nowX - 1, y: top + band, width: 2, height: lowerBandHeight)

        let textSize = nowPill.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: lowerBandHeight))
        let pillSize = CGSize(width: textSize.width + 20, height: min(textSize.height + 2, lowerBandHeight))
        let minimumCenterX = GuidePresentation.nowPillMinimumCenterX(channelColumnWidth: timelineMinX, pillWidth: pillSize.width)
        let centerX = max(nowX, minimumCenterX)
        nowPill.frame = CGRect(x: centerX - pillSize.width / 2,
                               y: top + band + (lowerBandHeight - pillSize.height) / 2,
                               width: pillSize.width,
                               height: pillSize.height)
        nowPill.layer.cornerRadius = pillSize.height / 2
    }

    //MARK: - Private API

    private var timeline: GuideTimeline?
    private var now: Date = .now
    private var metrics: GuideMetrics = .tv
    private var timelineMinX: CGFloat = 0
    private var contentOffsetX: CGFloat = 0

    private var labels: [UILabel] = []
    private var ticks: [UIView] = []
    private let bottomLine = UIView()
    private let nowLine = UIView()
    private let nowPill = UILabel()

    /// Labels and ticks are reused as the ruler scrolls; this makes sure there are at least `count` of each.
    private func ensurePool(count: Int) {
        while labels.count < count {
            let label = UILabel()
            insertSubview(label, belowSubview: nowLine)
            labels.append(label)
            let tick = UIView()
            insertSubview(tick, belowSubview: nowLine)
            ticks.append(tick)
        }
    }
}

/// The ruler's pinned corner, over the channel column: the date.
///
/// No Now button on tvOS (the SwiftUI guide has one): Up from the rows always means the channel above, so a button
/// here was out of reach from most of the guide.  Jump to Now is in the Hold Select menu.
final class GuideGridCornerView: GuideGridReusableView {

    static let reuseIdentifier = "GuideGridCornerView"

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(resource: .guideRuler)

        dateLabel.textColor = UIColor(resource: .guideSecondaryText)
        dateLabel.lineBreakMode = .byTruncatingTail
        addSubview(dateLabel)

        bottomLine.backgroundColor = UIColor(resource: .guideRulerLine)
        addSubview(bottomLine)
    }

    required init?(coder: NSCoder) {
        logFatal("init(coder:) has not been implemented")
    }

    /// - Parameter leadingInset: Space before the channel column (`GuideGridLayout.leadingInset`).
    func configure(now: Date, metrics: GuideMetrics, leadingInset: CGFloat) {
        self.metrics = metrics
        self.leadingInset = leadingInset
        dateLabel.font = .systemFont(ofSize: metrics.rulerFontSize, weight: .semibold)
        dateLabel.text = GuidePresentation.rulerDateText(now)
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let top = metrics.rulerTopPadding
        let band = metrics.rulerLabelBandHeight
        let padding = metrics.rulerFontSize * 0.6
        // Lined up with the channel cells below (the column minus its trailing gap).
        let minX = leadingInset + padding
        let maxX = leadingInset + metrics.channelColumnWidth - metrics.rowGap - padding
        dateLabel.frame = CGRect(x: minX, y: top, width: max(maxX - minX, 0), height: band)
        bottomLine.frame = CGRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1)
    }

    //MARK: - Private API

    private var metrics: GuideMetrics = .tv
    private var leadingInset: CGFloat = 0
    private let dateLabel = UILabel()
    private let bottomLine = UIView()
}

//MARK: - Decoration views

/// The red current-time line through the rows.
final class GuideGridNowLineView: GuideGridReusableView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(resource: .guideNowLine)
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) {
        logFatal("init(coder:) has not been implemented")
    }
}

/// The opaque strip behind the channel column.
final class GuideGridColumnBackgroundView: GuideGridReusableView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(resource: .guideSurface)
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) {
        logFatal("init(coder:) has not been implemented")
    }
}

/// The playing channel's row tint.
final class GuideGridPlayingRowView: GuideGridReusableView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(resource: .guidePlayingRow)
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) {
        logFatal("init(coder:) has not been implemented")
    }
}
