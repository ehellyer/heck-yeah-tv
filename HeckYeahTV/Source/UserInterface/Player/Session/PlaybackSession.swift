//
//  PlaybackSession.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/17/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI
import AVFoundation
import MediaPlayer

// Dev Note: - iOS playback session (F2, F3, F4)
// Both players (AVPlayerView and SwiftVLCPlayerView) ask allowsPlayback(in:) whether they may play, instead of
// checking for an active scene themselves.  The rules:
//   - .active and .inactive play.  .inactive is Control Center, Notification Center, an incoming call banner, or the
//     app switcher, all with the app still on screen.
//   - .background plays only when Background Playback is on (Settings), or Picture in Picture is showing.
//   - Closing Picture in Picture with its X, with the app in the background, stops playback until the app is opened
//     again.  (Like Apple's TV app.  Background Playback alone would otherwise carry on as audio only.)
//   - An audio interruption (phone or FaceTime call, alarm, Siri) stops playback - a stop, not a pause - so it
//     rejoins the live stream afterwards.  When the interruption ends, playback restarts if it was playing before
//     and iOS says it may resume.  Otherwise the player loads paused, and the play badge shows.
// Players reload the stream whenever allowsPlayback turns true, so playback always comes back at the live edge.
//
// It also publishes what's playing to the lock screen and Control Center (Now Playing), handles their play/pause
// commands, and holds the active player's Picture in Picture controls for PlayerOverlay's button.

/// iOS playback rules shared by both players: interruptions, background playback, Now Playing and Picture in Picture.
/// See the Dev Note at the top of this file.
@MainActor
@Observable
final class PlaybackSession {

    /// The one and only.  There's a single audio session per app, so there's a single referee for it.
    static let shared = PlaybackSession()

    /// Settings > Playback.  Keeps playing (audio, or video in Picture in Picture) when the app leaves the screen,
    /// and lets Picture in Picture start by itself when going to the Home Screen.  On by default.
    var isBackgroundPlaybackEnabled: Bool {
        get {
            access(keyPath: \.isBackgroundPlaybackEnabled)
            return UserDefaults.standard.object(forKey: Self.backgroundPlaybackKey) as? Bool ?? true
        }
        set {
            withMutation(keyPath: \.isBackgroundPlaybackEnabled) {
                UserDefaults.standard.set(newValue, forKey: Self.backgroundPlaybackKey)
            }
        }
    }

    /// True while a call, alarm or Siri has taken the audio.  Players stay stopped until it ends.
    private(set) var isInterrupted = false

    /// True after the user closed Picture in Picture with its X while the app was in the background.  Playback stays
    /// stopped until the app comes back on screen.
    private(set) var isClosedFromPictureInPicture = false

    /// The Picture in Picture controls of the player on screen, or nil (e.g. on the Simulator, or no player).
    private(set) var pictureInPicture: PictureInPictureControlling?

    /// True when the player on screen could pop out right now.  Drives whether PlayerOverlay shows its PiP button.
    var isPictureInPicturePossible: Bool {
        pictureInPicture?.isPossible == true
    }

    /// True while the video is living its best life in a little floating window.
    var isPictureInPictureActive: Bool {
        pictureInPicture?.isActive == true
    }

    /// Whether the players may play in this scene phase.  See the Dev Note at the top of this file.
    func allowsPlayback(in scenePhase: ScenePhase) -> Bool {
        guard not(isInterrupted) else { return false }
        switch scenePhase {
            case .active, .inactive:
                return true
            case .background:
                return isPictureInPictureActive || (isBackgroundPlaybackEnabled && not(isClosedFromPictureInPicture))
            @unknown default:
                return false
        }
    }

    //MARK: - Picture in Picture

    /// Called by a player when its video view is ready for Picture in Picture.
    func register(_ controls: PictureInPictureControlling) {
        pictureInPicture = controls
    }

    /// Called by a player when its video view goes away.  Ignored if another player has registered since.
    func unregister(_ controls: PictureInPictureControlling) {
        if pictureInPicture === controls {
            pictureInPicture = nil
        }
    }

    /// PlayerOverlay's PiP button: in if it's out, out if it's in.  Does nothing when no player has registered.
    func togglePictureInPicture() {
        pictureInPicture?.toggle()
    }

    /// The Picture in Picture window's "return to app" button: close the app menu so the video is visible again.
    func restoreUserInterfaceFromPictureInPicture() {
        appState.showAppMenu = false
    }

