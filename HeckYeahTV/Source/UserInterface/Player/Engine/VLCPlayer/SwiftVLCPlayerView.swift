//
//  SwiftVLCPlayerView.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 11/24/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import SwiftVLC

// Dev Note: - SwiftVLC (libVLC 4)
// Replaced VLCKit 3 (TVVLCKit/MobileVLCKit via CocoaPods). libVLC 4 rewrote HLS adaptive streaming / discontinuity
// handling; VLC 3 froze at ad-break discontinuities (see Docs/MediaPlayback.md). Contract with VLCPlayerView:
// selected channel, pause intent, allowsPlayback (scene phase, plus PlaybackSession's rules on iOS), volume, and the
// isStreamUnplayable / isSwitchingStreams flags.  On iOS the video view is SwiftVLC's PiPVideoView, so VLC streams
// get Picture in Picture too.
//
// Dev Note: - VLC playback watchdog (stall recovery / unplayable)
// Why: libVLC can stall without reporting an error (VLC 3 did this at PlutoTV ad breaks while still in
// .buffering/.playing), so the reliable signal is "playback time stopped moving".
// How:
//   1) Monitoring (re)starts on load, reload and resume. The Watchdog calls checkPlayback() once per second.
//   2) Progress = .playing and a *different* player.currentTime.
//   3) Thresholds: startupStallThreshold (7s) until the first real progress, then midStreamStallThreshold (3s).
//      lastPlaybackTime == nil is what marks "startup".
//   4) Stall after the stream has reached .playing -> reloadCurrentStream() with fresh media, the same thing a manual
//      channel switch away and back does. Up to maxStallRecoveries (3) reloads; the count resets after
//      stallRecoveryResetInterval (20s) of real progress.
//   5) Stall before the stream ever played, or reloads exhausted -> isStreamUnplayable. VLCPlayerView shows
//      UnplayableStreamOverlay and the player stops. Selecting another channel clears the flag.
// Separately, libVLC's own error state is retried up to maxErrorRetries in handleError().
//
// Dev Note: - A/V drift reload (B14)
// Why: on HDHomeRun streams, audio and video can drift apart after a blip (lost packets) or an ad break, and only a
// channel change put them back in sync.  libVLC has no A/V offset API, but it logs how late audio or video is.
// How:
//   1) startDriftMonitor() subscribes to libVLC's warnings in every build (low volume at warning level).
//   2) lateness(in:) reads "picture is too late to be displayed (missing N ms)" (video) and
//      "playback (way) too late (N µs)" (audio).
//   3) Over driftThreshold (500 ms) -> restartCurrentStream(), the same fresh media a channel change uses.
//   4) Not in the first driftStartupGrace (10s) after .playing (startup bursts of ~1s are normal), not while paused,
//      and at most once per driftReloadCooldown (30s), so a channel can't get stuck reloading.  Drift reloads don't
//      count toward maxStallRecoveries.

/// VLC player view backed by SwiftVLC (libVLC 4).  The view is the face; `SwiftVLCPlaybackController` is the brains.
struct SwiftVLCPlayerView: View {

    /// The channel to play, or nil for a well-earned rest.
    let selectedChannel: Channel?
    /// The user's pause intent.
    let shouldPause: Bool
    /// False stops playback (scene, interruption and background rules - see VLCPlayerView).
    let allowsPlayback: Bool
    /// App volume, 0-200 (100 = normal).  VLC, unlike AVPlayer, does go to 11.
    let playerVolume: Int32
    /// Set when the watchdog gives up on the stream.  VLCPlayerView shows UnplayableStreamOverlay.
    @Binding var isStreamUnplayable: Bool
    /// True while a stream opens or reloads.  VLCPlayerView shows the spinner.
    @Binding var isSwitchingStreams: Bool

    @State private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @State private var controller = SwiftVLCPlaybackController()
    @State private var playbackAnalytics = PlaybackAnalytics()
#if os(iOS)
    @State private var playbackSession = PlaybackSession.shared
    @State private var pictureInPicture: PiPController?
    /// Listens for the Picture in Picture window closing (see PlaybackSession.pictureInPictureDidStop()).
    @State private var pictureInPictureEventsTask: Task<Void, Never>?
#endif

