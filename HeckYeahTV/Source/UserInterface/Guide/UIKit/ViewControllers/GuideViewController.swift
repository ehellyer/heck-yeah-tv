//
//  GuideViewController.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 9/18/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import UIKit
import SwiftData
import Observation
import SwiftUI

/// The tvOS program guide: the hero band (SwiftUI, shared with iOS and macOS) above a time grid where each block's
/// left and right edges sit on its start and end times.
///
/// UIKit on purpose: SwiftUI focus and scrolling didn't hold up with large bundles on Apple TV.  The grid is one
/// collection view (`GuideGridLayout`), so all rows scroll together under the pinned ruler and channel column.
/// State and actions are shared with the SwiftUI guide through `GuideModel`, text and colors through
/// `GuidePresentation`.
///
/// Siri Remote:
/// - Focus drives the hero: the focused block (or channel, with what's on it now) shows there.
/// - Select: a program opens the program details carousel; a channel cell or "No guide information" watches it.
/// - Hold Select: Watch, Add/Remove Favorites, Program Details…, Jump to Now.  A wide block's preview is trimmed to
///   its on-screen part, no wider than a one-hour block, so it isn't scaled to a sliver.  When the menu closes, focus
///   goes back to the item it was opened from (see GuideRootView).
/// - Up and Down move between channels, never onto the ruler: there's no Now button on tvOS, because Up can't mean both
///   "the channel above" and "the button", and from lower rows the button was out of reach.  Jump to Now is in the
///   Hold Select menu.  Left from the channel column: the app menu sidebar (MenuTabView).
/// - Focus scrolling snaps to half-hour marks and whole rows (`GuideSnap`).
class GuideViewController: UIViewController {

    //MARK: - UIViewController overrides

    deinit {
        logDebug("Deallocated GuideViewController at \(Unmanaged.passUnretained(self).toOpaque())")
    }

    required init?(coder: NSCoder) {
        logFatal("init(coder:) has not been implemented")
    }