    /// Called by a player when its Picture in Picture window closes, for any reason.
    ///
    /// Neither player reliably says why it closed (SwiftVLC's native iOS view reports every stop as unknown), so
    /// the app's state decides: "return to app" brings the app on screen, the X leaves it in the background.  The
    /// short wait lets a restore's move to the foreground land first.
    func pictureInPictureDidStop() {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard let self, UIApplication.shared.applicationState == .background, not(self.isPictureInPictureActive) else { return }
            logDebug("PlaybackSession: Picture in Picture closed in the background - stopping playback")
            self.isClosedFromPictureInPicture = true
            await self.leaveNowPlaying()
        }
    }

    /// Takes the app out of Now Playing, so iOS doesn't keep it in the Dynamic Island and on the lock screen as a
    /// paused audio app.  Clearing the info isn't enough: iOS keeps showing the app while its audio session is
    /// active, so that's released too, once the players have stopped.
    private func leaveNowPlaying() async {
        nowPlayingChannelId = nil
        artworkTask?.cancel()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        MPNowPlayingInfoCenter.default().playbackState = .stopped
        // Give the players a moment to stop, or deactivating fails because audio is still running.
        try? await Task.sleep(for: .milliseconds(500))
        guard isClosedFromPictureInPicture else { return }
        do {
            try await Self.deactivateAudioSession()
        } catch {
            logError("PlaybackSession: Unable to release the audio session - \(error)")
        }
    }

    /// Off the main thread: setActive(false) can block while iOS tears the session down.  (The async
    /// deactivate(options:) needs iOS 27, and the app supports iOS 26.)
    @concurrent
    private nonisolated static func deactivateAudioSession() async throws {
        try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Called when the app comes back on screen.
    func sceneDidBecomeActive() {
        isClosedFromPictureInPicture = false
        endStaleInterruption()
    }

    //MARK: - Private API

    private static let backgroundPlaybackKey = "PlaybackSession.isBackgroundPlaybackEnabledKey"

    @ObservationIgnored private var appState: AppStateProvider = InjectedValues[\.sharedAppState]
    @ObservationIgnored @Injected(\.attachmentController) private var attachmentController: AttachmentController

    /// Whether the player was playing (not paused) when the interruption began.
    @ObservationIgnored private var wasPlayingBeforeInterruption = false
    /// Ends an interruption iOS never reports as ended - see endStaleInterruption().
    @ObservationIgnored private var staleInterruptionTask: Task<Void, Never>?
    /// The channel shown in Now Playing, and the artwork load for it.
    @ObservationIgnored private var nowPlayingChannelId: ChannelId?
    @ObservationIgnored private var artworkTask: Task<Void, Never>?

    private init() {
        observeInterruptions()
        setUpRemoteCommands()
    }

    //MARK: - Interruptions (F2)

    private func observeInterruptions() {
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification,
                                               object: AVAudioSession.sharedInstance(),
                                               queue: .main) { notification in
            // Read the values here: Notification isn't Sendable.
            let info = notification.userInfo
            let typeValue = info?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optionsValue = info?[AVAudioSessionInterruptionOptionKey] as? UInt
            MainActor.assumeIsolated {
                PlaybackSession.shared.handleInterruption(typeValue: typeValue, optionsValue: optionsValue)
            }
        }
    }

    /// Mom's calling.  "Began" stops the players; "ended" decides whether they come back (see endInterruption).
    private func handleInterruption(typeValue: UInt?, optionsValue: UInt?) {
        guard let typeValue, let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }
        switch type {
            case .began:
                guard not(isInterrupted) else { return }
                wasPlayingBeforeInterruption = not(appState.isPlayerPaused)
                isInterrupted = true
                logDebug("PlaybackSession: Audio interrupted - stopping playback (was playing: \(wasPlayingBeforeInterruption))")
            case .ended:
                guard isInterrupted else { return }
                let options = AVAudioSession.InterruptionOptions(rawValue: optionsValue ?? 0)
                endInterruption(shouldResume: options.contains(.shouldResume))
            @unknown default:
                break
        }
    }

    /// Lets the players play again.  They reload, so playback rejoins the live stream.  When it can't resume (iOS
    /// says not to, or it was paused before), the player loads paused and the play badge shows.
    private func endInterruption(shouldResume: Bool) {
        staleInterruptionTask?.cancel()
        staleInterruptionTask = nil
        let resumes = shouldResume && wasPlayingBeforeInterruption
        logDebug("PlaybackSession: Audio interruption ended - \(resumes ? "resuming live" : "staying paused")")
        if wasPlayingBeforeInterruption && not(resumes) {
            appState.isPlayerPaused = true
        }
        isInterrupted = false
    }

    /// iOS doesn't promise an "ended" for every "began".  If the app is back on screen and still interrupted a few
    /// seconds later, end it as paused, so the play badge is there instead of a player that never starts.  (The wait
    /// lets a real "ended", which arrives around the same time as returning from a call, win.)
    private func endStaleInterruption() {
        guard isInterrupted, staleInterruptionTask == nil else { return }
        staleInterruptionTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard let self, not(Task.isCancelled), self.isInterrupted else { return }
            self.staleInterruptionTask = nil
            logDebug("PlaybackSession: No interruption end received - showing playback as paused")
            self.endInterruption(shouldResume: false)
        }
    }

    //MARK: - Now Playing (F3)

    /// Shows the channel on the lock screen and in Control Center, with its logo when it has one.
    func updateNowPlaying(channel: Channel?, isPlaying: Bool) {
        // Closed from Picture in Picture: stay out of Now Playing until the app is opened (see leaveNowPlaying()).
        guard not(isClosedFromPictureInPicture) else { return }
        let center = MPNowPlayingInfoCenter.default()
        guard let channel else {
            nowPlayingChannelId = nil
            artworkTask?.cancel()
            center.nowPlayingInfo = nil
            return
        }

        var info = center.nowPlayingInfo ?? [:]
        if channel.id != nowPlayingChannelId {
            nowPlayingChannelId = channel.id
            info = [:]
            loadArtwork(for: channel)
        }
        info[MPMediaItemPropertyTitle] = channel.title
        info[MPMediaItemPropertyArtist] = channel.number.map { "Channel \($0)" } ?? "Heck Yeah TV"
        info[MPNowPlayingInfoPropertyIsLiveStream] = true
        info[MPNowPlayingInfoPropertyMediaType] = MPNowPlayingInfoMediaType.video.rawValue
        info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? 1.0 : 0.0
        center.nowPlayingInfo = info
        center.playbackState = isPlaying ? .playing : .paused
    }

    /// Fetches the channel logo and adds it to Now Playing.  If the channel changes before the logo arrives, the
    /// logo is dropped, so the lock screen never shows one channel's logo with another channel's name.
    private func loadArtwork(for channel: Channel) {
        artworkTask?.cancel()
        guard let logoURL = channel.logoURL else { return }
        let channelId = channel.id
        artworkTask = Task { [weak self] in
            guard let image = try? await self?.attachmentController.fetchPlatformImage(logoURL),
                  let self, not(Task.isCancelled), self.nowPlayingChannelId == channelId else { return }
            let center = MPNowPlayingInfoCenter.default()
            var info = center.nowPlayingInfo ?? [:]
            info[MPMediaItemPropertyArtwork] = Self.makeArtwork(Self.logoTile(image))
            center.nowPlayingInfo = info
        }
    }

    /// The logo on a square tile in the guide's logo colors, with padding.  Now Playing artwork goes through JPEG,
    /// which has no transparency, so a transparent logo would otherwise get a white background.
    private static func logoTile(_ logo: UIImage) -> UIImage {
        let side: CGFloat = 600
        let padding = side * 0.15
        let format = UIGraphicsImageRendererFormat()
        format.opaque = true
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            let tile = CGRect(x: 0, y: 0, width: side, height: side)
            // Same as the guide's logo tile: the channel cell color with 8% white on top.
            UIColor(resource: .guideChannelCell).setFill()
            context.fill(tile)
            UIColor(resource: .logoTileBackground).setFill()
            context.fill(tile)

            // Fit the logo inside the padding, keeping its shape.
            let box = tile.insetBy(dx: padding, dy: padding)
            guard logo.size.width > 0, logo.size.height > 0 else { return }
            let scale = min(box.width / logo.size.width, box.height / logo.size.height)
            let size = CGSize(width: logo.size.width * scale, height: logo.size.height * scale)
            logo.draw(in: CGRect(x: box.midX - size.width / 2, y: box.midY - size.height / 2,
                                 width: size.width, height: size.height))
        }
    }

    /// Nonisolated on purpose: MediaPlayer calls the artwork's image closure on its own queue.  Made in this
    /// main actor class, the closure would be main actor isolated, and Swift stops the app when it runs off the
    /// main thread (crashed at launch).
    private nonisolated static func makeArtwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }

    /// Lock screen and Control Center play/pause.  Live TV can't skip or seek, so those stay off.
    private func setUpRemoteCommands() {
        let commands = MPRemoteCommandCenter.shared()
        commands.playCommand.addTarget { _ in
            MainActor.assumeIsolated {
                PlaybackSession.shared.appState.isPlayerPaused = false
            }
            return .success
        }
        commands.pauseCommand.addTarget { _ in
            MainActor.assumeIsolated {
                PlaybackSession.shared.appState.isPlayerPaused = true
            }
            return .success
        }
        commands.togglePlayPauseCommand.addTarget { _ in
            MainActor.assumeIsolated {
                PlaybackSession.shared.appState.isPlayerPaused.toggle()
            }
            return .success
        }
        for command in [commands.skipForwardCommand, commands.skipBackwardCommand, commands.changePlaybackPositionCommand,
                        commands.nextTrackCommand, commands.previousTrackCommand, commands.seekForwardCommand,
                        commands.seekBackwardCommand] {
            command.isEnabled = false
        }
    }
}

//MARK: - Picture in Picture controls

/// What PlaybackSession needs from a player's Picture in Picture controller.  SwiftVLC's `PiPController` provides it
/// as is; AVPlayer's goes through `AVPlayerPictureInPicture`.
@MainActor
protocol PictureInPictureControlling: AnyObject {
    /// The system says PiP can start now (the video has frames, and the device is willing).
    var isPossible: Bool { get }
    /// The video is currently in the floating window.
    var isActive: Bool { get }
    /// Starts PiP if possible, stops it if active.
    func toggle()
}