    var body: some View {
        videoView
            .onAppear {
                controller.setVolume(playerVolume)
                reconcile()
            }
            .onDisappear {
                playbackAnalytics.stopped()
                controller.stop()
            }
            .onChange(of: selectedChannel?.url) {
                playbackAnalytics.stopped()
                reconcile()
            }
            .onChange(of: shouldPause) { reconcile() }
            .onChange(of: allowsPlayback) { _, allowed in
                if not(allowed) {
                    playbackAnalytics.stopped()
                }
                reconcile()
            }
            .onChange(of: controller.hasReachedPlaying) { _, hasReached in
                if hasReached {
                    playbackAnalytics.started(selectedChannel)
                }
            }
            .onChange(of: isStreamUnplayable) { reconcile() }
            .onChange(of: playerVolume) { _, volume in
                controller.setVolume(volume)
            }
            .onChange(of: appState.selectedAudioTrackIndex) { _, index in
                controller.selectAudioTrack(index: index)
            }
            .onChange(of: appState.selectedSubtitleTrackIndex) { _, index in
                controller.selectSubtitleTrack(index: index)
            }
            // Publish the controller's status to VLCPlayerView's overlay flags.
            .onChange(of: controller.isStreamUnplayable) { _, isUnplayable in
                if isUnplayable {
                    playbackAnalytics.error(selectedChannel, "vlc_unplayable")
                    playbackAnalytics.stopped()
                }
                isStreamUnplayable = isUnplayable
            }
            .onChange(of: controller.isSwitchingStreams) { _, isSwitching in
                isSwitchingStreams = isSwitching
            }
#if os(iOS)
            .onChange(of: pictureInPicture) { oldValue, newValue in
                pictureInPictureEventsTask?.cancel()
                pictureInPictureEventsTask = nil
                if let oldValue {
                    playbackSession.unregister(oldValue)
                }
                if let newValue {
                    newValue.onRestoreUserInterface = { completion in
                        PlaybackSession.shared.restoreUserInterfaceFromPictureInPicture()
                        completion(true)
                    }
                    playbackSession.register(newValue)
                    // A plain task, not .task: it has to hear the window close while the app is in the background.
                    pictureInPictureEventsTask = Task { @MainActor in
                        for await event in newValue.pipEvents {
                            if case .didStop = event {
                                PlaybackSession.shared.pictureInPictureDidStop()
                            }
                        }
                    }
                }
            }
            .onDisappear {
                pictureInPictureEventsTask?.cancel()
                pictureInPictureEventsTask = nil
                if let pictureInPicture {
                    playbackSession.unregister(pictureInPicture)
                }
            }
#endif
    }

    /// iOS: SwiftVLC's Picture in Picture capable view.  It only lets Picture in Picture start by itself (going to the
    /// Home Screen) with Background Playback on.  That choice is fixed when the view is made, so the view is rebuilt
    /// when the setting changes.
    @ViewBuilder
    private var videoView: some View {
#if os(iOS)
        PiPVideoView(controller.player,
                     controller: $pictureInPicture,
                     startsAutomaticallyFromInline: playbackSession.isBackgroundPlaybackEnabled)
            .id(playbackSession.isBackgroundPlaybackEnabled)
#else
        VideoView(controller.player)
#endif
    }

    /// Pushes the current channel, pause intent and whether playback is allowed to the controller.
    private func reconcile() {
        controller.update(url: selectedChannel?.url,
                          shouldPause: shouldPause,
                          isPlaybackAllowed: allowsPlayback,
                          isMarkedUnplayable: isStreamUnplayable)
    }
}

#if os(iOS)
/// SwiftVLC's Picture in Picture controller already has what PlaybackSession needs.
extension PiPController: PictureInPictureControlling {}
#endif

//MARK: - SwiftVLCPlaybackController

/// Owns the SwiftVLC Player, loads channels, publishes tracks, and runs the stall watchdog.
@MainActor
@Observable
final class SwiftVLCPlaybackController {

    /// The SwiftVLC player.  One per controller, reused for every channel.
    let player = Player()

    /// Mirrored into VLCPlayerView's bindings.
    private(set) var isStreamUnplayable = false
    private(set) var isSwitchingStreams = false