    override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        let guideStart = ProgramRequestWindow.guideStart()
        self.guideStart = guideStart
        self.model = GuideModel(origin: guideStart)
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        logDebug("Init GuideViewController at \(Unmanaged.passUnretained(self).toOpaque())")
        restoresFocusAfterTransition = false
    }

    override func loadView() {
        let rootView = GuideRootView()
        rootView.controller = self
        view = rootView
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(resource: .guideSurface)

        setupHero()
        setupCollectionView()
        reloadRows()

        programStore.onLoad = { [weak self] channelId, programs in
            self?.apply(programs, for: channelId)
        }
        for tracked in Tracked.allCases {
            track(tracked)
        }
        updateEmptyState()
        startTasks()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // Lets the last row and the end of the timeline scroll clear of the overscan margins.
        if collectionView.contentInset != overscanInsets {
            collectionView.contentInset = overscanInsets
        }
        // The timeline's scale comes from the grid's width inside the safe area (about two hours across).
        let viewportWidth = visibleGridSize.width - layout.leadingInset
        guard viewportWidth > 0, viewportWidth != lastViewportWidth else { return }
        lastViewportWidth = viewportWidth
        model.updateLayout(viewportWidth: viewportWidth,
                           channelColumnWidth: metrics.channelColumnWidth,
                           pointsPerMinute: metrics.pointsPerMinute(viewportWidth: viewportWidth))
        applyTimeline()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        scrollToSelectedChannel(animated: false)

        DispatchQueue.main.async { [weak self] in
            self?.applySelectedChannelFocus()
        }
    }

    //MARK: - Private API - Model and data

    private let screenName = ScreenName.guide
    private let metrics = GuideMetrics.tv

    /// The time ruler's left edge, fixed when the guide opens.  Only programs that ended before it are deleted.
    private let guideStart: Date
    private let model: GuideModel
    private let programStore = GuideProgramStore()

    @Injected(\.swiftDataController)
    private var swiftDataController: BaseSwiftDataController

    @Injected(\.sharedAppState)
    private var appState: AppStateProvider

    /// The rows the collection view shows.  A copy of the bundle map's channel IDs, updated only with a reload, so the
    /// data source always agrees with the collection view.
    private var channelIds: [ChannelId] = []
    private var rowByChannelId: [ChannelId: Int] = [:]

    /// True once the guide data's end has been read, so the timeline has its full range and rows can load.
    private var isTimelineReady = false
    private var lastViewportWidth: CGFloat = 0
    private var reloadRowsTask: Task<Void, Never>?
    private var heroTask: Task<Void, Never>?

    /// The row whose focused block Jump to Now scrolled away; focus moves to what's on now in that row.
    private var jumpToNowFocusRow: Int?

    /// The trimmed Hold Select preview while its menu is open (see contextMenuPreview(at:)).
    private var activeContextMenuPreview: UITargetedPreview?

    private var targetChannelId: ChannelId? {
        return swiftDataController.selectedChannel?.id ?? channelIds.first
    }

    private func startTasks() {
        Task { [weak self] in
            guard let self else { return }
            swiftDataController.deletePastChannelPrograms(endingBefore: guideStart)
            await model.loadLatestProgramEnd()
            isTimelineReady = true
            applyTimeline()
        }
        Task { [model] in
            await model.selectPlayingChannel()
        }
        Task { [weak self] in
            // Keep the clock, now line and progress bars current: tick at the top of every minute.
            while not(Task.isCancelled) {
                guard let model = self?.model else { return }
                model.tick()
                let seconds = 60 - Calendar.current.component(.second, from: .now)
                try? await Task.sleep(for: .seconds(seconds))
            }
        }
    }

    /// Takes a new copy of the bundle's channels and reloads the grid.
    private func reloadRows() {
        channelIds = swiftDataController.channelBundleMap.channelIds
        rowByChannelId = Dictionary(channelIds.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: { first, _ in first })
        collectionView.reloadData()
        // Lay out now, so a program list arriving next starts from the reloaded item counts.
        collectionView.layoutIfNeeded()
    }

    /// Passes the timeline to the layout.  Once the guide data's end is known, a new range drops the loaded programs
    /// and rows load again for it.
    private func applyTimeline() {
        let timeline = model.timeline
        layout.timeline = timeline
        guard isTimelineReady, programStore.range != timeline.range else { return }
        programStore.reset(range: timeline.range)
        reloadRows()
    }

    /// A row's programs arrived: insert its blocks.
    private func apply(_ programs: [ProgramSlot], for channelId: ChannelId) {
        guard let row = rowByChannelId[channelId], row < collectionView.numberOfSections else {
            programStore.setPrograms(programs, for: channelId)
            return
        }
        let oldCount = collectionView.numberOfItems(inSection: row)
        UIView.performWithoutAnimation {
            collectionView.performBatchUpdates {
                programStore.setPrograms(programs, for: channelId)
                let newCount = itemCount(inRow: row)
                if oldCount > 1 {
                    collectionView.deleteItems(at: (1..<oldCount).map { IndexPath(item: $0, section: row) })
                }
                if newCount > 1 {
                    collectionView.insertItems(at: (1..<newCount).map { IndexPath(item: $0, section: row) })
                }
            }
        }
        // A focused channel cell's hero shows what's on now, which wasn't known until now.
        if let focusedIndexPath, focusedIndexPath == IndexPath(item: 0, section: row) {
            updateHero(for: focusedIndexPath)
        }
    }

    /// Items in a row: the channel cell, then its blocks (one "No guide information" block for an empty list).
    private func itemCount(inRow row: Int) -> Int {
        guard channelIds.indices.contains(row), let programs = programStore.programs(for: channelIds[row]) else { return 1 }
        return 1 + max(programs.count, 1)
    }

    /// What an index path shows.
    private enum GridItem {
        case channel(ChannelId)
        case program(ProgramSlot)
        case noGuide(ChannelId)
    }

    private func gridItem(at indexPath: IndexPath) -> GridItem? {
        guard channelIds.indices.contains(indexPath.section) else { return nil }
        let channelId = channelIds[indexPath.section]
        if indexPath.item == 0 {
            return .channel(channelId)
        }
        guard let programs = programStore.programs(for: channelId) else { return nil }
        if programs.isEmpty {
            return .noGuide(channelId)
        }
        let index = indexPath.item - 1
        return programs.indices.contains(index) ? .program(programs[index]) : nil
    }

    //MARK: - Private API - Views

    private lazy var layout: GuideGridLayout = {
        let layout = GuideGridLayout(leadingInset: 24)
        layout.metrics = metrics
        layout.now = model.now
        layout.dataSource = self
        layout.register(GuideGridNowLineView.self, forDecorationViewOfKind: GuideGridElementKind.nowLine)
        layout.register(GuideGridColumnBackgroundView.self, forDecorationViewOfKind: GuideGridElementKind.columnBackground)
        layout.register(GuideGridPlayingRowView.self, forDecorationViewOfKind: GuideGridElementKind.playingRow)
        return layout
    }()

    private lazy var collectionView: UICollectionView = {
        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.clipsToBounds = true
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.showsVerticalScrollIndicator = false
        collectionView.showsHorizontalScrollIndicator = false
        // Focus coming back into the guide goes to the playing channel (see didUpdateFocus), not the last cell.
        collectionView.remembersLastFocusedIndexPath = false
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(GuideGridChannelCell.self, forCellWithReuseIdentifier: GuideGridChannelCell.reuseIdentifier)
        collectionView.register(GuideGridProgramCell.self, forCellWithReuseIdentifier: GuideGridProgramCell.reuseIdentifier)
        collectionView.register(GuideGridRulerView.self,
                                forSupplementaryViewOfKind: GuideGridElementKind.ruler,
                                withReuseIdentifier: GuideGridRulerView.reuseIdentifier)
        collectionView.register(GuideGridCornerView.self,
                                forSupplementaryViewOfKind: GuideGridElementKind.corner,
                                withReuseIdentifier: GuideGridCornerView.reuseIdentifier)
        return collectionView
    }()

    private lazy var heroHostingController: UIHostingController<GuideTVHeroView> = {
        let hostingController = UIHostingController(rootView: GuideTVHeroView(metrics: metrics, model: model))
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostingController.view.backgroundColor = .clear
        return hostingController
    }()

    private func setupHero() {
        addChild(heroHostingController)
        view.addSubview(heroHostingController.view)
        heroHostingController.didMove(toParent: self)
        let safeArea = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            heroHostingController.view.topAnchor.constraint(equalTo: safeArea.topAnchor),
            heroHostingController.view.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor),
            // Out to the screen edge like the grid below, so its divider meets the ruler; the hero keeps its content
            // inside the safe area.
            heroHostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            heroHostingController.view.heightAnchor.constraint(equalToConstant: metrics.heroHeight),
        ])
    }

    private func setupCollectionView() {
        view.addSubview(collectionView)
        let safeArea = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: heroHostingController.view.bottomAnchor),
            // The channel column lines up with the hero; the inset before it is room for the focus lift.
            collectionView.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor, constant: -layout.leadingInset),
            // Out to the screen's right and bottom edges; `overscanInsets` keeps focused items inside the safe area.
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    /// The part of the grid under the screen's right and bottom safe-area margins.  The grid draws there, but
    /// scrolling treats it as off screen: the timeline's scale fits the rest, and focus scrolling keeps the focused
    /// item, and the last row and column, clear of it.
    private var overscanInsets: UIEdgeInsets {
        UIEdgeInsets(top: 0, left: 0, bottom: view.safeAreaInsets.bottom, right: view.safeAreaInsets.right)
    }

    /// The grid's size without the overscan margins.
    private var visibleGridSize: CGSize {
        let insets = overscanInsets
        return CGSize(width: collectionView.bounds.width - insets.right,
                      height: collectionView.bounds.height - insets.bottom)
    }

    /// The largest scroll offsets: the content's far edges just inside the overscan margins.
    private var maxContentOffset: CGPoint {
        let contentSize = layout.collectionViewContentSize
        let visible = visibleGridSize
        return CGPoint(x: max(contentSize.width - visible.width, 0), y: max(contentSize.height - visible.height, 0))
    }


    //MARK: - Private API - Empty states

    private lazy var noFavoriteChannelsHostingController: UIHostingController<NoChannelsFavorites> = {
        let noFavoriteChannelsView = NoChannelsFavorites()
        let _hostingVC = UIHostingController(rootView: noFavoriteChannelsView)
        _hostingVC.view.translatesAutoresizingMaskIntoConstraints = false
        return _hostingVC
    }()

    private lazy var noChannelsHostingController: UIHostingController<NoChannelsInChannelBundle> = {
        let noChannelsView = NoChannelsInChannelBundle()
        let _hostingVC = UIHostingController(rootView: noChannelsView)
        _hostingVC.view.translatesAutoresizingMaskIntoConstraints = false
        return _hostingVC
    }()

    /// The category is set on the view each time it's shown.
    private lazy var noCategoryChannelsHostingController: UIHostingController<NoChannelsForCategory> = {
        let _hostingVC = UIHostingController(rootView: NoChannelsForCategory(category: .news))
        _hostingVC.view.translatesAutoresizingMaskIntoConstraints = false
        return _hostingVC
    }()

    private var hasChannels: Bool { not(channelIds.isEmpty) }

    /// Shows the one empty state that fits, over the whole guide (an empty guide has nothing for the hero), or none.
    /// The guide filters are mutually exclusive, so at most one applies.
    private func updateEmptyState() {
        let category = swiftDataController.guideCategory
        let showFavoritesOnly = swiftDataController.showFavoritesOnly

        if not(hasChannels), let category {
            noCategoryChannelsHostingController.rootView = NoChannelsForCategory(category: category)
            show(noCategoryChannelsHostingController)
        } else {
            hide(noCategoryChannelsHostingController)
        }

        if not(hasChannels) && category == nil && showFavoritesOnly {
            show(noFavoriteChannelsHostingController)
        } else {
            hide(noFavoriteChannelsHostingController)
        }

        if not(hasChannels) && category == nil && not(showFavoritesOnly) {
            show(noChannelsHostingController)
        } else {
            hide(noChannelsHostingController)
        }
    }

    /// Shows an empty state over the whole guide.
    private func show(_ hostingController: UIViewController) {
        guard hostingController.parent == nil else { return }
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        NSLayoutConstraint.activate([
            hostingController.view.topAnchor.constraint(equalTo: view.topAnchor),
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func hide(_ hostingController: UIViewController) {
        guard hostingController.parent != nil else { return }
        hostingController.willMove(toParent: nil)
        hostingController.view.removeFromSuperview()
        hostingController.removeFromParent()
    }

    //MARK: - Private API - Observation

    /// What the guide watches for changes.
    private enum Tracked: CaseIterable {
        /// The bundle's channels (a bundle edit, Favorites only, a favorite removed with Favorites only on, a category
        /// picked, or programs changing while a category is set).
        case channels
        /// The timeline's scale or range.
        case timeline
        /// The minute tick.
        case now
        /// What the hero shows (the selected outline).
        case heroSelection
        /// Favorites and the playing channel (star badges, the playing row).
        case channelState
        case jumpToNow
        /// The program details carousel closing (focus goes back to its block).
        case carousel
    }

    /// Calls `didChange(_:)` each time something `tracked` reads changes.
    private func track(_ tracked: Tracked) {
        withObservationTracking {
            read(tracked)
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.track(tracked)
                self?.didChange(tracked)
            }
        }
    }

    /// Reads the properties `tracked` depends on (registering them with observation tracking).
    private func read(_ tracked: Tracked) {
        switch tracked {
            case .channels:
                _ = swiftDataController.channelBundleMap.map
                // Also the category, so the empty state names the new one even when the (empty) map doesn't change.
                _ = swiftDataController.guideCategory
            case .timeline:
                _ = model.timeline
            case .now:
                _ = model.now
            case .heroSelection:
                _ = model.heroSelection
            case .channelState:
                _ = model.favoritesRevision
                _ = swiftDataController.selectedChannel
            case .jumpToNow:
                _ = model.jumpToNowRequest
            case .carousel:
                _ = appState.showProgramDetailCarousel
        }
    }

    private func didChange(_ tracked: Tracked) {
        switch tracked {
            case .channels:
                reloadRowsTask?.cancel()
                reloadRowsTask = Task { @MainActor [weak self] in
                    // Debounce the observation.
                    try? await Task.sleep(nanoseconds: codeDebounceNanoseconds)
                    guard let self, not(Task.isCancelled) else { return }
                    noteIfFocusedRowIsRemoved()
                    reloadRows()
                    if not(focusAfterBundleRemoval()) {
                        scrollToSelectedChannel()
                    }
                    updateEmptyState()
                    logDebug("Reload guide - row count \(channelIds.count)")
                }
            case .timeline:
                applyTimeline()
            case .now:
                layout.now = model.now
                refreshVisibleViews()
            case .heroSelection:
                refreshVisibleViews()
            case .channelState:
                layout.invalidateLayout()
                refreshVisibleViews()
            case .jumpToNow:
                jumpToNow()
            case .carousel:
                if appState.showProgramDetailCarousel == nil, case .program = focusTarget {
                    restoreFocus()
                }
        }
    }

    /// Reconfigures what's on screen (time, favorites, playing channel, hero outline) without a reload.
    private func refreshVisibleViews() {
        for indexPath in collectionView.indexPathsForVisibleItems {
            if let cell = collectionView.cellForItem(at: indexPath) {
                configure(cell, at: indexPath)
            }
        }
        for case let ruler as GuideGridRulerView in collectionView.visibleSupplementaryViews(ofKind: GuideGridElementKind.ruler) {
            configure(ruler)
        }
        for case let corner as GuideGridCornerView in collectionView.visibleSupplementaryViews(ofKind: GuideGridElementKind.corner) {
            configure(corner)
        }
    }

    //MARK: - Private API - Configuring views

    private func configure(_ cell: UICollectionViewCell, at indexPath: IndexPath) {
        let selection = model.heroSelection
        switch gridItem(at: indexPath) {
            case .channel(let channelId):
                guard let cell = cell as? GuideGridChannelCell else { return }
                cell.configure(channelId: channelId,
                               channel: swiftDataController.channel(for: channelId),
                               isFavorite: model.isFavorite(channelId),
                               isPlaying: swiftDataController.selectedChannel?.id == channelId,
                               metrics: metrics)
            case .program(let program):
                guard let cell = cell as? GuideGridProgramCell else { return }
                cell.configure(program: program,
                               origin: model.timeline.origin,
                               now: model.now,
                               isSelected: selection?.program?.id == program.id,
                               metrics: metrics)
            case .noGuide(let channelId):
                guard let cell = cell as? GuideGridProgramCell else { return }
                cell.configureNoGuide(channel: swiftDataController.channel(for: channelId),
                                      isSelected: selection?.channelId == channelId && selection?.program == nil,
                                      metrics: metrics)
            case nil:
                break
        }
    }

    private func configure(_ ruler: GuideGridRulerView) {
        ruler.configure(timeline: model.timeline, now: model.now, metrics: metrics, timelineMinX: layout.timelineMinX)
    }

    private func configure(_ corner: GuideGridCornerView) {
        corner.configure(now: model.now, metrics: metrics, leadingInset: layout.leadingInset)
    }

    //MARK: - Private API - Actions

    /// Tunes to the channel and closes the menu.  Popcorn not included.
    private func watch(_ channelId: ChannelId) {
        // GuideModel.watch closes the menu first, then changes channel.  Changing channel can swap the player view
        // (VLC <-> AVPlayer) right away, and a menu change made straight after that was sometimes never drawn (B10).
        model.watch(swiftDataController.channel(for: channelId))
    }

    /// Scrolls the timeline back to its start (the current half hour).  A focused block would scroll away, so focus
    /// moves to what's on now in its row once the scroll ends.
    private func jumpToNow() {
        if let focusedIndexPath {
            if focusedIndexPath.item > 0 {
                jumpToNowFocusRow = focusedIndexPath.section
            }
        } else {
            // From the Hold Select menu, focus is still in the menu: use the block it was opened from.
            switch focusTarget {
                case .program(let channelId, _), .noGuide(let channelId):
                    jumpToNowFocusRow = rowByChannelId[channelId]
                default:
                    break
            }
        }
        let offset = CGPoint(x: 0, y: collectionView.contentOffset.y)
        if offset == collectionView.contentOffset {
            focusAfterJumpToNow()
        } else {
            collectionView.setContentOffset(offset, animated: true)
        }
    }

    /// After Jump to Now's scroll: focuses what's on now in the row that had focus (or its "No guide information"
    /// block).  Does nothing if Jump to Now didn't scroll a focused block away.
    private func focusAfterJumpToNow() {
        guard let row = jumpToNowFocusRow else { return }
        jumpToNowFocusRow = nil
        guard channelIds.indices.contains(row) else { return }
        var item = 0
        if let programs = programStore.programs(for: channelIds[row]) {
            if programs.isEmpty {
                item = 1
            } else if let index = programs.firstIndex(where: { $0.endTime > model.timeline.origin }) {
                item = index + 1
            }
        }
        collectionView.layoutIfNeeded()
        let indexPath = IndexPath(item: item, section: row)
        if collectionView.cellForItem(at: indexPath) != nil, let target = focusTarget(for: indexPath) {
            requestFocus(target)
        }
    }

    /// Shows the focused item in the hero, after a short pause so moving quickly through the grid doesn't load
    /// every program's artwork on the way.
    private func showInHero(_ indexPath: IndexPath) {
        heroTask?.cancel()
        heroTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            guard let self, not(Task.isCancelled) else { return }
            updateHero(for: indexPath)
        }
    }

    /// A channel cell shows what's on now, a block shows its program, and "No guide information" shows the channel.
    private func updateHero(for indexPath: IndexPath) {
        switch gridItem(at: indexPath) {
            case .channel(let channelId):
                let now = model.now
                let current = programStore.programs(for: channelId)?.first { $0.isAiring(at: now) }
                model.selectChannel(channelId, program: current)
            case .program(let program):
                model.select(program)
            case .noGuide(let channelId):
                model.selectNoGuide(channelId: channelId)
            case nil:
                break
        }
    }

    //MARK: - Private API - Scrolling

    /// Scrolls the playing channel's row to about the middle (snapped to a whole row).
    private func scrollToSelectedChannel(animated: Bool = true) {
        guard let channelId = targetChannelId, let row = rowByChannelId[channelId] else { return }
        collectionView.layoutIfNeeded()
        let y = GuideSnap.offsetCentering(row: row,
                                          metrics: metrics,
                                          containerHeight: visibleGridSize.height,
                                          maxOffsetY: maxContentOffset.y)
        collectionView.setContentOffset(CGPoint(x: collectionView.contentOffset.x, y: y), animated: animated)
        collectionView.layoutIfNeeded()
    }

    /// Where a focus move scrolls to: just enough to show the focused item, on half-hour marks and whole rows.
    ///
    /// - Vertical: a row going under the ruler becomes the top row; a row going off the bottom becomes the last row.
    /// - Horizontal (program blocks): when less than half the screen's timeline (or the whole block, if shorter) is in
    ///   view, the block is brought in: its start when it starts off the left, else its end (keeping its start in view).
    private func focusScrollTarget(for indexPath: IndexPath, from offset: CGPoint) -> CGPoint {
        // The grid's visible part, without the overscan margins.
        let bounds = visibleGridSize
        let maxX = maxContentOffset.x
        let maxY = maxContentOffset.y
        let stride = layout.rowStride
        var target = offset

        // Vertical.
        let rowTop = layout.rowTop(indexPath.section)
        let rowsTop = target.y + layout.headerHeight + metrics.rowGap
        if rowTop < rowsTop {
            target.y = CGFloat(indexPath.section) * stride
        } else if rowTop + metrics.rowHeight + metrics.rowGap > target.y + bounds.height {
            target.y = ceil((rowTop + metrics.rowHeight + metrics.rowGap - bounds.height) / stride) * stride
        }
        target.y = GuideSnap.snap(min(max(target.y, 0), maxY), step: stride, max: maxY)

        // Horizontal.
        if case .program(let program) = gridItem(at: indexPath) {
            let step = layout.halfHourWidth
            let frame = layout.naturalFrame(of: program, row: indexPath.section)
            let start = max(frame.minX - layout.timelineMinX, 0)
            let end = frame.maxX - layout.timelineMinX
            let visibleWidth = bounds.width - layout.timelineMinX
            let overlap = min(end, target.x + visibleWidth) - max(start, target.x)
            if overlap < min(end - start, visibleWidth / 2) {
                if start < target.x {
                    target.x = floor(start / step) * step
                } else {
                    target.x = min(ceil((end - visibleWidth) / step) * step, floor(start / step) * step)
                }
                target.x = GuideSnap.snap(min(max(target.x, 0), maxX), step: step, max: maxX)
            }
        }
        return target
    }

    //MARK: - Private API - Focus

    /// What focus should go to.  An identifier, not a cell: cells are reused, so after a reload (for example when the
    /// timeline's range arrives) a stored cell can be showing a different row.  The view is looked up when needed.
    private enum FocusTarget: Equatable {
        /// The playing channel's cell (or the first row's, with nothing playing).
        case selectedChannel
        /// A row's channel cell.
        case channel(ChannelId)
        /// A program block, for example the one the program details carousel was opened from.
        case program(channelId: ChannelId, programId: ChannelProgramId)
        /// A row's "No guide information" block.
        case noGuide(ChannelId)
        /// The "Turn Off Favorites Only" button in the no favorites view.
        case noFavoritesButton
    }

    /// Starts on the selected channel, so focus entering the guide goes straight there.
    private var focusTarget: FocusTarget = .selectedChannel

    /// True for a moment after the program carousel or a Hold Select menu closes, while focus goes back to the item
    /// it was opened from (`focusTarget`).
    private var isRestoringFocus = false

    /// True from a reload that removed the focused row until didUpdateFocus moves focus off its old cell.
    private var isFocusedRowRemoved = false

    /// An Up/Down move's block in a row that was off screen.  Focused once the scroll that brings the row in ends.
    private var pendingVerticalFocus: FocusTarget?

    /// The focused grid item, if focus is on a cell.
    private var focusedIndexPath: IndexPath? {
        guard let focusedView = UIFocusSystem.focusSystem(for: view)?.focusedItem as? UIView,
              let cell = gridCell(containing: focusedView) else { return nil }
        return collectionView.indexPath(for: cell)
    }

    /// The view currently showing `target`, if it's on screen.  `cellForItem(at:)` only returns visible cells, and
    /// returns whichever cell shows that index path right now.
    private func view(for target: FocusTarget) -> UIView? {
        switch target {
            case .selectedChannel:
                guard let channelId = targetChannelId else { return nil }
                return view(for: .channel(channelId))
            case .channel(let channelId):
                guard let row = rowByChannelId[channelId] else { return nil }
                return collectionView.cellForItem(at: IndexPath(item: 0, section: row))
            case .program(let channelId, let programId):
                guard let row = rowByChannelId[channelId],
                      let index = programStore.programs(for: channelId)?.firstIndex(where: { $0.id == programId }) else { return nil }
                return collectionView.cellForItem(at: IndexPath(item: index + 1, section: row))
            case .noGuide(let channelId):
                guard let row = rowByChannelId[channelId] else { return nil }
                return collectionView.cellForItem(at: IndexPath(item: 1, section: row))
            case .noFavoritesButton:
                return noFavoriteChannelsHostingController.parent != nil ? noFavoriteChannelsHostingController.view : nil
        }
    }

    /// The focus target for what an index path shows.
    private func focusTarget(for indexPath: IndexPath) -> FocusTarget? {
        switch gridItem(at: indexPath) {
            case .channel(let channelId):
                return .channel(channelId)
            case .program(let program):
                return .program(channelId: program.channelId, programId: program.id)
            case .noGuide(let channelId):
                return .noGuide(channelId)
            case nil:
                return nil
        }
    }

    private func applySelectedChannelFocus() {
        requestFocus(.selectedChannel)
    }

    /// Politely asks the focus engine to move to `target`.  Then asks again, less politely (see below).
    private func requestFocus(_ target: FocusTarget) {
        // Set the target FIRST so preferredFocusEnvironments returns it.  Set even when its cell isn't on screen yet,
        // so a later focus update (the delayed one below, or focus entering the guide) still finds it.
        focusTarget = target
        guard let view = view(for: target) else {
            logError("No visible view for focus target \(target)")
            return
        }
        guard view.canBecomeFocused else {
            logError("View is not focusable: \(type(of: view))")
            return
        }

        // Verify the view is still in the view hierarchy
        guard view.window != nil else {
            logError("View is not in window hierarchy: \(type(of: view))")
            return
        }

        logDebug("Requesting focus on: \(type(of: view))")
        updateFocusIfNeeded()
        setNeedsFocusUpdate()

        // Calling a 2nd time after a delay because the Focus engine is a real pain in the ass.  Yes this is a hack to get around an Apple Framework bug.
        // preferredFocusEnvironments looks the target's view up again, so a reload in between can't redirect this.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            // Request focus update on the view controller which triggers call to preferredFocusEnvironments
            self.updateFocusIfNeeded()
            self.setNeedsFocusUpdate()
        }
    }

    /// Moves focus to `target` right away.  Unlike requestFocus(_:), there's no delayed second try: during navigation
    /// the user may have moved on by then, and it would pull focus back.
    private func moveFocus(to target: FocusTarget) {
        focusTarget = target
        setNeedsFocusUpdate()
        updateFocusIfNeeded()
    }

    // Dev Note: - Up and Down from a program block
    // The focus engine picks the block in the next row that lines up best with the whole focused block.  A wide block
    // ("No guide information", a long movie) reaches far past the screen's right edge, so it often picked a block
    // near that far end.  Instead, Up/Down goes to the block airing at the time where the focused block's visible part
    // begins: from a wide or cut-off block that's the leftmost visible block, from a narrow block it's the block under
    // its start.  collectionView(_:shouldUpdateFocusIn:) cancels the engine's choice when it differs and moves focus
    // there.  A row that's off screen is scrolled in first.  Moves to or from the channel column keep the default.

    /// The block Up/Down from the block at `from` should land on in `row`.  `nil` while the row's programs load.
    private func verticalFocusIndexPath(from: IndexPath, toRow row: Int) -> IndexPath? {
        guard let timeline = layout.timeline,
              let frame = collectionView.layoutAttributesForItem(at: from)?.frame,
              channelIds.indices.contains(row),
              let programs = programStore.programs(for: channelIds[row]) else { return nil }
        guard not(programs.isEmpty) else {
            return IndexPath(item: 1, section: row)   // "No guide information"
        }
        // Where the focused block's visible part begins: its start, or the channel column's edge if it runs under it.
        let visibleMinX = max(collectionView.contentOffset.x, 0) + layout.timelineMinX + metrics.blockInset
        let anchor = timeline.date(forX: max(frame.minX, visibleMinX) - layout.timelineMinX)
        // The block airing then (programs are sorted and don't overlap), else the next one, else the row's last.
        let index = programs.firstIndex(where: { $0.endTime > anchor }) ?? programs.count - 1
        return IndexPath(item: index + 1, section: row)
    }

    /// After the scroll that brought an Up/Down move's row on screen: focuses the block it chose.
    private func focusAfterVerticalScroll() {
        guard let target = pendingVerticalFocus else { return }
        pendingVerticalFocus = nil
        collectionView.layoutIfNeeded()
        if view(for: target) != nil {
            moveFocus(to: target)
        }
    }

    /// Sends focus back to `focusTarget` after something covering the guide closes (the program carousel, a Hold
    /// Select menu).  Focus comes back into the guide with no heading and lands by geometry (usually the top-left
    /// channel cell); `isRestoringFocus` keeps didUpdateFocus from redirecting it to the selected channel.
    private func restoreFocus() {
        isRestoringFocus = true
        requestFocus(focusTarget)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.isRestoringFocus = false
        }
    }

    //MARK: - Private API - Remove from Bundle

    // Dev Note: - Remove from Bundle
    // The Hold Select menu's Remove from Bundle asks first, with an alert shown once the menu has closed (the action
    // can run before or after that, so both paths go through presentRemovalPromptIfNeeded()).  Cancel restores focus
    // to the pressed item, like closing the menu.  Remove moves focus to the next row's channel cell (the row above,
    // if it was the last row) while the removed row is still there, then removes the channel.  When the debounced
    // reload drops the row, didChange(.channels) scrolls that channel into view and focuses its new cell, instead of
    // scrolling to the playing channel.

    /// What the Remove from Bundle confirmation is about.
    private struct RemovalPrompt {
        let channelId: ChannelId
        let channelTitle: String?
        let bundleName: String?
    }

    /// True from building a Hold Select menu until it has closed.
    private var isContextMenuOpen = false

    /// Remove from Bundle was picked; shown once the menu has closed.
    private var pendingRemovalPrompt: RemovalPrompt?

    /// After a confirmed removal: the channel removed, and the channel that gets focus once its row is gone.
    private var pendingRemovalFocus: (removed: ChannelId, next: ChannelId)?

    private func requestRemovalPrompt(_ prompt: RemovalPrompt) {
        pendingRemovalPrompt = prompt
        if not(isContextMenuOpen) {
            presentRemovalPromptIfNeeded()
        }
    }

    private func presentRemovalPromptIfNeeded() {
        guard let prompt = pendingRemovalPrompt else { return }
        pendingRemovalPrompt = nil
        let alert = UIAlertController(title: GuideMenuItem.removeConfirmationTitle(channelTitle: prompt.channelTitle, bundleName: prompt.bundleName),
                                      message: GuideMenuItem.removeConfirmationMessage,
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: GuideMenuItem.removeConfirmationButton, style: .destructive) { [weak self] _ in
            self?.confirmRemoval(of: prompt.channelId)
        })
        let cancel = UIAlertAction(title: "Cancel", style: .cancel) { [weak self] _ in
            self?.restoreFocus()
        }
        alert.addAction(cancel)
        // Focus starts on Cancel, so a stray click doesn't remove the channel.
        alert.preferredAction = cancel
        present(alert, animated: true)
    }

    /// Focus goes to the neighboring channel now (its row is still there), then the channel is removed.
    private func confirmRemoval(of channelId: ChannelId) {
        let next = neighborChannelId(of: channelId)
        if let next {
            focusTarget = .channel(next)
        }
        restoreFocus()
        guard model.removeFromBundle(channelId) else { return }
        if let next {
            pendingRemovalFocus = (removed: channelId, next: next)
        }
    }

    /// The channel in the row below `channelId`'s, or above it for the last row.  `nil` when it's the only row.
    private func neighborChannelId(of channelId: ChannelId) -> ChannelId? {
        guard let row = rowByChannelId[channelId] else { return nil }
        if channelIds.indices.contains(row + 1) {
            return channelIds[row + 1]
        }
        return channelIds.indices.contains(row - 1) ? channelIds[row - 1] : nil
    }

    /// After the reload that dropped a removed channel's row: brings the neighboring channel into view and focuses it.
    /// - Returns: `true` when it handled focus (so the reload doesn't scroll to the playing channel).
    private func focusAfterBundleRemoval() -> Bool {
        guard let pending = pendingRemovalFocus, rowByChannelId[pending.removed] == nil else { return false }
        pendingRemovalFocus = nil
        guard let row = rowByChannelId[pending.next] else { return false }
        let offset = focusScrollTarget(for: IndexPath(item: 0, section: row), from: collectionView.contentOffset)
        collectionView.setContentOffset(offset, animated: false)
        collectionView.layoutIfNeeded()
        requestFocus(.channel(pending.next))
        return true
    }

    /// The grid cell containing `view` (or `view` itself).
    private func gridCell(containing view: UIView) -> UICollectionViewCell? {
        var current: UIView? = view
        while let candidate = current {
            if let cell = candidate as? UICollectionViewCell, cell.superview === collectionView {
                return cell
            }
            current = candidate.superview
        }
        return nil
    }
}

