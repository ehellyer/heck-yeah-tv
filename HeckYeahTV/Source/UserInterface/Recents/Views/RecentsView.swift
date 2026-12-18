//
//  RecentsView.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 8/31/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import SwiftData

/// The Recents section: the last 10 channels picked, newest first, as a grid of cards, so channels far apart in the
/// guide (Football Sunday) are one tap apart.
///
/// - Two columns on iPhone portrait, three everywhere else; all 10 fit without scrolling.
/// - See-through: Liquid Glass cards over the playing video.
/// - The playing channel is always first (picking a channel makes it the newest), tinted, with a "Playing" label.
///   Selecting it just closes the menu.
/// - tvOS: focus opens on the second card, the channel watched before this one, so Menu → Select flips between two.
/// - Long-press / right-click / Hold Select: `RecentsContextMenu`.
struct RecentsView: View {
    
    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]
    @State private var model = RecentsModel()
    @Query private var recentlyViewed: [RecentlyViewedChannel]
    @FocusState private var focusedChannelId: ChannelId?
    
#if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
#endif
    
    init() {
        let descriptor = RecentlyViewedChannelPredicate(fetchLimit: Self.maxCount).fetchDescriptorDefaultSort()
        _recentlyViewed = Query(descriptor)
    }
    
    /// How many channels Recents shows.
    private static let maxCount = 10
    
    private let screenName = ScreenName.recents
    
    /// iPhone landscape, iPhone portrait, else the regular layout (iPad, macOS); tvOS has its own.
    private var metrics: RecentsMetrics {
#if os(tvOS)
        return .tv
#else
#if os(iOS)
        if verticalSizeClass == .compact {
            return .compactLandscape
        }
        if horizontalSizeClass == .compact {
            return .compactPortrait
        }
#endif
        return .regular
#endif
    }
    
    /// Newest first.
    private var channels: [Channel] {
        recentlyViewed.prefix(Self.maxCount).map(\.channel)
    }
    
    var body: some View {
        let metrics = metrics
        let channels = channels
        let channelIds = channels.map(\.id)
        
        Group {
            if channels.isEmpty {
                NoRecentChannels(metrics: metrics)
            } else {
                ScrollView(.vertical) {
                    grid(channels: channels, metrics: metrics)
                        .padding(gridPadding(metrics))
                }
                // Room for the focused card's lift and shadow on tvOS.
                .scrollClipDisabled(true)
                .scrollIndicators(.hidden)
            }
        }
        .background(.clear)
        // Dark glass and menus over the video, like the guide.
        .environment(\.colorScheme, .dark)
        .task(id: channelIds) {
            await model.trackCurrentPrograms(for: channelIds)
        }
#if os(tvOS)
        .defaultFocus($focusedChannelId, preferredFocus(channelIds))
        .onAppear {
            // Wait a runloop so the cards are in the hierarchy before focusing one.
            DispatchQueue.main.async {
                focusedChannelId = preferredFocus(channelIds)
            }
        }
#endif
        .trackScreen(screenName)
    }
    
    //MARK: - Grid
    
    private func grid(channels: [Channel], metrics: RecentsMetrics) -> some View {
        // Read so favorite changes made from a card's menu redraw the stars.
        let _ = model.favoritesRevision
        let columns = Array(repeating: GridItem(.flexible(), spacing: metrics.spacing), count: metrics.columns)
        
        return LazyVGrid(columns: columns, alignment: .leading, spacing: metrics.spacing) {
            ForEach(channels, id: \.id) { channel in
                card(channel, metrics: metrics)
            }
        }
    }
    
    private func card(_ channel: Channel, metrics: RecentsMetrics) -> some View {
        let program = model.currentPrograms[channel.id]
        let isPlaying = model.isPlaying(channel.id)
        let isFavorite = model.isFavorite(channel.id)
        let isFocused = focusedChannelId == channel.id
        
        return Button {
            model.watch(channel)
        } label: {
            RecentChannelCard(channel: channel,
                              program: program,
                              isPlaying: isPlaying,
                              isFavorite: isFavorite,
                              isFocused: isFocused,
                              now: model.now,
                              metrics: metrics)
        }
        .buttonStyle(RecentCardButtonStyle(isPlaying: isPlaying, isFocused: isFocused, metrics: metrics))
        .focused($focusedChannelId, equals: channel.id)
        .contextMenu {
            RecentsContextMenu(channel: channel, program: program, isFavorite: isFavorite, isPlaying: isPlaying, model: model)
        }
        .accessibilityHint(isPlaying ? "Closes the menu" : "Watches this channel")
    }
    
    /// Space around the grid.  macOS's menu already pads its sections (MenuPickerView).
    private func gridPadding(_ metrics: RecentsMetrics) -> EdgeInsets {
        switch metrics.layout {
            case .compactPortrait:
                return EdgeInsets(top: 8, leading: 16, bottom: 16, trailing: 16)
            case .compactLandscape:
                return EdgeInsets(top: 4, leading: 0, bottom: 8, trailing: 0)
            case .regular:
#if os(macOS)
                return EdgeInsets()
#else
                return EdgeInsets(top: 8, leading: 18, bottom: 18, trailing: 18)
#endif
            case .tv:
                // Room for the focused card's 5% lift at the edges.
                return EdgeInsets(top: 20, leading: 20, bottom: 20, trailing: 20)
        }
    }
    
    /// The channel watched before the playing one (the second card), else the only card.
    private func preferredFocus(_ channelIds: [ChannelId]) -> ChannelId? {
        return channelIds.count > 1 ? channelIds[1] : channelIds.first
    }
}

#Preview("RecentsView") {
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()
    
    InjectedValues[\.sharedAppState] = appState
    InjectedValues[\.analytics] = MockAnalyticsService()
    InjectedValues[\.swiftDataController] = MockSwiftDataController()
    let swiftDataController = watchPreviewChannels()
    
    return TVPreviewView {
        RecentsView()
            .modelContainer(swiftDataController.container)
    }
}

/// Points the program repository at the mock store and watches ten channels, so the last one picked is playing and
/// first.  Call after injecting the mock controller.
@MainActor
private func watchPreviewChannels() -> BaseSwiftDataController {
    let swiftDataController = InjectedValues[\.swiftDataController]
    InjectedValues[\.channelProgramRepository] = LocalChannelProgramRepository(modelContainer: swiftDataController.container)
    let channelIds = swiftDataController.channelBundleMap.channelIds.prefix(10)
    for channelId in channelIds {
        swiftDataController.selectedChannel = swiftDataController.channel(for: channelId)
    }
    return swiftDataController
}