    /// Starts listening to player events and libVLC's drift warnings straight away, so nothing is missed.
    init() {
        startEventLoop()
        startDriftMonitor()
        Self.startLibVLCLoggingIfNeeded()
    }

    //MARK: - Private API

    @ObservationIgnored private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @ObservationIgnored private let watchdog = Watchdog()
    @ObservationIgnored private var eventTask: Task<Void, Never>?

    @ObservationIgnored private var currentURL: URL?
    @ObservationIgnored private var hasActiveMedia = false
    @ObservationIgnored private var shouldPause = false

    // Error retries (libVLC error state).
    @ObservationIgnored private var errorRetryCount = 0
    @ObservationIgnored private let maxErrorRetries = 3
    @ObservationIgnored private var lastErrorDate: Date?

    // Stall recovery - see the "VLC playback watchdog" Dev Note at the top of this file.
    /// Observable so SwiftVLCPlayerView can log `playback_started` when it flips to true.  Only `load(url:)` resets it,
    /// so stall reloads and error retries don't count as new starts.
    private(set) var hasReachedPlaying = false
    @ObservationIgnored private var stallRecoveryCount = 0
    @ObservationIgnored private let maxStallRecoveries = 3
    @ObservationIgnored private var lastStallRecoveryDate: Date?
    @ObservationIgnored private let stallRecoveryResetInterval: TimeInterval = 20
    @ObservationIgnored private let startupStallThreshold: TimeInterval = 7
    @ObservationIgnored private let midStreamStallThreshold: TimeInterval = 3
    // nil until playback has actually progressed; marks "startup" for the threshold.
    @ObservationIgnored private var lastPlaybackTime: Duration?
    @ObservationIgnored private var lastProgressDate = Date()

    // Drift recovery - see the "A/V drift reload" Dev Note at the top of this file.
    @ObservationIgnored private let driftThreshold: Duration = .milliseconds(500)
    @ObservationIgnored private let driftStartupGrace: TimeInterval = 10
    @ObservationIgnored private let driftReloadCooldown: TimeInterval = 30
    /// When libVLC last reported .playing after a load, reload or buffering; nil while (re)starting.
    @ObservationIgnored private var playingSince: Date?
    @ObservationIgnored private var lastDriftReloadDate: Date?

    //MARK: - Player controls

    /// Reconciles the selected channel and play/pause intent with the player state.
    func update(url: URL?, shouldPause: Bool, isPlaybackAllowed: Bool, isMarkedUnplayable: Bool) {
        self.shouldPause = shouldPause

        // Not allowed to play (scene, interruption or background rules): stop.  Allowed again reloads, below.
        guard isPlaybackAllowed, let url else {
            stop()
            return
        }

        // Stream marked unplayable for this channel - stay stopped until the channel changes or the flag is cleared.
        if url == currentURL && isMarkedUnplayable {
            stopPlayback()
            return
        }

        // New channel, or a retry after stop / background / unplayable.
        if url != currentURL || not(hasActiveMedia) {
            load(url: url)
            return
        }

        // Same channel: reconcile pause intent.
        if shouldPause {
            if player.state.isPlaying || player.state.isBuffering {
                logDebug("SwiftVLC: Pausing playback")
                player.pause()
            }
        } else if player.state.isPaused {
            logDebug("SwiftVLC: Resuming playback")
            player.resume()
            startMonitoring()
        }
    }

    /// Stops playback.  The current URL is kept, so an unplayable flag stays with its channel.
    func stop() {
        stopPlayback()
    }

    /// Sets the volume from the app's 0-200 scale.
    func setVolume(_ volume: Int32) {
        // App volume uses VLC's 0-200 scale (100 = normal); SwiftVLC's Volume is 0.0-2.0.
        let clamped = Float(min(max(volume, 0), 200)) / 100
        try? player.setAudioVolume(Volume(clamped))
    }

