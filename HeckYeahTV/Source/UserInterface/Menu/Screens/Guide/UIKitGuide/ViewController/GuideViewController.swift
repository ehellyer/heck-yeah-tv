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

class GuideViewController: UIViewController {

    //MARK: - UIViewController overrides
    
    deinit {
        logDebug("Deallocated GuideViewController at \(Unmanaged.passUnretained(self).toOpaque())")
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        logDebug("Init GuideViewController at \(Unmanaged.passUnretained(self).toOpaque())")
        commonInit()
    }
    
    override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        logDebug("Init GuideViewController at \(Unmanaged.passUnretained(self).toOpaque())")
        commonInit()
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        setupTableView()
        setupSwiftDataObservation()
        updateShowNoChannels()
        updateShowNoFavoriteChannels()
        swiftDataController.deletePastChannelPrograms(endingBefore: .now)
    }
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        self.scrollToSelectedChannel(animated: false)
        
        DispatchQueue.main.async { [weak self] in
            self?.applySelectedChannelFocus()
        }

        // Observe carousel dismissal to restore focus
        setupCarouselObservation()
    }

    //MARK: - Private API - Lazy binding vars
    
    private weak var targetFocusView: UIView?

    /// True for a moment after the program carousel closes, while focus goes back to its program cell.
    private var isRestoringCarouselFocus = false

    /// True from a reload that removed the focused row until didUpdateFocus moves focus off its old cell.
    private var isFocusedRowRemoved = false

    private lazy var tableView: UITableView = {
        let _tableView = UITableView()
        _tableView.translatesAutoresizingMaskIntoConstraints = false
        _tableView.dataSource = self
        _tableView.clipsToBounds = true
        // A little room above the first row, inside the clip, so the focused top row isn't cut off at the top edge.
        _tableView.contentInset.top = 12
        _tableView.allowsSelection = false
        _tableView.estimatedRowHeight = 120
        _tableView.sectionHeaderTopPadding = 0.0
        _tableView.rowHeight = UITableView.automaticDimension
        _tableView.sectionHeaderHeight = 0.0
        _tableView.estimatedSectionHeaderHeight = 0.0

        view.addSubview(_tableView)

        _tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor).isActive = true
        view.trailingAnchor.constraint(equalTo: _tableView.trailingAnchor).isActive = true
        _tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor).isActive = true
        view.bottomAnchor.constraint(equalTo: _tableView.bottomAnchor).isActive = true
        
        return _tableView
    }()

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

    private var showFavoritesOnly: Bool { swiftDataController.showFavoritesOnly }
    private var hasChannels: Bool { not(self.swiftDataController.channelBundleMap.map.isEmpty) }
    
    private func updateShowNoChannels() {
        if not(showFavoritesOnly) && not(hasChannels) {
            self.showNoChannelsView()
        } else {
            self.hideNoChannelsView()
        }
    }

    private func updateShowNoFavoriteChannels() {
        if showFavoritesOnly && not(hasChannels) {
            self.showNoFavoriteChannelsView()
        } else {
            self.hideNoFavoriteChannelsView()
        }
    }
    
    private func showNoFavoriteChannelsView() {
        guard noFavoriteChannelsHostingController.parent == nil else {
            return
        }
        addChild(noFavoriteChannelsHostingController)
        view.addSubview(noFavoriteChannelsHostingController.view)
        noFavoriteChannelsHostingController.didMove(toParent: self)
        noFavoriteChannelsHostingController.view.topAnchor.constraint(equalTo: view.topAnchor).isActive = true
        noFavoriteChannelsHostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor).isActive = true
        noFavoriteChannelsHostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor).isActive = true
        noFavoriteChannelsHostingController.view.bottomAnchor.constraint(equalTo: view.bottomAnchor).isActive = true
    }
    
    private func hideNoFavoriteChannelsView() {
        guard noFavoriteChannelsHostingController.parent != nil else {
            return
        }
        noFavoriteChannelsHostingController.willMove(toParent: nil)
        noFavoriteChannelsHostingController.view.removeFromSuperview()
        noFavoriteChannelsHostingController.removeFromParent()
    }
    
    private func showNoChannelsView() {
        guard noChannelsHostingController.parent == nil else {
            return
        }
        addChild(noChannelsHostingController)
        view.addSubview(noChannelsHostingController.view)
        noChannelsHostingController.didMove(toParent: self)
        noChannelsHostingController.view.topAnchor.constraint(equalTo: view.topAnchor).isActive = true
        noChannelsHostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor).isActive = true
        noChannelsHostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor).isActive = true
        noChannelsHostingController.view.bottomAnchor.constraint(equalTo: view.bottomAnchor).isActive = true
    }
    
    private func hideNoChannelsView() {
        guard noChannelsHostingController.parent != nil else {
            return
        }
        noChannelsHostingController.willMove(toParent: nil)
        noChannelsHostingController.view.removeFromSuperview()
        noChannelsHostingController.removeFromParent()
    }
    
    //MARK: - Private API

    private let screenName = ScreenName.guide

    @Injected(\.swiftDataController)
    private var swiftDataController: BaseSwiftDataController
    
    @Injected(\.sharedAppState)
    private var appState: AppStateProvider
    
    private var reloadTableViewTask: Task<Void, Never>? = nil
    
    private var targetChannelId: ChannelId? {
        return swiftDataController.selectedChannel?.id ?? swiftDataController.channelBundleMap.channelIds.first
    }
    
    private func setupTableView() {
        tableView.register(GuideRowCell.self, forCellReuseIdentifier: GuideRowCell.identifier)
    }
    
    private func commonInit() {
        restoresFocusAfterTransition = false
    }
    
    //MARK: - Observation of SwiftDataProvider
    
    private func setupSwiftDataObservation() {
        
        withObservationTracking({
            // Access the property we care about. This registers the dependency.
            _ = swiftDataController.channelBundleMap.map
        }, onChange: { [weak self] in
            // Called when any accessed observed property in the tracking block changes.
            Task { @MainActor [weak self] in
                self?.reloadTableViewTask?.cancel()
                self?.reloadTableViewTask = Task { @MainActor [weak self] in
                    //Debounce the observation.
                    try? await Task.sleep(nanoseconds: codeDebounceNanoseconds)
                    guard !Task.isCancelled else { return }
                    self?.noteIfFocusedRowIsRemoved()
                    self?.tableView.reloadData()
                    self?.scrollToSelectedChannel()
                    self?.updateShowNoChannels()
                    self?.updateShowNoFavoriteChannels()
                    self?.setupSwiftDataObservation()
                    logDebug("Reload TableView - row count \(self?.swiftDataController.channelBundleMap.mapCount ?? 0)")
                }
            }
        })
    }
    
    private func setupCarouselObservation() {
        withObservationTracking({
            _ = appState.showProgramDetailCarousel
        }, onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                
                if self.appState.showProgramDetailCarousel == nil, let view = self.targetFocusView {
                    // Keep didUpdateFocus from redirecting this restore to the selected channel.
                    self.isRestoringCarouselFocus = true
                    self.requestFocus(on: view)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                        self?.isRestoringCarouselFocus = false
                    }
                }

                self.setupCarouselObservation()
            }
        })
    }

    private func setPlayingChannel(id: ChannelId) throws {
        if let channel = swiftDataController.channel(for: id) {
            swiftDataController.selectChannel(channel, screenName: screenName)
        }
        reloadVisibleRows()
    }
    
    private func toggleFavorite(id: ChannelId) throws {
        // This is here because if showFavoritesOnly == false, then we need to redraw the row.
        // but if showFavoritesOnly == true, then the tableView we ultimately get reloaded by
        // the observer in the func setupSwiftDataObservation() in this class.
        if showFavoritesOnly == false {
            reloadVisibleRows()
        }
    }

    private func reloadVisibleRows() {
        let cells = self.tableView.visibleCells as? [GuideRowCell] ?? []
        let selectedChannel = swiftDataController.selectedChannel
        
        cells.forEach { cell in
            let channelId = cell.channelId ?? "666" // "666" will never be a valid channelId, but that is ok and safer than force unwrap.
            let isPlaying = selectedChannel?.id == channelId
            cell.configure(with: channelId,
                           isPlaying: isPlaying)
        }
    }
    
    private func scrollToSelectedChannel(animated: Bool = true) {
        guard let _channelId = targetChannelId, swiftDataController.channelBundleMap.map.isEmpty == false else { return }
        let index = swiftDataController.channelBundleMap.channelIds.firstIndex(where: { $0 == _channelId }) ?? 0
        let indexPath = IndexPath(row: index, section: 0)
        tableView.scrollToRow(at: indexPath, at: .middle, animated: animated)
    }
    
    //MARK: - Private API - Focus
    
    private func selectedChannelView() -> UIView? {
        let visibleCells: [GuideRowCell] = self.tableView.visibleCells as? [GuideRowCell] ?? []
        guard let channelId = targetChannelId,
              let cell = visibleCells.first(where: { $0.channelId == channelId }) else {
            logError("Cell for targetChannelId not found in visible cells")
            return nil
        }
        return cell.channelNameView
    }
    
    private func applySelectedChannelFocus() {
        self.targetFocusView = selectedChannelView()
        if let view = self.targetFocusView {
            self.requestFocus(on: view)
        }
    }

    private func requestFocus(on view: UIView) {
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
        // Set the target view FIRST so preferredFocusEnvironments returns it
        self.targetFocusView = view
        self.updateFocusIfNeeded()
        self.setNeedsFocusUpdate()

        // Calling a 2nd time after a delay because the Focus engine is a real pain in the ass.  Yes this is a hack to get around an Apple Framework bug.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            // Request focus update on the view controller which triggers call to preferredFocusEnvironments
            self.updateFocusIfNeeded()
            self.setNeedsFocusUpdate()
        }
    }
}

