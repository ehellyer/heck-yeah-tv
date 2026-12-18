//
//  GuideGridProgramCell.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/15/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import UIKit

/// One block in the tvOS guide grid: a program, or "No guide information" for a channel without listings.
///
/// Text and colors come from `GuidePresentation`, so the block matches the SwiftUI guide's.  The layout supplies the
/// frame (the program's times on the timeline), whether the block is cut off at the channel column, and the progress
/// bar's width.
///
/// Focused: white, dark text, lifted with a shadow.
final class GuideGridProgramCell: UICollectionViewCell {

    static let reuseIdentifier = "GuideGridProgramCell"

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        logFatal("init(coder:) has not been implemented")
    }

    //MARK: - Configuration

    /// Shows `program`.
    func configure(program: ProgramSlot, origin: Date, now: Date, isSelected: Bool, metrics: GuideMetrics) {
        self.metrics = metrics
        isNoGuide = false
        isAiring = program.isAiring(at: now)
        isHeroSelected = isSelected
        titleLabel.text = GuidePresentation.blockTitle(program, origin: origin)
        subtitleLabel.text = GuidePresentation.blockSubtitle(program, origin: origin)
        subtitleLabel.isHidden = false
        accessibilityLabel = GuidePresentation.blockAccessibilityLabel(program, now: now)
        applyMetrics()
        updateAppearance()
    }

    /// Shows "No guide information".
    @MainActor
    func configureNoGuide(channel: Channel?, isSelected: Bool, metrics: GuideMetrics) {
        self.metrics = metrics
        isNoGuide = true
        isAiring = false
        isHeroSelected = isSelected
        titleLabel.text = GuidePresentation.noGuideTitle
        subtitleLabel.text = nil
        subtitleLabel.isHidden = true
        accessibilityLabel = GuidePresentation.noGuideAccessibilityLabel(channel)
        applyMetrics()
        updateAppearance()
    }

    /// Updates the selected outline (the hero shows this block) without reconfiguring.
    func setHeroSelected(_ isSelected: Bool) {
        guard isSelected != isHeroSelected else { return }
        isHeroSelected = isSelected
        updateAppearance()
    }

    //MARK: - UICollectionViewCell overrides

    override func apply(_ layoutAttributes: UICollectionViewLayoutAttributes) {
        super.apply(layoutAttributes)
        if let attributes = layoutAttributes as? GuideGridLayoutAttributes {
            isClippedLeading = attributes.isClippedLeading
            progressWidth = attributes.progressWidth
        }
        layoutZPosition = CGFloat(layoutAttributes.zIndex)
        updateZPosition()
        updateCorners()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let height = metrics.blockProgressHeight
        progressView.frame = CGRect(x: 0, y: cardView.bounds.height - height, width: progressWidth, height: height)
        progressView.isHidden = not(isAiring) || progressWidth <= 0
        updateFocusTransform()
    }

    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)
        updateZPosition()
        coordinator.addCoordinatedAnimations { [weak self] in
            self?.updateAppearance()
            self?.updateFocusTransform()
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        isClippedLeading = false
        progressWidth = 0
    }

    //MARK: - Private API

    /// Above the other blocks and the now line (2), below the channel column (3).
    private static let focusedZPosition: CGFloat = 2.5

    /// The layout's zIndex for this cell.  Every grid view sets `zPosition` (see GuideGridReusableView).
    private var layoutZPosition: CGFloat = 0

    private func updateZPosition() {
        layer.zPosition = isFocused ? Self.focusedZPosition : layoutZPosition
    }

    private var metrics: GuideMetrics = .tv
    private var isNoGuide = false
    private var isAiring = false
    private var isHeroSelected = false
    private var isClippedLeading = false
    private var progressWidth: CGFloat = 0

    private let cardView = UIView()
    private let progressView = UIView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private lazy var textStack = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
    private var textLeading: NSLayoutConstraint?
    private var textTrailing: NSLayoutConstraint?

    private func commonInit() {
        isAccessibilityElement = true
        accessibilityTraits = .button
        backgroundColor = .clear

        cardView.translatesAutoresizingMaskIntoConstraints = false
        cardView.clipsToBounds = true
        contentView.addSubview(cardView)
        NSLayoutConstraint.activate([
            cardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            cardView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            cardView.topAnchor.constraint(equalTo: contentView.topAnchor),
            cardView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
        ])

        progressView.backgroundColor = UIColor(resource: .guideAccent)
        cardView.addSubview(progressView)

        titleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.lineBreakMode = .byTruncatingTail
        textStack.axis = .vertical
        textStack.spacing = 1
        textStack.alignment = .leading
        textStack.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(textStack)
        let leading = textStack.leadingAnchor.constraint(equalTo: cardView.leadingAnchor)
        let trailing = cardView.trailingAnchor.constraint(greaterThanOrEqualTo: textStack.trailingAnchor)
        textLeading = leading
        textTrailing = trailing
        NSLayoutConstraint.activate([leading, trailing, textStack.centerYAnchor.constraint(equalTo: cardView.centerYAnchor)])

        contentView.layer.shadowColor = UIColor(resource: .shadow).cgColor
        contentView.layer.shadowOffset = CGSize(width: 0, height: 12)
        contentView.layer.shadowRadius = 18
        contentView.layer.shadowOpacity = 0

        applyMetrics()
    }

    private func applyMetrics() {
        cardView.layer.cornerRadius = metrics.cornerRadius
        titleLabel.font = .systemFont(ofSize: metrics.blockTitleSize, weight: .semibold)
        subtitleLabel.font = .systemFont(ofSize: metrics.blockSubtitleSize)
        textLeading?.constant = metrics.blockTextPadding
        textTrailing?.constant = metrics.blockTextPadding
        updateCorners()
    }

    /// Square leading corners when the block is cut off at the channel column.
    private func updateCorners() {
        cardView.layer.maskedCorners = isClippedLeading
            ? [.layerMaxXMinYCorner, .layerMaxXMaxYCorner]
            : [.layerMinXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMinYCorner, .layerMaxXMaxYCorner]
    }

    private func updateAppearance() {
        if isFocused {
            cardView.backgroundColor = UIColor(resource: .focusedBackground)
            cardView.layer.borderWidth = 0
            titleLabel.textColor = UIColor(resource: .guideSurface)
            subtitleLabel.textColor = UIColor(resource: .guideFocusedSecondaryText)
            contentView.layer.shadowOpacity = 1
            return
        }
        let fill = isNoGuide ? GuideColors.noGuideBlock : GuidePresentation.blockFill(isNow: isAiring)
        cardView.backgroundColor = UIColor(fill)
        cardView.layer.borderColor = UIColor(GuidePresentation.blockStroke(isSelected: isHeroSelected)).cgColor
        cardView.layer.borderWidth = GuidePresentation.blockStrokeWidth(isSelected: isHeroSelected)
        titleLabel.textColor = UIColor(isNoGuide ? GuideColors.secondaryText : GuideColors.text)
        subtitleLabel.textColor = UIColor(resource: .guideSecondaryText)
        contentView.layer.shadowOpacity = 0
    }

    /// The focus lift: about 24 pt bigger, so a block hours long doesn't balloon across the screen.  On the content
    /// view, since the collection view sets the cell's own transform from the layout.
    private func updateFocusTransform() {
        guard isFocused, bounds.width > 0 else {
            contentView.transform = .identity
            return
        }
        let scale = min(1.08, 1 + 24 / bounds.width)
        contentView.transform = CGAffineTransform(scaleX: scale, y: scale)
    }
}