    /// A brand-new stream: resets every counter, flag and track list, then plays (or loads paused).
    private func load(url: URL) {
        logDebug("SwiftVLC: Loading channel URL: \(url.absoluteString)")
        currentURL = url
        hasActiveMedia = true
        errorRetryCount = 0
        hasReachedPlaying = false
        stallRecoveryCount = 0
        lastStallRecoveryDate = nil
        playingSince = nil
        lastDriftReloadDate = nil
        isStreamUnplayable = false
        isSwitchingStreams = true
        resetTracks()

        guard not(PreviewDetector.isRunningInPreview) else { return }

        do {
            let media = try makeMedia(url: url)
            if shouldPause {
                logDebug("SwiftVLC: Media loaded but paused by user")
                player.load(media)
                isSwitchingStreams = false
            } else {
                try player.play(media)
                startMonitoring()
            }
        } catch {
            logError("SwiftVLC: Unable to start \(url.absoluteString) - \(error)")
            markUnplayable()
        }
    }

    /// Stops playback but keeps currentURL, so the unplayable state stays tied to the channel.
    private func stopPlayback() {
        guard hasActiveMedia else { return }
        logDebug("SwiftVLC: Stop requested")
        hasActiveMedia = false
        stopMonitoring()
        player.stop()
        isSwitchingStreams = false
    }

    /// Builds media for a live stream. libVLC 4 uses its defaults except for the options below; the old VLC 3
    /// tuning options were intentionally not carried over until a need is shown.
    ///
    /// libVLC 4's default clock (clock-master "auto") is kept on purpose.  "input" (follow the stream's PCR, as VLC 3
    /// did) was tried for B14 and made audio cut in and out: audio was always ~200 ms "too late" for the input clock,
    /// so libVLC flushed it every 2-3 s.  Drift is handled by the watchdog's drift reload instead.
    private func makeMedia(url: URL) throws(VLCError) -> Media {
        let media = try Media(url: url)
        media.addOption(":network-caching=1000")   // Network buffer in milliseconds.
        media.addOption(":http-reconnect")          // Auto-reconnect on a dropped HTTP connection.
        return media
    }

    /// Stall recovery: reloads the stream, counted against maxStallRecoveries.
    private func reloadCurrentStream() {
        stallRecoveryCount += 1
        lastStallRecoveryDate = Date()
        logWarning("SwiftVLC: Playback stalled mid-stream (likely ad discontinuity) - reloading attempt \(stallRecoveryCount) of \(maxStallRecoveries)")
        restartCurrentStream()
    }

    /// Fresh media for the same URL - what a manual channel switch away and back does.
    private func restartCurrentStream() {
        guard let url = currentURL else { return }
        lastPlaybackTime = nil
        lastProgressDate = Date()
        playingSince = nil
        resetTracks()
        do {
            try player.play(try makeMedia(url: url))
        } catch {
            logError("SwiftVLC: Reload failed for \(url.absoluteString) - \(error)")
            markUnplayable()
        }
    }

    /// Last resort.  Stops the watchdog and raises the "this one's not happening" overlay.
    private func markUnplayable() {
        logError("SwiftVLC: Marking stream as unplayable: \(currentURL?.absoluteString ?? "unknown")")
        stopMonitoring()
        isStreamUnplayable = true
        isSwitchingStreams = false
#if DEBUG
        publishDebugInfo()
#endif
    }

    //MARK: - Player events

    private func startEventLoop() {
        let events = player.events
        eventTask = Task { @MainActor [weak self] in
            for await event in events {
                guard let self else { return }
                self.handle(event)
            }
        }
    }

    private func handle(_ event: PlayerEvent) {
#if DEBUG
        // State, track and error events only.  (Position events fire many times per second, way too chatty.  The watchdog covers once per second.)
        defer {
            switch event {
                case .stateChanged, .tracksChanged, .encounteredError: publishDebugInfo()
                default: break
            }
        }
#endif
        switch event {
            case .stateChanged(let state):
                switch state {
                    case .opening:
                        logDebug("SwiftVLC State: Opening stream...")
                        isSwitchingStreams = true
                    case .playing:
                        logDebug("SwiftVLC State: Playing")
                        if not(hasReachedPlaying) {
                            hasReachedPlaying = true
                        }
                        playingSince = Date()
                        errorRetryCount = 0
                        isSwitchingStreams = false
                        isStreamUnplayable = false
                        publishTracks()
                    case .error:
                        handleError()
                    default:
                        break
                }
            case .tracksChanged:
                publishTracks()
            case .encounteredError:
                handleError()
            default:
                break
        }
    }