//MARK: - tvOS UIFocusEnvironment

extension GuideViewController {

    override var preferredFocusEnvironments: [any UIFocusEnvironment] {
        var environments: [UIFocusEnvironment] = [UIFocusEnvironment]()
        let targetView = view(for: focusTarget)
        targetView.map { environments.append($0) }
        environments.append(self.collectionView)
        return environments
    }

    /// For GuideRootView: this controller's preferred environments while a restore is under way, otherwise `nil`.
    fileprivate var restoringFocusEnvironments: [any UIFocusEnvironment]? {
        return isRestoringFocus ? preferredFocusEnvironments : nil
    }

    // Dev Note: - Focused row removed by reloadData (B6)
    // On tvOS, `reloadData()` doesn't recycle the cell holding focus.  When that cell's row is gone (for example
    // unfavoriting a channel with Favorites only on), the old cell stays on screen, drawn over the cell that now shows
    // that row, until focus leaves it.
    // Before the reload, noteIfFocusedRowIsRemoved() records that the focused row is going away.  The focus update that
    // follows the reload reaches didUpdateFocus, which calls focusAfterRowRemoval(removedCell:) to move focus off the
    // old cell, which lets the grid drop it.

    /// Records whether the reload about to happen removes the row that has focus.
    private func noteIfFocusedRowIsRemoved() {
        guard let indexPath = focusedIndexPath, channelIds.indices.contains(indexPath.section) else {
            isFocusedRowRemoved = false
            return
        }
        let channelId = channelIds[indexPath.section]
        isFocusedRowRemoved = not(swiftDataController.channelBundleMap.channelIds.contains(channelId))
    }