//MARK: - tvOS UIFocusEnvironment, FocusTargetView implementation

extension GuideViewController {
    
    override var preferredFocusEnvironments: [any UIFocusEnvironment] {
        var environments: [UIFocusEnvironment] = [UIFocusEnvironment]()
        self.targetFocusView.map { environments.append($0) }
        environments.append(self.tableView)
        return environments
    }

    // Dev Note: - Focused row removed by reloadData (B6)
    // On tvOS, `reloadData()` doesn't recycle the cell holding focus.  When that cell's row is gone (for example
    // unfavoriting a channel with Favorites only on), the old cell stays on screen, drawn over the cell that now shows
    // that row, until focus leaves it.  `cellForRow(at:)` even returns the old cell for its old index path.
    // Before the reload, noteIfFocusedRowIsRemoved() records that the focused row is going away.  The focus update that
    // follows the reload reaches didUpdateFocus, which calls focusAfterRowRemoval(removedCell:) to move focus off the
    // old cell, which lets the table drop it.

    /// Records whether the reload about to happen removes the row that has focus.
    private func noteIfFocusedRowIsRemoved() {
        guard let focusedView = UIFocusSystem.focusSystem(for: view)?.focusedItem as? UIView,
              let channelId = rowCell(containing: focusedView)?.channelId else {
            isFocusedRowRemoved = false
            return
        }
        isFocusedRowRemoved = not(swiftDataController.channelBundleMap.channelIds.contains(channelId))
    }