    /// libVLC's error state: retries with fresh media after half a second, up to maxErrorRetries, then marks the stream
    /// unplayable.
    private func handleError() {
        // libVLC may report one failure as both an error state and an error event - count it once.
        if let lastErrorDate, Date().timeIntervalSince(lastErrorDate) < 1 { return }
        lastErrorDate = Date()
        guard hasActiveMedia, let url = currentURL else { return }

        errorRetryCount += 1
        logError("SwiftVLC State: ERROR - \(url.absoluteString)")
        guard errorRetryCount <= maxErrorRetries else {
            logError("SwiftVLC: Max retry attempts (\(maxErrorRetries)) reached - stream is unplayable")
            markUnplayable()
            return
        }

        logError("SwiftVLC: Retry attempt \(errorRetryCount) of \(maxErrorRetries)")
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(0.5))
            guard let self, self.hasActiveMedia, self.currentURL == url else { return }
            self.playingSince = nil
            do {
                try self.player.play(try self.makeMedia(url: url))
            } catch {
                self.markUnplayable()
            }
        }
    }

    //MARK: - Audio and subtitle tracks

    // TrackItem.index for SwiftVLC tracks is the track's position in player.audioTracks / offeredSubtitleTracks.
    // Lists are republished on every .tracksChanged, and selections are range-checked against the current lists,
    // so a stale index can never select the wrong track or disable audio.

    /// Only the first subtitle track is offered.
    private var offeredSubtitleTracks: [Track] {
        Array(player.subtitleTracks.prefix(1))
    }

    /// Selects an audio track by its index in `player.audioTracks`.  Out-of-range indexes are politely ignored.
    func selectAudioTrack(index: Int) {
        let tracks = player.audioTracks
        guard tracks.indices.contains(index), not(tracks[index].isSelected) else { return }
        logDebug("SwiftVLC: Switching to audio track '\(tracks[index].name)'")
        player.selectedAudioTrack = tracks[index]
    }

    /// Selects a subtitle track by its index in `offeredSubtitleTracks`; -1 (or anything out of range) turns them off.
    func selectSubtitleTrack(index: Int) {
        let tracks = offeredSubtitleTracks
        let target: Track? = tracks.indices.contains(index) ? tracks[index] : nil
        guard player.selectedSubtitleTrack != target else { return }
        logDebug("SwiftVLC: Switching subtitles to '\(target?.name ?? "Off")'")
        player.selectedSubtitleTrack = target
    }

    private func resetTracks() {
        appState.availableAudioTracks = []
        appState.selectedAudioTrackIndex = -1
        appState.availableSubtitleTracks = []
        appState.selectedSubtitleTrackIndex = -1
    }

    private func publishTracks() {
        let audioTracks = player.audioTracks
        let subtitleTracks = offeredSubtitleTracks
        appState.availableAudioTracks = audioTracks.enumerated().map { index, track in
            TrackItem(id: index, index: index, name: track.name)
        }
        appState.availableSubtitleTracks = subtitleTracks.enumerated().map { index, track in
            TrackItem(id: index, index: index, name: track.name)
        }
        // -1 means "no selection" (leave libVLC's choice), never "disable audio".
        appState.selectedAudioTrackIndex = audioTracks.firstIndex(where: \.isSelected) ?? -1
        appState.selectedSubtitleTrackIndex = subtitleTracks.firstIndex(where: \.isSelected) ?? -1
    }

    //MARK: - Playback monitoring

    private func startMonitoring() {
        // Opening, reloading and resuming are all startup: use the startup threshold until playback progresses.
        lastPlaybackTime = nil
        lastProgressDate = Date()
        Task { [weak self] in
            guard let self else { return }
            await self.watchdog.start { @MainActor [weak self] in
                guard let self else { return false }
                return self.checkPlayback()
            }
        }
    }

    private func stopMonitoring() {
        Task {
            await watchdog.stop()
        }
    }

    /// Watchdog patrol, once per second. Returns false to stop monitoring.
    private func checkPlayback() -> Bool {
#if DEBUG
        defer { publishDebugInfo() }
#endif
        guard hasActiveMedia else { return false }

        // Paused by the user - nothing to check.
        guard not(shouldPause) else {
            lastProgressDate = Date()
            return true
        }

        // Progress = playing and the playback time has actually moved.
        let time = player.currentTime
        if player.state.isPlaying, time != lastPlaybackTime {
            lastPlaybackTime = time
            lastProgressDate = Date()
            if stallRecoveryCount > 0,
               let lastRecovery = lastStallRecoveryDate,
               Date().timeIntervalSince(lastRecovery) > stallRecoveryResetInterval {
                logDebug("SwiftVLC: Playback healthy since last stall recovery - resetting recovery count")
                stallRecoveryCount = 0
                lastStallRecoveryDate = nil
            }
            return true
        }

        let threshold = lastPlaybackTime == nil ? startupStallThreshold : midStreamStallThreshold
        let timeSinceProgress = Date().timeIntervalSince(lastProgressDate)
        guard timeSinceProgress > threshold else { return true }

        logWarning("SwiftVLC: No playback progress for \(String(format: "%.1f", timeSinceProgress))s (threshold \(threshold)s) - player state: \(player.state)")
        if hasReachedPlaying && stallRecoveryCount < maxStallRecoveries {
            reloadCurrentStream()
            return true
        }
        markUnplayable()
        return false
    }

    //MARK: - A/V drift monitoring

    /// Watches libVLC's warnings for audio or video running late, in every build.  See the "A/V drift reload" Dev Note.
    private func startDriftMonitor() {
        let stream = VLCInstance.shared.logStream(minimumLevel: .warning)
        // Ends on the first log entry after the controller is released (weak self).
        Task { @MainActor [weak self] in
            for await entry in stream {
                guard let self else { return }
                if let lateness = Self.lateness(in: entry.message) {
                    self.handleLateness(lateness, message: entry.message)
                }
            }
        }
    }

    /// How late libVLC says audio or video is, from its warnings:
    /// - "picture is too late to be displayed (missing 384 ms)": video behind the clock, in milliseconds.
    /// - "playback too late (154610): up-sampling" / "playback way too late (191693): flushing buffers": audio behind
    ///   the clock, in microseconds.
    private static func lateness(in message: String) -> Duration? {
        if let match = message.firstMatch(of: /picture is too late to be displayed \(missing (\d+) ms\)/),
           let milliseconds = Int(match.1) {
            return .milliseconds(milliseconds)
        }
        if let match = message.firstMatch(of: /playback (?:way )?too late \((\d+)\)/),
           let microseconds = Int(match.1) {
            return .microseconds(microseconds)
        }
        return nil
    }

    /// Reloads the stream (what a channel change does) when audio or video is more than driftThreshold late.
    private func handleLateness(_ lateness: Duration, message: String) {
        guard lateness > driftThreshold,
              hasActiveMedia,
              not(shouldPause),
              player.state.isPlaying,
              let playingSince,
              Date().timeIntervalSince(playingSince) > driftStartupGrace else { return }
        if let lastDriftReloadDate, Date().timeIntervalSince(lastDriftReloadDate) < driftReloadCooldown {
            return
        }
        lastDriftReloadDate = Date()
        logDebug("SwiftVLC: A/V drift of \(lateness.formatted(.units(allowed: [.milliseconds]))) (limit \(driftThreshold.formatted(.units(allowed: [.milliseconds])))) - reloading stream.  libVLC: \(message)")
        restartCurrentStream()
    }

    //MARK: - DEBUG panel publishing