    /// Focus goes to the channel cell of the row that moved into the removed row's place (the nearest visible row).
    /// With no rows left, it goes to the button in the no favorites view.
    private func focusAfterRowRemoval(removedCell: UICollectionViewCell?) {
        collectionView.layoutIfNeeded()
        let candidates = collectionView.visibleCells
            .compactMap { $0 as? GuideGridChannelCell }
            .filter { $0 !== removedCell }
        let removedY = removedCell?.frame.minY ?? 0
        if let replacement = candidates.min(by: { abs($0.frame.minY - removedY) < abs($1.frame.minY - removedY) }),
           let indexPath = collectionView.indexPath(for: replacement),
           let target = focusTarget(for: indexPath) {
            requestFocus(target)
        } else if noFavoriteChannelsHostingController.parent != nil {
            // The hosting view itself can't take focus, so requestFocus(_:) won't do.  As a preferred environment,
            // the focus system finds its only focusable view, the "Turn Off Favorites Only" button.
            focusTarget = .noFavoritesButton
            setNeedsFocusUpdate()
            updateFocusIfNeeded()
        }
    }

    /// True when the view is inside a grid cell the collection view no longer shows.
    private func isInRemovedRow(_ view: UIView) -> Bool {
        var current: UIView? = view
        while let candidate = current {
            if let cell = candidate as? UICollectionViewCell {
                return not(collectionView.visibleCells.contains(cell))
            }
            current = candidate.superview
        }
        return false
    }

