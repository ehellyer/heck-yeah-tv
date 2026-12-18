//
//  BootSplashView.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 8/19/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//


import SwiftUI
import AVFoundation

// MARK: - Boot Splash

/// The launch splash: a drifting gradient, floating dust, the title, "Discovering channels…" and the boot chime.
/// First launch also gets a tip, since the first import takes a little longer.
struct BootSplashView: View {
    
    private var title: String
    private var subtitle: String
    private var autoPlaySound: Bool
    
    @Injected(\.sharedAppState) private var appState: AppStateProvider
    
    @State private var didPlay = false
    @State private var gradientStart = UnitPoint(x: 0, y: 0)
    @State private var gradientEnd = UnitPoint(x: 2, y: 2)
    @State private var dotCount = 0
    @State private var showFirstLaunchTip = false
    
    init(title: String = "Heck\(nonBreakingSpace)Yeah\(nonBreakingSpace)TV",
         subtitle: String = "Discovering channels",
         autoPlaySound: Bool = true) {
        self.title = title
        self.subtitle = subtitle
        self.autoPlaySound = autoPlaySound
    }
    
    // Adaptive font sizes based on platform
    private var titleFontSize: CGFloat {
        AppStyle.BootSplashScreen.titleFontSize
    }
    
    private var subtitleFontSize: CGFloat {
        AppStyle.BootSplashScreen.subtitleFontSize
    }
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                LinearGradient(colors: [.mainAppTheme, .bootGradientEnd],
                               startPoint: gradientStart,
                               endPoint: gradientEnd)
                .ignoresSafeArea()
                .onAppear {
                    animateGradient(viewSize: geometry.size)
                }
                
                DustyView()
                    .blendMode(.plusLighter)
                    .ignoresSafeArea()
                
                VStack(spacing: 16) {
                    MainTitleView(title: title)
                    
                    HStack(spacing: 0) {
                        Text(subtitle)
                            .font(.system(size: subtitleFontSize,
                                          weight: .heavy,
                                          design: .rounded))
                            .foregroundStyle(Color.bootSubtitle)
                        
                        Text(String(repeating: ".", count: dotCount))
                            .font(.system(size: subtitleFontSize,
                                          weight: .heavy,
                                          design: .rounded))
                            .foregroundStyle(Color.bootSubtitle)
                            .frame(width: subtitleFontSize * 1.5, alignment: .leading)
                    }
                    
                    if showFirstLaunchTip {
                        Text("First time here? Grab a snack — this may take up to a minute.")
                            .font(.system(size: subtitleFontSize,
                                          weight: .heavy,
                                          design: .rounded))
                            .foregroundStyle(Color.bootSubtitle)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 40)
                            .padding(.top, 40)
                            .transition(.opacity)
                    }
                }
            }
            
            .allowsHitTesting(false)
            
            .onAppear {
                playBootChimeIfNeeded()
            }
            
            .task {
                if appState.isFirstLaunch {
                    await showFirstLaunchTip()
                }
            }
            
            .task {
                await runDotAnimation(dots: 3)
            }
        }
    }
    
    /// Cycles the ellipsis until the view disappears. SwiftUI cancels the `.task` on disappear, which makes `Task.sleep` throw and ends the loop.
    private func runDotAnimation(dots: Int) async {
        let maxDotCount = dots + 1
        while true {
            do {
                try await Task.sleep(for: .milliseconds(500))
            } catch {
                return   // Cancelled: the view went away.
            }
            withAnimation {
                dotCount = (dotCount + 1) % maxDotCount
            }
        }
    }
    
    private func showFirstLaunchTip() async {
        do {
            try await Task.sleep(for: .milliseconds(800))
            withAnimation {
                showFirstLaunchTip = true
            }
        } catch {
            return   // Cancelled: the view went away.
        }
    }
    
    private func animateGradient(viewSize: CGSize) {
        // Bounding circle diameter
        let diameter: Double = sqrt(pow(viewSize.width, 2) + pow(viewSize.height, 2))
        
        // Normalize to unit point scale (0-1)
        let radius: Double = diameter / max(viewSize.width, viewSize.height) / 2
        
        let angle: Double = 0
        let distance: Double = radius * 4
        let endAngle: Double = .pi
        
        // Calculate points on the circumference of the bounding circle
        let newStartX = (0.5 + cos(angle)) * (distance * 0.5)
        let newStartY = (0.5 + sin(angle)) *  (distance * 0.5)
        let newEndX = (0.5 + cos(endAngle)) * distance
        let newEndY = (0.5 + sin(endAngle)) * distance
        
        withAnimation(.easeOut(duration: 10.0).repeatForever(autoreverses: true)) {
            gradientStart = UnitPoint(x: newStartX, y: newStartY)
            gradientEnd = UnitPoint(x: newEndX, y: newEndY)
        }
    }
    
    private func playBootChimeIfNeeded() {
        guard autoPlaySound, !didPlay else { return }
        didPlay = true
        BootSoundPlayer.shared.play()
    }
}