    /// Focus goes to the favorite star of the row that moved into the removed row's place (the nearest visible row).
    /// With no rows left, it goes to the button in the no favorites view.
    private func focusAfterRowRemoval(removedCell: GuideRowCell?) {
        tableView.layoutIfNeeded()
        let candidates = (tableView.visibleCells as? [GuideRowCell] ?? []).filter { $0 !== removedCell }
        let removedY = removedCell?.frame.minY ?? 0
        if let replacement = candidates.min(by: { abs($0.frame.minY - removedY) < abs($1.frame.minY - removedY) }) {
            requestFocus(on: replacement.favoriteButtonView)
        } else if noFavoriteChannelsHostingController.parent != nil {
            // The hosting view itself can't take focus, so requestFocus(on:) won't do.  As a preferred environment,
            // the focus system finds its only focusable view, the "Turn Off Favorites Only" button.
            targetFocusView = noFavoriteChannelsHostingController.view
            setNeedsFocusUpdate()
            updateFocusIfNeeded()
        }
    }

    /// True when the view is inside a GuideRowCell the table no longer shows (see focusAfterRowRemoval(removedCell:)).
    private func isInRemovedRow(_ view: UIView) -> Bool {
        guard let cell = rowCell(containing: view) else { return false }
        return not(tableView.visibleCells.contains(cell))
    }