    override func shouldUpdateFocus(in context: UIFocusUpdateContext) -> Bool {
        return (appState.showProgramDetailCarousel == nil)
    }

    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)

        // A reload removed the focused row: the first focus update after it moves focus off the old cell
        // (see the "Focused row removed by reloadData" Dev Note).
        if isFocusedRowRemoved {
            let removedRowView = [context.nextFocusedView, context.previouslyFocusedView]
                .compactMap { $0 }
                .first { isInRemovedRow($0) }
            if let removedRowView {
                isFocusedRowRemoved = false
                var removedCell: UICollectionViewCell?
                var current: UIView? = removedRowView
                while let candidate = current, removedCell == nil {
                    removedCell = candidate as? UICollectionViewCell
                    current = candidate.superview
                }
                DispatchQueue.main.async { [weak self] in
                    self?.focusAfterRowRemoval(removedCell: removedCell)
                }
                return
            }
        }

        // Only care about focus entering the guide from outside it.
        guard let nextView = context.nextFocusedView, nextView.isDescendant(of: view) else { return }
        if let previousView = context.previouslyFocusedView, previousView.isDescendant(of: view) { return }

        // When the menu sidebar closes, focus comes back with no heading (or .right) and lands by geometry,
        // usually on a top-left channel cell.  Redirect it to the selected channel.
        // Moving down from the Favorites button keeps the default behavior.
        guard context.focusHeading == .right || context.focusHeading.isEmpty else { return }
        // Focus returning to its own target (for example the program cell after the carousel closes) is already right.
        if let targetView = view(for: focusTarget), nextView === targetView || nextView.isDescendant(of: targetView) { return }
        let isRestoring = isRestoringFocus

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            // After the carousel or a Hold Select menu closes, focus belongs on the item it was opened from.
            // The restore request alone doesn't always land there, so redirect to it.
            if isRestoring {
                if let targetView = self.view(for: self.focusTarget), targetView.window != nil, not(targetView.isFocused) {
                    self.requestFocus(self.focusTarget)
                }
                return
            }
            // The selected row may be scrolled off screen (for example after going up to the menu pill), and cells
            // are reused, so scroll it into view first and use its current cell.
            if not(self.isSelectedChannelVisible) {
                self.scrollToSelectedChannel(animated: false)
            }
            guard let target = self.view(for: .selectedChannel), not(target.isFocused) else { return }
            self.requestFocus(.selectedChannel)
        }
    }

    private var isSelectedChannelVisible: Bool {
        guard let channelId = targetChannelId, let row = rowByChannelId[channelId] else { return false }
        return collectionView.indexPathsForVisibleItems.contains(IndexPath(item: 0, section: row))
    }
}

