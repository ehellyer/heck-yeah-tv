//
//  VLCPlayerView.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 8/19/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

@MainActor
struct VLCPlayerView: View {
    
    @Environment(\.scenePhase) private var scenePhase
    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @State private var isStreamUnplayable = false
    @State private var isSwitchingStreams = false

    /// The channel to play, handed in by UnifiedPlayerView only when VLC is the chosen player.
    /// (Not read from `selectedChannel` here: this view would see an IPTV channel in the same update that
    /// UnifiedPlayerView swaps it out for AVPlayer, and start loading it before it's removed.)
    let channel: Channel?

    var body: some View {
        ZStack {
            SwiftVLCPlayerView(
                selectedChannel: channel,
                shouldPause: appState.isPlayerPaused,
                scenePhase: scenePhase,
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
        .onChange(of: scenePhase) { oldPhase, newPhase in
            // Resets flags when resuming from BG.
            if newPhase == .active {
                isStreamUnplayable = false
                isSwitchingStreams = false
            }
        }
    }
}
