//
//  AVPlayerPictureInPicture.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/17/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import AVKit

/// Picture in Picture for AVPlayerView's player layer, in the shape PlaybackSession wants.  A thin adapter:
/// `AVPictureInPictureController` does the real work, and this just translates.
@MainActor
@Observable
final class AVPlayerPictureInPicture: NSObject, PictureInPictureControlling {

    /// Mirrors `isPictureInPicturePossible` via KVO.  False until the layer has actual video to shrink.
    private(set) var isPossible = false
    /// True from "will start" until "did stop".
    private(set) var isActive = false

    /// Nil when the device doesn't support Picture in Picture.
    init?(playerLayer: AVPlayerLayer) {
        guard AVPictureInPictureController.isPictureInPictureSupported(),
              let controller = AVPictureInPictureController(playerLayer: playerLayer) else { return nil }
        self.controller = controller
        super.init()
        controller.delegate = self
        // isPictureInPicturePossible changes once the layer has video; watch it with KVO.
        possibleObservation = Self.observePossible(controller) { [weak self] isPossible in
            self?.isPossible = isPossible
        }
    }

    /// Nonisolated on purpose: AVKit can call the KVO closure on any thread.  Made in this main actor class, the
    /// closure would be main actor isolated, and Swift stops the app when it runs off the main thread.
    private nonisolated static func observePossible(_ controller: AVPictureInPictureController,
                                                    onChange: @escaping @MainActor @Sendable (Bool) -> Void) -> NSKeyValueObservation {
        controller.observe(\.isPictureInPicturePossible, options: [.initial, .new]) { _, change in
            let isPossible = change.newValue ?? false
            Task { @MainActor in
                onChange(isPossible)
            }
        }
    }

    /// Lets Picture in Picture start by itself when the app goes to the Home Screen (Background Playback on).
    func setStartsAutomaticallyFromInline(_ startsAutomatically: Bool) {
        controller.canStartPictureInPictureAutomaticallyFromInline = startsAutomatically
    }

    /// Stops PiP if it's showing, starts it if it can.  If neither, it shrugs and does nothing.
    func toggle() {
        if controller.isPictureInPictureActive {
            controller.stopPictureInPicture()
        } else if controller.isPictureInPicturePossible {
            controller.startPictureInPicture()
        }
    }

    //MARK: - Private API

    @ObservationIgnored private let controller: AVPictureInPictureController
    @ObservationIgnored private var possibleObservation: NSKeyValueObservation?
}

/// AVKit calls these on the main thread, hence `assumeIsolated`.  Stops and "return to app" are forwarded to
/// PlaybackSession, which decides what they mean.
extension AVPlayerPictureInPicture: AVPictureInPictureControllerDelegate {

    nonisolated func pictureInPictureControllerWillStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        MainActor.assumeIsolated {
            isActive = true
        }
    }

    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        MainActor.assumeIsolated {
            isActive = false
            PlaybackSession.shared.pictureInPictureDidStop()
        }
    }

    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                                failedToStartPictureInPictureWithError error: any Error) {
        MainActor.assumeIsolated {
            isActive = false
            logError("AVPlayer: Picture in Picture failed to start - \(error)")
        }
    }

    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                                restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void) {
        MainActor.assumeIsolated {
            PlaybackSession.shared.restoreUserInterfaceFromPictureInPicture()
        }
        completionHandler(true)
    }
}