//MARK: - GuideRootView

/// The guide controller's root view.
///
/// Dev Note: - Focus coming back from a Hold Select menu or the program carousel
/// The guide is hosted in SwiftUI (ChannelsContainer), and when focus comes back into it, SwiftUI hands it to this
/// view, not to the controller.  A plain view has no preferred environments, so the focus engine searched its subviews
/// by position and landed on the top-left channel cell before didUpdateFocus could move it.  While a restore is
/// under way, this view offers the controller's preferred environments (the item the menu or carousel was opened
/// from), so focus lands there first.  Otherwise it keeps the default (see didUpdateFocus for focus entering from
/// the sidebar).
fileprivate final class GuideRootView: UIView {

    weak var controller: GuideViewController?

    override var preferredFocusEnvironments: [any UIFocusEnvironment] {
        return controller?.restoringFocusEnvironments ?? super.preferredFocusEnvironments
    }
}

//MARK: - GuideGridLayoutDataSource

extension GuideViewController: GuideGridLayoutDataSource {

    var rowCount: Int {
        return channelIds.count
    }

    /// The row's programs, or nil while they're still loading.
    func programs(inRow row: Int) -> [ProgramSlot]? {
        guard channelIds.indices.contains(row) else { return nil }
        return programStore.programs(for: channelIds[row])
    }