//MARK: - Audio helper

/// Plays the boot chime, then sets the app's audio session up for TV.
///
/// Dev Note: - The audio session is shared by the whole app
/// `AVAudioSession.sharedInstance()` is one session for every player in the app (this chime, AVPlayer for IPTV, and
/// libVLC).  The chime uses `.ambient` so it mixes with other audio, but that would otherwise stay in place for TV
/// playback too: AVPlayer doesn't set the session itself (libVLC does).  So when the chime ends, the session switches
/// to `.playback` + `.moviePlayback`, as a TV app should be.
nonisolated final class BootSoundPlayer: NSObject, AVAudioPlayerDelegate, @unchecked Sendable {
    static let shared = BootSoundPlayer()
    private var player: AVAudioPlayer?

    /// Plays the "BootSound" data asset.
    func play() {
        // Session setup and player setup are blocking calls, so run them off the main thread.
        Task.detached(priority: .userInitiated) { [weak self] in
            guard let audioDataAsset = NSDataAsset(name: "BootSound") else {
                Self.configureSessionForTV()
                return
            }
#if !os(macOS)
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.ambient, mode: .default, options: [.duckOthers])
            try? session.setActive(true, options: [])
#endif
            do {
                let audio = try AVAudioPlayer(data: audioDataAsset.data)
                audio.delegate = self
                audio.volume = 1.0
                audio.prepareToPlay()
                audio.play()
                self?.player = audio
            } catch {
                // The boot chime is optional, but the session still needs setting up for TV.
                Self.configureSessionForTV()
            }
        }
    }

    /// Chime's done: let go of the player and get the session ready for TV.
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        self.player = nil
        Task.detached(priority: .userInitiated) {
            Self.configureSessionForTV()
        }
    }

    /// Switches the app's shared audio session to movie playback (see the Dev Note on this class).  Skipped when it's
    /// already set, e.g. libVLC set it when a tuner channel started before the chime ended.
    private static func configureSessionForTV() {
#if !os(macOS)
        let session = AVAudioSession.sharedInstance()
        guard session.category != .playback || session.mode != .moviePlayback else { return }
        do {
            try session.setCategory(.playback, mode: .moviePlayback)
        } catch {
            logError("BootSoundPlayer: Unable to set the audio session for TV playback - \(error)")
        }
#endif
    }
}

// MARK: - Previews

#Preview("Splash") {
    BootSplashView()
}

#Preview("Simulated Splash Boot") {
    struct Demo: View {
        @State private var ready = false
        var body: some View {
            BootGateView(isBootComplete: $ready) {
                Text("Main App Start")
                    .font(.largeTitle)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.bootErrorBackground)
                    .foregroundStyle(.lightContent)
            }
            .task {
                try? await Task.sleep(nanoseconds: 4_500_000_000)
                ready = true
            }
        }
    }
    return Demo()
}
