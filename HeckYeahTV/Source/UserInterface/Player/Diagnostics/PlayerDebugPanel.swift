//
//  PlayerDebugPanel.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 11/27/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

#if DEBUG

import SwiftUI

/// DEBUG only: a read-only panel over the video showing which player is playing and why, its watchdog state,
/// and stream info.  Nerd stats, basically.
///
/// Shown or hidden with the ladybug button in `PlayerOverlay` (remembered across launches).  Look, don't touch: it never takes focus or taps.
struct PlayerDebugPanel: View {
    
    @AppStorage(PlayerDebugInfo.panelVisibleKey) private var isVisible = false
    @State private var debugInfo = PlayerDebugInfo.shared
    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @State private var swiftDataController: SwiftDataProvider = InjectedValues[\.swiftDataController]
    
    var body: some View {
        if isVisible {
#if os(tvOS)
            // No ScrollView on tvOS.  A tvOS scroll view whose content overflows becomes focusable (so the remote can
            // scroll it), which pulled focus away from the menu.  The two-column layout keeps the panel on screen instead.
            panel
#else
            ScrollView {
                panel
            }
#endif
        }
    }

    private var panel: some View {
        // Redraw once per second so the "updated ... ago" ages stay current.
        TimelineView(.periodic(from: .now, by: 1)) { context in
#if os(tvOS)
            // Two columns side by side: one column of every section is taller than the tvOS screen.
            HStack(alignment: .top, spacing: 20) {
                column { appSections }
                column { playerStatsSection(now: context.date) }
            }
#else
            column {
                appSections
                playerStatsSection(now: context.date)
            }
#endif
        }
        .padding(Self.panelInset)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// One panel box.
    private func column<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            content()
        }
        .padding(10)
        .frame(maxWidth: Self.panelWidth, alignment: .leading)
        .background(.debugPanelBackground, in: RoundedRectangle(cornerRadius: 10))
    }

    @ViewBuilder
    private var appSections: some View {
        section("Player", lines: playerLines)
        section("Channel", lines: channelLines)
        section("App State", lines: appStateLines)
    }

    /// The active player's watchdog state and stream stats.
    @ViewBuilder
    private func playerStatsSection(now: Date) -> some View {
        switch debugInfo.activePlayer {
            case .avPlayer:
                section("AVPlayer \(age(of: debugInfo.avPlayerUpdatedAt, now: now))", lines: debugInfo.avPlayerLines)
            case .vlc:
                section("SwiftVLC \(age(of: debugInfo.vlcUpdatedAt, now: now))", lines: debugInfo.vlcLines)
        }
    }
    
    // MARK: - Sections
    
    private var playerLines: [DebugLine] {
        var lines: [DebugLine] = [
            DebugLine("Active", debugInfo.activePlayer.rawValue),
            DebugLine("Reason", debugInfo.selectionReason),
            DebugLine("AV failed URLs", "\(debugInfo.avPlayerFailedURLCount) this session")
        ]
        if let failure = debugInfo.lastAVPlayerFailure {
            lines.append(DebugLine("Last AV failure", failure, isWarning: true))
        }
        return lines
    }
    
    private var channelLines: [DebugLine] {
        guard let channel = swiftDataController.selectedChannel else {
            return [DebugLine("Channel", "none selected", isWarning: true)]
        }
        let provider = channel.provider
        return [
            DebugLine("Title", channel.title),
            DebugLine("Number", channel.number ?? "-"),
            DebugLine("Provider", provider.map { "\($0.displayName) (id \($0.id), \($0.providerType.rawValue))" } ?? "nil", isWarning: provider == nil),
            DebugLine("Provider state", provider.map { "enabled \($0.isEnabled), offline \($0.isOffline)" } ?? "-",
                      isWarning: provider?.isOffline == true || provider?.isEnabled == false),
            DebugLine("isIPTV", "\(channel.isIPTV)"),
            DebugLine("Quality / DRM", "\(channel.quality) / \(channel.hasDRM)", isWarning: channel.hasDRM),
            DebugLine("Channel id", String(channel.id.prefix(16))),
            DebugLine("URL", channel.url.absoluteString)
        ]
    }
    
    private var appStateLines: [DebugLine] {
        let audio = appState.availableAudioTracks.first(where: { $0.index == appState.selectedAudioTrackIndex })?.name ?? "-"
        let subtitle = appState.availableSubtitleTracks.first(where: { $0.index == appState.selectedSubtitleTrackIndex })?.name ?? "Off"
        return [
            DebugLine("Paused / Volume", "\(appState.isPlayerPaused) / \(appState.playerVolume)"),
            DebugLine("Audio track", "\(audio)  (\(appState.availableAudioTracks.count) available, index \(appState.selectedAudioTrackIndex))"),
            DebugLine("Subtitles", "\(subtitle)  (\(appState.availableSubtitleTracks.count) available, index \(appState.selectedSubtitleTrackIndex))")
        ]
    }
    
    // MARK: - Layout
    
    @ViewBuilder
    private func section(_ title: String, lines: [DebugLine]) -> some View {
        Text(title)
            .font(.system(size: Self.fontSize, weight: .bold, design: .monospaced))
            .foregroundStyle(.debugHighlight)
            .padding(.top, 4)
        ForEach(lines) { line in
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(line.label)
                    .foregroundStyle(.debugLabel)
                    .frame(width: Self.labelWidth, alignment: .leading)
                Text(line.value)
                    .foregroundStyle(line.isWarning ? .debugWarning : .lightContent)
                    .lineLimit(2)
                    .truncationMode(.middle)
            }
            .font(.system(size: Self.fontSize, design: .monospaced))
        }
    }
    
    /// "(updated 2s ago)", or "(no data)" before the player has published.
    private func age(of date: Date?, now: Date) -> String {
        guard let date else { return "(no data)" }
        return "(updated \(Int(max(0, now.timeIntervalSince(date))))s ago)"
    }
    