    var playingRow: Int? {
        return swiftDataController.selectedChannel.flatMap { rowByChannelId[$0.id] }
    }
}

//MARK: - UICollectionViewDataSource

extension GuideViewController: UICollectionViewDataSource {

    func numberOfSections(in collectionView: UICollectionView) -> Int {
        return channelIds.count
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return itemCount(inRow: section)
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell: UICollectionViewCell
        if indexPath.item == 0 {
            cell = collectionView.dequeueReusableCell(withReuseIdentifier: GuideGridChannelCell.reuseIdentifier, for: indexPath)
            // The row is coming on screen: load its programs.
            if channelIds.indices.contains(indexPath.section) {
                programStore.loadIfNeeded(channelIds[indexPath.section])
            }
        } else {
            cell = collectionView.dequeueReusableCell(withReuseIdentifier: GuideGridProgramCell.reuseIdentifier, for: indexPath)
        }
        configure(cell, at: indexPath)
        return cell
    }

    func collectionView(_ collectionView: UICollectionView,
                        viewForSupplementaryElementOfKind kind: String,
                        at indexPath: IndexPath) -> UICollectionReusableView {
        if kind == GuideGridElementKind.corner {
            let corner = collectionView.dequeueReusableSupplementaryView(ofKind: kind,
                                                                         withReuseIdentifier: GuideGridCornerView.reuseIdentifier,
                                                                         for: indexPath)
            if let corner = corner as? GuideGridCornerView {
                configure(corner)
            }
            return corner
        }
        let ruler = collectionView.dequeueReusableSupplementaryView(ofKind: kind,
                                                                    withReuseIdentifier: GuideGridRulerView.reuseIdentifier,
                                                                    for: indexPath)
        if let ruler = ruler as? GuideGridRulerView {
            configure(ruler)
        }
        return ruler
    }
}

//MARK: - UICollectionViewDelegate

