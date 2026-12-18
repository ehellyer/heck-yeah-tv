//
//  UnifiedPlayerView.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 2/25/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI


/// Unified player view that automatically switches between VLC and AVPlayer based on channel type.
/// - IPTV channels (provider type .iptv) try AVPlayer first; it handles HLS ad-insertion
///   discontinuities natively (e.g. PlutoTV).
/// - If AVPlayer cannot play an IPTV stream (fails, never starts, or stalls), that stream falls back to VLC
///   for the rest of the session.
/// - HDHomeRun channels (provider type .hdHomeRun) always use VLC for MPEG-TS streams.
///
/// Dev Note: - Why two players
/// - HDHomeRun tuners serve raw MPEG-TS over HTTP. AVPlayer cannot play that (it only plays HLS/progressive
///   containers), so HDHomeRun is VLC-only.
/// - IPTV is mostly HLS. AVPlayer is Apple's native HLS player: hardware decoding, low CPU, and it handles server-side
///   ad insertion (#EXT-X-DISCONTINUITY, separate audio/subtitle renditions) seamlessly. VLC 3 froze at those
///   discontinuities (PlutoTV ad breaks); VLC now runs libVLC 4 with a watchdog that reloads stalls - see the
///   VLC watchdog Dev Note in SwiftVLCPlayerView.
/// - Some IPTV streams are not AVPlayer-friendly (odd containers/codecs, MPEG-TS links in M3U lists, streams that
///   stall, or video AVPlayer cannot decode - e.g. some streams on the tvOS Simulator play audio with no video).
///   VLC plays far more formats, so it is the fallback.
///
/// Flow: AVPlayerView's watchdog (AVPlaybackController) detects AVPlayer failures and calls onPlaybackFailure.
/// The URL is added to avPlayerFailedURLs, the view re-renders, and VLCPlayerView plays that stream instead.
/// VLC's own watchdog then handles stalls (reload) and, as the last resort, shows the unplayable overlay.
/// avPlayerFailedURLs lives in @State, so it lasts for this view's lifetime (the app session), not across launches.
///
/// Only this view reads `selectedChannel`, and it hands the channel to whichever player it picks. If a player read
/// `selectedChannel` itself, it would see a channel meant for the other player in the same update that swaps it out,
/// and start loading it before it's removed (VLC used to open IPTV URLs this way).
struct UnifiedPlayerView: View {

    @State private var swiftDataController: SwiftDataProvider = InjectedValues[\.swiftDataController]

    /// IPTV stream URLs AVPlayer failed to play this session. These play through VLC instead.
    @State private var avPlayerFailedURLs: Set<URL> = []

#if os(iOS)
    @Environment(\.scenePhase) private var scenePhase
    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @State private var playbackSession = PlaybackSession.shared

    /// What Now Playing (lock screen, Control Center) shows.
    private struct NowPlayingState: Equatable {
        let channelId: ChannelId?
        let isPlaying: Bool
    }

    private var nowPlayingState: NowPlayingState {
        let isPlaying = not(appState.isPlayerPaused) && playbackSession.allowsPlayback(in: scenePhase)
        return NowPlayingState(channelId: swiftDataController.selectedChannel?.id, isPlaying: isPlaying)
    }
#endif

    var body: some View {
        Group {
            if let channel = swiftDataController.selectedChannel,
               usesAVPlayer(for: channel) {
                AVPlayerView(channel: channel) { failedURL in
                    avPlayerFailedURLs.insert(failedURL)
                }
            } else {
                // HDHomeRun channels, IPTV fallback, and no channel selected (VLC handles a nil channel).
                VLCPlayerView(channel: swiftDataController.selectedChannel)
            }
        }
#if os(iOS)
        .onChange(of: nowPlayingState, initial: true) { _, state in
            playbackSession.updateNowPlaying(channel: swiftDataController.selectedChannel, isPlaying: state.isPlaying)
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                playbackSession.sceneDidBecomeActive()
            }
        }
#endif
#if DEBUG
        // Dev note: PlayerDebugPanel is drawn by MainAppContentView, not here.  This view ignores the safe area, so the panel would hide under the Dynamic Island.
        .onChange(of: debugSelection, initial: true) { _, selection in
            let debugInfo = PlayerDebugInfo.shared
            debugInfo.activePlayer = selection.player
            debugInfo.selectionReason = selection.reason
            debugInfo.avPlayerFailedURLCount = avPlayerFailedURLs.count
        }
#endif
    }
    
    /// IPTV channels play in AVPlayer unless AVPlayer already failed their stream this session.
    private func usesAVPlayer(for channel: Channel) -> Bool {
        return channel.isIPTV && not(avPlayerFailedURLs.contains(channel.url))
    }
    
#if DEBUG
    private struct DebugSelection: Equatable {
        let player: PlayerDebugInfo.ActivePlayer
        let reason: String
        let failedURLCount: Int
    }
    
    /// The player choice above, with the reason it was made, for `PlayerDebugPanel`.
    private var debugSelection: DebugSelection {
        let failedCount = avPlayerFailedURLs.count
        guard let channel = swiftDataController.selectedChannel else {
            return DebugSelection(player: .vlc, reason: "No channel selected (VLC handles a nil channel)", failedURLCount: failedCount)
        }
        if usesAVPlayer(for: channel) {
            return DebugSelection(player: .avPlayer, reason: "IPTV channel - AVPlayer first (HLS)", failedURLCount: failedCount)
        }
        if channel.isIPTV {
            return DebugSelection(player: .vlc, reason: "IPTV channel, but AVPlayer failed this URL this session - VLC fallback", failedURLCount: failedCount)
        }
        let providerType = channel.provider?.providerType.rawValue ?? "unknown (no provider)"
        return DebugSelection(player: .vlc, reason: "Provider type \(providerType) - VLC only (MPEG-TS)", failedURLCount: failedCount)
    }
#endif
}

//MARK: - PlaybackAnalytics

/// Logs `playback_started`, `playback_stopped` and `playback_error` for one player view.  Each player view owns one as @State.
///
/// - Started: once per stream, the first time the player actually plays it.  Stall reloads, error retries and
///   resuming from pause don't count.
/// - Stopped: when a stream that started goes away (channel change, background, the player giving up, or the view
///   leaving).  `duration` runs from start to stop, pauses included.
/// - Error: when a player gives up on a stream.
@MainActor
final class PlaybackAnalytics {

    @Injected(\.analytics) private var analytics

    /// The channel playing since `startDate`, or nil when nothing has started.
    private var startedChannelId: ChannelId?
    private var startDate: Date?

    /// Call on every "it's playing!" moment.  Only the first one per stream is logged; the rest are ignored.
    func started(_ channel: Channel?) {
        guard let channel, startedChannelId == nil else { return }
        startedChannelId = channel.id
        startDate = Date()
        analytics.log(.playbackStarted(channelId: channel.id, streamQuality: channel.quality.name ?? "unknown"))
    }

    /// Does nothing if the stream never started, so it's safe to call on every way out.
    func stopped() {
        guard let channelId = startedChannelId, let startDate else { return }
        startedChannelId = nil
        self.startDate = nil
        analytics.log(.playbackStopped(channelId: channelId, duration: Date().timeIntervalSince(startDate)))
    }

    /// The player threw in the towel.  Logged every time, with the reason.
    func error(_ channel: Channel?, _ message: String) {
        guard let channel else { return }
        analytics.log(.playbackError(channelId: channel.id, error: message))
    }
}