#if os(tvOS)
    // Two columns of this width fit across the screen, and each column (about 20 rows) fits its height.
    private static let fontSize: CGFloat = 18
    private static let labelWidth: CGFloat = 200
    private static let panelWidth: CGFloat = 760
    private static let panelInset: CGFloat = 40
#else
    private static let fontSize: CGFloat = 10
    private static let labelWidth: CGFloat = 110
    private static let panelWidth: CGFloat = 420
    private static let panelInset: CGFloat = 12
#endif
}

// MARK: - Preview

#Preview("Player Debug Panel") {
    @Previewable @State var appState: AppStateProvider = MockSharedAppState()
    
    InjectedValues[\.sharedAppState] = appState
    InjectedValues[\.analytics] = MockAnalyticsService()
    InjectedValues[\.swiftDataController] = MockSwiftDataController()

    UserDefaults.standard.set(true, forKey: PlayerDebugInfo.panelVisibleKey)
    
    let debugInfo = PlayerDebugInfo.shared
    debugInfo.activePlayer = .vlc
    debugInfo.selectionReason = "Provider type hdHomeRun - VLC only (MPEG-TS)"
    debugInfo.avPlayerFailedURLCount = 1
    debugInfo.vlcUpdatedAt = Date()
    debugInfo.vlcLines = [
        DebugLine("State", "playing"),
        DebugLine("No progress for", "0.4s of 3s (mid-stream threshold)"),
        DebugLine("Stall reloads", "1 of 3 (last 12s ago, resets after 20s)", isWarning: true),
        DebugLine("Video", "h264 1920x1080 29.97 fps"),
        DebugLine("Audio", "a52  6 ch 48000 Hz eng"),
        DebugLine("Input bitrate", "8.12 Mb/s"),
        DebugLine("Pictures shown", "5321, late 2, lost 0")
    ]
    
    return TVPreviewView {
        ZStack(alignment: .topLeading) {
            Color.previewNeutralBackground
            PlayerDebugPanel()
        }
    }
}

#endif