extension GuideViewController: UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, canFocusItemAt indexPath: IndexPath) -> Bool {
        return true
    }

    /// Up/Down between program blocks goes to the block where the focused block's visible part begins, not the one
    /// the engine picked (see the "Up and Down from a program block" Dev Note).
    func collectionView(_ collectionView: UICollectionView, shouldUpdateFocusIn context: UICollectionViewFocusUpdateContext) -> Bool {
        guard context.focusHeading == .up || context.focusHeading == .down,
              let from = context.previouslyFocusedIndexPath, from.item > 0,
              let proposed = context.nextFocusedIndexPath, proposed.item > 0, proposed.section != from.section,
              let preferred = verticalFocusIndexPath(from: from, toRow: proposed.section),
              preferred != proposed,
              let target = focusTarget(for: preferred) else { return true }

        if collectionView.cellForItem(at: preferred) != nil {
            // Not during this focus update: start a new one once it's done.
            DispatchQueue.main.async { [weak self] in
                self?.moveFocus(to: target)
            }
            return false
        }

        // The row is off screen: scroll it in, then focus (scrollViewDidEndScrollingAnimation).
        let offset = focusScrollTarget(for: preferred, from: collectionView.contentOffset)
        guard offset != collectionView.contentOffset else { return true }
        pendingVerticalFocus = target
        collectionView.setContentOffset(offset, animated: true)
        return false
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: false)
        switch gridItem(at: indexPath) {
            case .channel(let channelId), .noGuide(let channelId):
                watch(channelId)
            case .program(let program):
                // Focus goes back to this block when the carousel closes.
                focusTarget = .program(channelId: program.channelId, programId: program.id)
                model.showDetails(program)
            case nil:
                break
        }
    }

    func collectionView(_ collectionView: UICollectionView,
                        didUpdateFocusIn context: UICollectionViewFocusUpdateContext,
                        with coordinator: UIFocusAnimationCoordinator) {
        if let indexPath = context.nextFocusedIndexPath {
            showInHero(indexPath)
        }
    }

    /// Hold Select: the same `GuideMenuItem`s as the iOS / macOS context menu.
    func collectionView(_ collectionView: UICollectionView,
                        contextMenuConfigurationForItemsAt indexPaths: [IndexPath],
                        point: CGPoint) -> UIContextMenuConfiguration? {
        guard let indexPath = indexPaths.first, let item = gridItem(at: indexPath) else { return nil }
        let channelId: ChannelId
        var program: ProgramSlot?
        switch item {
            case .channel(let id), .noGuide(let id):
                channelId = id
            case .program(let slot):
                channelId = slot.channelId
                program = slot
        }
        let channel = swiftDataController.channel(for: channelId)
        let isFavorite = model.isFavorite(channelId)
        let canRemove = model.canRemoveFromBundle(channel)
        let channelTitle = channel?.title
        let bundleName = model.selectedBundleName
        // Focus comes back to the pressed item when the menu closes (cancelled or after an action), instead of
        // didUpdateFocus treating it as focus entering the guide and sending it to the selected channel.
        if let target = focusTarget(for: indexPath) {
            focusTarget = target
        }
        isContextMenuOpen = true
        pendingRemovalPrompt = nil

        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            var actions: [UIMenuElement] = [
                Self.action(.watch(channelTitle: channelTitle)) { self?.watch(channelId) },
                Self.action(.favorite(isFavorite: isFavorite)) { self?.model.toggleFavorite(channelId) },
            ]
            if canRemove {
                actions.append(Self.action(.removeFromBundle(bundleName: bundleName)) {
                    self?.requestRemovalPrompt(RemovalPrompt(channelId: channelId, channelTitle: channelTitle, bundleName: bundleName))
                })
            }
            if let program {
                actions.append(Self.action(.programDetails) {
                    guard let self else { return }
                    self.focusTarget = .program(channelId: program.channelId, programId: program.id)
                    self.model.showDetails(program)
                })
            }
            // Inline, so it's set apart like the divider in the iOS / macOS menu.
            actions.append(UIMenu(options: .displayInline, children: [
                Self.action(.jumpToNow) { self?.model.jumpToNow() },
            ]))
            return UIMenu(children: actions)
        }
    }

    /// The menu is closing (cancelled or after an action): focus goes back to the item it was opened from, which
    /// contextMenuConfigurationForItemsAt made the focus target.  The flag is set now, before focus comes back into
    /// the guide, so didUpdateFocus doesn't send it to the selected channel.
    func collectionView(_ collectionView: UICollectionView,
                        willEndContextMenuInteraction configuration: UIContextMenuConfiguration,
                        animator: (any UIContextMenuInteractionAnimating)?) {
        isRestoringFocus = true
        // Hide the trimmed preview now: dropping back, it would sit over the full-width block until the menu is gone.
        activeContextMenuPreview?.view.isHidden = true
        activeContextMenuPreview = nil
        guard let animator else {
            contextMenuDidClose()
            return
        }
        animator.addCompletion { [weak self] in
            self?.contextMenuDidClose()
        }
    }

    /// The menu is gone: show the Remove from Bundle confirmation if that was picked, else restore focus.
    private func contextMenuDidClose() {
        isContextMenuOpen = false
        if pendingRemovalPrompt != nil {
            presentRemovalPromptIfNeeded()
        } else {
            restoreFocus()
        }
    }

    func collectionView(_ collectionView: UICollectionView,
                        contextMenuConfiguration configuration: UIContextMenuConfiguration,
                        highlightPreviewForItemAt indexPath: IndexPath) -> UITargetedPreview? {
        activeContextMenuPreview = contextMenuPreview(at: indexPath)
        return activeContextMenuPreview
    }

    /// The same preview as the menu opened with, so hiding it (willEndContextMenuInteraction) hides the one shown.
    func collectionView(_ collectionView: UICollectionView,
                        contextMenuConfiguration configuration: UIContextMenuConfiguration,
                        dismissalPreviewForItemAt indexPath: IndexPath) -> UITargetedPreview? {
        return activeContextMenuPreview
    }

    /// The Hold Select preview for a block: its on-screen part (right of the channel column, left of the overscan
    /// margin), no wider than a one-hour block.  The system scales the lifted block to fit beside the menu, so without
    /// this a block hours long (or "No guide information", which spans the whole timeline) shrinks to an unreadable
    /// sliver.  Like `GuideBlockPreview` in the SwiftUI guide.  `nil` (the system's default preview) when the block
    /// fits as is, and for channel cells.
    private func contextMenuPreview(at indexPath: IndexPath) -> UITargetedPreview? {
        guard indexPath.item > 0,
              let cell = collectionView.cellForItem(at: indexPath),
              let attributes = collectionView.layoutAttributesForItem(at: indexPath)?.copy() as? GuideGridLayoutAttributes else { return nil }
        let frame = cell.frame
        let offsetX = collectionView.contentOffset.x
        let visibleMinX = max(frame.minX, max(offsetX, 0) + layout.timelineMinX)
        let visibleMaxX = min(frame.maxX, offsetX + visibleGridSize.width)
        let maxWidth = model.timeline.oneHourBlockWidth(blockInset: metrics.blockInset)
        let width = min(visibleMaxX - visibleMinX, maxWidth)
        guard width > 0, width < frame.width else { return nil }

        // A separate block drawn at the preview's width, not the cell cut down, so its border and corners are whole.
        let size = CGSize(width: width, height: frame.height)
        let previewCell = GuideGridProgramCell(frame: CGRect(origin: .zero, size: size))
        configure(previewCell, at: indexPath)
        attributes.frame = previewCell.frame
        attributes.isClippedLeading = false
        attributes.progressWidth = min(max(attributes.progressWidth - (visibleMinX - frame.minX), 0), width)
        previewCell.apply(attributes)
        previewCell.layoutIfNeeded()

        let parameters = UIPreviewParameters()
        parameters.backgroundColor = .clear
        parameters.visiblePath = UIBezierPath(roundedRect: previewCell.bounds, cornerRadius: metrics.cornerRadius)
        // Over the block's on-screen part, so it lifts from (and drops back to) where the block is.
        let center = CGPoint(x: visibleMinX + width / 2, y: frame.midY)
        return UITargetedPreview(view: previewCell, parameters: parameters, target: UIPreviewTarget(container: collectionView, center: center))
    }

    private static func action(_ item: GuideMenuItem, handler: @escaping () -> Void) -> UIAction {
        return UIAction(title: item.title, image: UIImage(systemName: item.systemImage)) { _ in
            handler()
        }
    }

    /// Focus moves scroll the grid only as far as needed, snapped (see focusScrollTarget(for:from:)).
    func scrollViewWillEndDragging(_ scrollView: UIScrollView,
                                   withVelocity velocity: CGPoint,
                                   targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        guard let indexPath = focusedIndexPath else {
            // Nothing in the grid has focus: stay put.
            targetContentOffset.pointee = scrollView.contentOffset
            return
        }
        targetContentOffset.pointee = focusScrollTarget(for: indexPath, from: scrollView.contentOffset)
    }

    /// Jump to Now's scroll, or an Up/Down move's scroll to an off-screen row, has landed; see if focus needs to follow.
    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        focusAfterJumpToNow()
        focusAfterVerticalScroll()
    }
}