    /// Recurse up the view hierarchy to find the `GuideRowCell` that is containing the view, or return nil if not found.
    private func rowCell(containing view: UIView) -> GuideRowCell? {
        var ancestor = view.superview
        while let current = ancestor, not(current is GuideRowCell) {
            ancestor = current.superview
        }
        return ancestor as? GuideRowCell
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
                let removedCell = rowCell(containing: removedRowView)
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
        // usually on a top-left favorite star.  Redirect it to the selected channel.
        // Moving down from the Favorites button keeps the default behavior.
        guard context.focusHeading == .right || context.focusHeading.isEmpty else { return }
        // Focus returning to its own target (for example the program cell after the carousel closes) is already right.
        if let targetFocusView, nextView === targetFocusView || nextView.isDescendant(of: targetFocusView) { return }
        let isReturningFromCarousel = isRestoringCarouselFocus

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            // After the carousel closes, focus belongs on the program cell it was opened from.
            // The restore request alone doesn't always land there, so redirect to it.
            if isReturningFromCarousel {
                if let programView = self.targetFocusView, programView.window != nil, not(programView.isFocused) {
                    self.requestFocus(on: programView)
                }
                return
            }
            // The selected row may be scrolled off screen (for example after going up to the menu pill), and cells are reused,
            // so scroll it into view first and use its current channel name view.
            if not(self.isSelectedChannelVisible) {
                self.scrollToSelectedChannel(animated: false)
                self.tableView.layoutIfNeeded()
            }
            guard let target = self.selectedChannelView(), not(target.isFocused) else { return }
            self.requestFocus(on: target)
        }
    }

    private var isSelectedChannelVisible: Bool {
        let visibleCells = tableView.visibleCells as? [GuideRowCell] ?? []
        return visibleCells.contains { $0.channelId == targetChannelId }
    }
}

//MARK: - GuideViewDelegate protocol

extension GuideViewController: GuideViewDelegate {
        
    func selectChannel(_ channelId: ChannelId) {
        // Selecting any channel, even the one already playing, turns pause off (in selectChannel) and returns to full screen TV.
        // Close the menu first.  Changing channel can swap the player view (VLC <-> AVPlayer) right away, and a menu change
        // made straight after that update was sometimes never drawn, leaving the menu up (B10).
        withAnimation {
            appState.showAppMenu = false
        }
        try? self.setPlayingChannel(id: channelId)
    }
    
    func toggleFavoriteChannel(_ channelId: ChannelId) {
        try? self.toggleFavorite(id: channelId)
    }
    
    func showChannelProgram(_ channelProgram: ChannelProgram) {
        appState.showProgramDetailCarousel = channelProgram
    }
    
    func updateTargetFocusView(_ programView: ProgramCollectionViewCell?) {
        self.targetFocusView = programView
    }
}

// MARK: - UITableViewDataSource protocol

extension GuideViewController: UITableViewDataSource {

    func numberOfSections(in tableView: UITableView) -> Int {
        return min(swiftDataController.channelBundleMap.mapCount, 1) //Clamp to 0 or 1
    }
    
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return swiftDataController.channelBundleMap.mapCount
    }
    
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let guideRowCell = tableView.dequeueReusableCell(withIdentifier: GuideRowCell.identifier, for: indexPath) as! GuideRowCell

        let channelId = swiftDataController.channelBundleMap.channelIds[indexPath.row]
        let isPlaying = (channelId == swiftDataController.selectedChannel?.id)
        guideRowCell.configure(with: channelId,
                               isPlaying: isPlaying)
        guideRowCell.delegate = self
        return guideRowCell
    }
}

#Preview {
    // Override the injected AppStateProvider
    let appState: AppStateProvider = MockSharedAppState()

    InjectedValues[\.sharedAppState] = appState
    InjectedValues[\.analytics] = MockAnalyticsService()
    InjectedValues[\.swiftDataController] = MockSwiftDataController()
    
//    let swiftDataController = InjectedValues[\.swiftDataController]
    
    //Test the no channels view
//    swiftDataController.channelBundleMap.update(map: [])
    
    return GuideViewController()
}