#if DEBUG
    /// Publishes the watchdog state and stream information to `PlayerDebugInfo` for `PlayerDebugPanel`.
    private func publishDebugInfo() {
        var lines: [DebugLine] = []
        
        // Watchdog state (see the "VLC playback watchdog" Dev Note at the top of this file).
        lines.append(DebugLine("State", player.state.description, isWarning: player.state == .error || player.state == .buffering))
        lines.append(DebugLine("Current time", player.currentTime.formatted(.time(pattern: .hourMinuteSecond))))
        lines.append(DebugLine("Active media / paused", "\(hasActiveMedia) / \(shouldPause)"))
        lines.append(DebugLine("Reached playing", "\(hasReachedPlaying)"))
        lines.append(DebugLine("Switching / unplayable", "\(isSwitchingStreams) / \(isStreamUnplayable)", isWarning: isStreamUnplayable))
        
        let isStartup = lastPlaybackTime == nil
        let threshold = isStartup ? startupStallThreshold : midStreamStallThreshold
        let timeSinceProgress = Date().timeIntervalSince(lastProgressDate)
        lines.append(DebugLine("No progress for", "\(DebugFormat.seconds(timeSinceProgress))s of \(Int(threshold))s (\(isStartup ? "startup" : "mid-stream") threshold)",
                               isWarning: hasActiveMedia && not(shouldPause) && timeSinceProgress > 1.5))
        let lastRecovery = lastStallRecoveryDate.map { " (last \(Int(Date().timeIntervalSince($0)))s ago, resets after \(Int(stallRecoveryResetInterval))s)" } ?? ""
        lines.append(DebugLine("Stall reloads", "\(stallRecoveryCount) of \(maxStallRecoveries)\(lastRecovery)", isWarning: stallRecoveryCount > 0))
        lines.append(DebugLine("Error retries", "\(errorRetryCount) of \(maxErrorRetries)", isWarning: errorRetryCount > 0))
        
        // Stream information.
        if let video = player.videoTracks.first(where: \.isSelected) ?? player.videoTracks.first {
            let size = (video.width.map(String.init) ?? "?") + "x" + (video.height.map(String.init) ?? "?")
            let fps = video.frameRate.map { String(format: "%.2f fps", $0) } ?? "- fps"
            lines.append(DebugLine("Video", "\(video.codecString ?? "\(video.codec)") \(size) \(fps)"))
        } else {
            lines.append(DebugLine("Video", "no video track", isWarning: player.state.isPlaying))
        }
        if let audio = player.audioTracks.first(where: \.isSelected) ?? player.audioTracks.first {
            let channels = audio.channels.map { "\($0) ch" } ?? "- ch"
            let rate = audio.sampleRate.map { "\($0) Hz" } ?? "- Hz"
            lines.append(DebugLine("Audio", "\(audio.codecString ?? "\(audio.codec)") \(channels) \(rate) \(audio.language ?? "")"))
        }
        lines.append(DebugLine("Tracks (v/a/s)", "\(player.videoTracks.count) / \(player.audioTracks.count) / \(player.subtitleTracks.count)"))
        if let stats = player.statistics {
            lines.append(DebugLine("Input bitrate", DebugFormat.bitrate(kilobitsPerSecond: stats.inputBitrate)))
            lines.append(DebugLine("Demux bitrate", DebugFormat.bitrate(kilobitsPerSecond: stats.demuxBitrate)))
            lines.append(DebugLine("Read", DebugFormat.megabytes(stats.readBytes)))
            lines.append(DebugLine("Decoded (v/a)", "\(stats.decodedVideo) / \(stats.decodedAudio)"))
            lines.append(DebugLine("Pictures shown", "\(stats.displayedPictures), late \(stats.latePictures), lost \(stats.lostPictures)",
                                   isWarning: stats.lostPictures > 0))
            lines.append(DebugLine("Demux corrupt / disc.", "\(stats.demuxCorrupted) / \(stats.demuxDiscontinuity)",
                                   isWarning: stats.demuxCorrupted > 0))
            lines.append(DebugLine("Lost audio buffers", "\(stats.lostAudioBuffers)", isWarning: stats.lostAudioBuffers > 0))
        }
        
        let debugInfo = PlayerDebugInfo.shared
        debugInfo.vlcLines = lines
        debugInfo.vlcUpdatedAt = Date()
    }
#endif

    //MARK: - libVLC logging

    private static var isLoggingStarted = false

    /// DEBUG only: forwards libVLC 4 log entries (errors) to the app log. Lower minimumLevel to diagnose stalls.
    private static func startLibVLCLoggingIfNeeded() {
#if DEBUG
        guard not(isLoggingStarted) else { return }
        isLoggingStarted = true
        let stream = VLCInstance.shared.logStream(minimumLevel: .error)
        Task {
            for await entry in stream {
                logDebug("libVLC [\(entry.module ?? "-")] \(entry.message)")
            }
        }
#endif
    }
}
