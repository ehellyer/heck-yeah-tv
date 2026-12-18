//
//  VLCPlayerView.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 8/19/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// The VLC half of `UnifiedPlayerView`: HDHomeRun channels, IPTV streams AVPlayer gave up on, and "no channel".
/// Wraps `SwiftVLCPlayerView` and owns the overlays: the spinner while switching, and `UnplayableStreamOverlay`
/// when even VLC can't make it work.
@MainActor
struct VLCPlayerView: View {
    
    @Environment(\.scenePhase) private var scenePhase
    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @State private var isStreamUnplayable = false
    @State private var isSwitchingStreams = false
#if os(iOS)
    @State private var playbackSession = PlaybackSession.shared
#endif

    /// The channel to play, handed in by UnifiedPlayerView only when VLC is the chosen player.
    /// (Not read from `selectedChannel` here: this view would see an IPTV channel in the same update that
    /// UnifiedPlayerView swaps it out for AVPlayer, and start loading it before it's removed.)
    let channel: Channel?

    var body: some View {
        ZStack {
            SwiftVLCPlayerView(
                selectedChannel: channel,
                shouldPause: appState.isPlayerPaused,
                allowsPlayback: allowsPlayback,
                playerVolume: appState.playerVolume,
                isStreamUnplayable: $isStreamUnplayable,
                isSwitchingStreams: $isSwitchingStreams
            )
            .opacity(isStreamUnplayable ? 0 : 1)

            if isStreamUnplayable {
                UnplayableStreamOverlay()
            }

            if isSwitchingStreams {
                StreamSwitchingActivity()
            }
        }
        .trackScreen(.vlcPlayer)
        .onChange(of: allowsPlayback) { _, allowed in
            // Resets flags when playback is allowed again (back from the background, or an interruption ended), so
            // an unplayable stream gets another try.
            if allowed {
                isStreamUnplayable = false
                isSwitchingStreams = false
            }
        }
    }

    /// iOS: PlaybackSession's rules (Control Center, background, interruptions).  Elsewhere: only while active.
    private var allowsPlayback: Bool {
#if os(iOS)
        return playbackSession.allowsPlayback(in: scenePhase)
#else
        return scenePhase == .active
#endif
    }
}
