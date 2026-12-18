//
//  GuideGridChannelCell.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/15/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import UIKit

/// The channel cell at the start of a tvOS guide row: logo (with a star badge for favorites), number and name, and
/// quality.  The playing channel gets the playing tint and an accent bar.
///
/// Matches the SwiftUI guide's GuideChannelCell; text comes from `GuidePresentation`.  Focused: white, dark text,
/// lifted with a shadow.
final class GuideGridChannelCell: UICollectionViewCell {

    static let reuseIdentifier = "GuideGridChannelCell"

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        logFatal("init(coder:) has not been implemented")
    }

    /// The channel this cell shows, so the controller can find it again.
    private(set) var channelId: ChannelId?

    //MARK: - Configuration

    /// Shows `channel` (`nil` while it loads).
    func configure(channelId: ChannelId, channel: Channel?, isFavorite: Bool, isPlaying: Bool, metrics: GuideMetrics) {
        let isNewChannel = channelId != self.channelId || logoURL != channel?.logoURL
        self.channelId = channelId
        self.metrics = metrics
        self.isPlaying = isPlaying
        self.isFavorite = isFavorite

        titleLabel.text = GuidePresentation.channelCellTitle(channel)
        subtitleLabel.text = GuidePresentation.channelCellSubtitle(channel)
        if let quality = channel?.quality.name {
            qualityLabel.text = quality
            qualityBadge.isHidden = false
        } else {
            qualityBadge.isHidden = true
        }
        accessibilityLabel = GuidePresentation.channelAccessibilityLabel(channel, isFavorite: isFavorite, isPlaying: isPlaying)

        if isNewChannel {
            loadLogo(channel?.logoURL)
        }
        applyMetrics()
        updateAppearance()
    }

    //MARK: - UICollectionViewCell overrides

    override func apply(_ layoutAttributes: UICollectionViewLayoutAttributes) {
        super.apply(layoutAttributes)
        layoutZPosition = CGFloat(layoutAttributes.zIndex)
        updateZPosition()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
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
        logoTask?.cancel()
        logoTask = nil
        // Cleared, so the next configure always loads the logo (even for the same channel).
        channelId = nil
        logoURL = nil
    }

    //MARK: - Private API

    /// Above the other channel cells (5), below the ruler (6).
    private static let focusedZPosition: CGFloat = 5.5

    /// The layout's zIndex for this cell.  Every grid view sets `zPosition` (see GuideGridReusableView).
    private var layoutZPosition: CGFloat = 0

    private func updateZPosition() {
        layer.zPosition = isFocused ? Self.focusedZPosition : layoutZPosition
    }

    @Injected(\.attachmentController)
    private var attachmentController: AttachmentController

    private var metrics: GuideMetrics = .tv
    private var isPlaying = false
    private var isFavorite = false
    private var logoURL: URL?
    private var logoTask: Task<Void, Never>?

    private let cardView = UIView()
    private let accentBar = UIView()
    private let logoBackground = UIView()
    private let logoImageView = UIImageView()
    private let starBadge = UIView()
    private let starImageView = UIImageView(image: UIImage(systemName: "star.fill"))
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let qualityBadge = UIView()
    private let qualityLabel = UILabel()
    private lazy var textStack = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
    private lazy var rowStack = UIStackView(arrangedSubviews: [logoBackground, textStack, qualityBadge])

    private var logoSize: NSLayoutConstraint?
    private var rowStackLeading: NSLayoutConstraint?
    private var rowStackTrailing: NSLayoutConstraint?
    private var accentBarWidth: NSLayoutConstraint?
    private var starSize: NSLayoutConstraint?

    private func commonInit() {
        isAccessibilityElement = true
        accessibilityTraits = .button
        backgroundColor = .clear

        cardView.translatesAutoresizingMaskIntoConstraints = false
        cardView.clipsToBounds = true
        contentView.addSubview(cardView)

        accentBar.translatesAutoresizingMaskIntoConstraints = false
        accentBar.backgroundColor = UIColor(resource: .guideAccent)
        cardView.addSubview(accentBar)

        // Logo in a rounded tile, with the favorite star badge over its top-right corner.
        logoBackground.translatesAutoresizingMaskIntoConstraints = false
        logoBackground.backgroundColor = UIColor(resource: .logoTileBackground)
        logoImageView.translatesAutoresizingMaskIntoConstraints = false
        logoImageView.contentMode = .scaleAspectFit
        logoImageView.tintColor = UIColor(resource: .guideSecondaryText)
        logoBackground.addSubview(logoImageView)

        starBadge.translatesAutoresizingMaskIntoConstraints = false
        starBadge.backgroundColor = UIColor(resource: .guideSurface)
        starImageView.translatesAutoresizingMaskIntoConstraints = false
        starImageView.tintColor = UIColor(resource: .guideStar)
        starImageView.contentMode = .scaleAspectFit
        starBadge.addSubview(starImageView)
        contentView.addSubview(starBadge)

        titleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.lineBreakMode = .byTruncatingTail
        textStack.axis = .vertical
        textStack.spacing = 1
        textStack.alignment = .leading
        textStack.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textStack.setContentHuggingPriority(.defaultLow, for: .horizontal)

        qualityBadge.backgroundColor = UIColor(resource: .guideBadge)
        qualityLabel.translatesAutoresizingMaskIntoConstraints = false
        qualityLabel.textColor = UIColor(resource: .guideSecondaryText)
        qualityBadge.addSubview(qualityLabel)
        qualityBadge.setContentHuggingPriority(.required, for: .horizontal)
        qualityBadge.setContentCompressionResistancePriority(.required, for: .horizontal)

        rowStack.axis = .horizontal
        rowStack.alignment = .center
        rowStack.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(rowStack)

        let logoSize = logoBackground.widthAnchor.constraint(equalToConstant: 0)
        let leading = rowStack.leadingAnchor.constraint(equalTo: cardView.leadingAnchor)
        let trailing = cardView.trailingAnchor.constraint(equalTo: rowStack.trailingAnchor)
        let barWidth = accentBar.widthAnchor.constraint(equalToConstant: 0)
        let starSize = starImageView.widthAnchor.constraint(equalToConstant: 0)
        self.logoSize = logoSize
        rowStackLeading = leading
        rowStackTrailing = trailing
        accentBarWidth = barWidth
        self.starSize = starSize

        NSLayoutConstraint.activate([
            cardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            cardView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            cardView.topAnchor.constraint(equalTo: contentView.topAnchor),
            cardView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            accentBar.leadingAnchor.constraint(equalTo: cardView.leadingAnchor),
            accentBar.topAnchor.constraint(equalTo: cardView.topAnchor),
            accentBar.bottomAnchor.constraint(equalTo: cardView.bottomAnchor),
            barWidth,

            leading,
            trailing,
            rowStack.centerYAnchor.constraint(equalTo: cardView.centerYAnchor),

            logoSize,
            logoBackground.heightAnchor.constraint(equalTo: logoBackground.widthAnchor),
            logoImageView.centerXAnchor.constraint(equalTo: logoBackground.centerXAnchor),
            logoImageView.centerYAnchor.constraint(equalTo: logoBackground.centerYAnchor),
            logoImageView.widthAnchor.constraint(equalTo: logoBackground.widthAnchor, multiplier: 0.8),
            logoImageView.heightAnchor.constraint(equalTo: logoBackground.heightAnchor, multiplier: 0.8),

            // The badge's center sits just inside the logo's top-right corner, as in the SwiftUI cell.
            starSize,
            starImageView.heightAnchor.constraint(equalTo: starImageView.widthAnchor),
            starBadge.widthAnchor.constraint(equalTo: starImageView.widthAnchor, multiplier: 1.5),
            starBadge.heightAnchor.constraint(equalTo: starBadge.widthAnchor),
            starImageView.centerXAnchor.constraint(equalTo: starBadge.centerXAnchor),
            starImageView.centerYAnchor.constraint(equalTo: starBadge.centerYAnchor),
            starBadge.centerXAnchor.constraint(equalTo: logoBackground.trailingAnchor, constant: -2),
            starBadge.centerYAnchor.constraint(equalTo: logoBackground.topAnchor, constant: 2),

            qualityLabel.leadingAnchor.constraint(equalTo: qualityBadge.leadingAnchor, constant: 10),
            qualityBadge.trailingAnchor.constraint(equalTo: qualityLabel.trailingAnchor, constant: 10),
            qualityLabel.topAnchor.constraint(equalTo: qualityBadge.topAnchor, constant: 4),
            qualityBadge.bottomAnchor.constraint(equalTo: qualityLabel.bottomAnchor, constant: 4),
        ])

        contentView.layer.shadowColor = UIColor(resource: .shadow).cgColor
        contentView.layer.shadowOffset = CGSize(width: 0, height: 12)
        contentView.layer.shadowRadius = 18
        contentView.layer.shadowOpacity = 0

        applyMetrics()
    }

    private func applyMetrics() {
        let logoSide = metrics.channelLogoSize
        cardView.layer.cornerRadius = metrics.cornerRadius
        logoBackground.layer.cornerRadius = logoSide * 0.2
        logoBackground.clipsToBounds = true
        logoSize?.constant = logoSide
        starSize?.constant = logoSide * 0.24
        starBadge.layer.cornerRadius = logoSide * 0.24 * 1.5 / 2
        rowStack.spacing = metrics.channelCellPadding
        rowStack.setCustomSpacing(metrics.channelCellPadding / 2, after: textStack)
        rowStackLeading?.constant = metrics.channelCellPadding
        rowStackTrailing?.constant = metrics.channelCellPadding
        accentBarWidth?.constant = metrics.playingBarWidth
        titleLabel.font = .systemFont(ofSize: metrics.channelTitleSize, weight: .bold)
        subtitleLabel.font = .systemFont(ofSize: metrics.channelSubtitleSize)
        qualityLabel.font = .systemFont(ofSize: metrics.channelSubtitleSize * 0.8, weight: .bold)
        qualityBadge.layer.cornerRadius = (qualityLabel.font.lineHeight + 8) / 2
    }

    private func updateAppearance() {
        starBadge.isHidden = not(isFavorite)
        accentBar.isHidden = not(isPlaying)
        if isFocused {
            cardView.backgroundColor = UIColor(resource: .focusedBackground)
            titleLabel.textColor = UIColor(resource: .guideSurface)
            subtitleLabel.textColor = UIColor(resource: .guideFocusedSecondaryText)
            contentView.layer.shadowOpacity = 1
        } else {
            cardView.backgroundColor = UIColor(isPlaying ? GuideColors.channelCellPlaying : GuideColors.channelCell)
            titleLabel.textColor = UIColor(resource: .guideText)
            subtitleLabel.textColor = UIColor(resource: .guideSecondaryText)
            contentView.layer.shadowOpacity = 0
        }
    }

    /// The focus lift.  On the content view, since the collection view sets the cell's own transform.
    private func updateFocusTransform() {
        contentView.transform = isFocused ? CGAffineTransform(scaleX: 1.05, y: 1.05) : .identity
    }

    private func loadLogo(_ url: URL?) {
        logoTask?.cancel()
        logoURL = url
        logoImageView.image = UIImage(systemName: "tv")
        guard let url else { return }
        let attachmentController = self.attachmentController
        logoTask = Task { [weak self] in
            let image = try? await attachmentController.fetchPlatformImage(url)
            guard let self, not(Task.isCancelled), self.logoURL == url, let image else { return }
            self.logoImageView.image = image
        }
    }
}
