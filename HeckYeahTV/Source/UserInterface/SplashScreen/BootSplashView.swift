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

struct BootSplashView: View {
    
    private var title: String
    private var subtitle: String
    private var autoPlaySound: Bool
    private var soundName: String
    private var soundExt: String
    
    @Injected(\.sharedAppState) private var appState: AppStateProvider
    
    @State private var didPlay = false
    @State private var gradientStart = UnitPoint(x: 0, y: 0)
    @State private var gradientEnd = UnitPoint(x: 2, y: 2)
    @State private var dotCount = 0
    @State private var showFirstLaunchTip = false
    
    init(title: String = "Heck\(nonBreakingSpace)Yeah\(nonBreakingSpace)TV",
         subtitle: String = "Discovering channels",
         autoPlaySound: Bool = true,
         soundName: String = "soft-startup-sound",
         soundExt: String = "mp3") {
        self.title = title
        self.subtitle = subtitle
        self.autoPlaySound = autoPlaySound
        self.soundName = soundName
        self.soundExt = soundExt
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
                LinearGradient(colors: [.mainAppTheme, .black],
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
                            .foregroundStyle(Color.white.opacity(0.6))
                        
                        Text(String(repeating: ".", count: dotCount))
                            .font(.system(size: subtitleFontSize,
                                          weight: .heavy,
                                          design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.6))
                            .frame(width: subtitleFontSize * 1.5, alignment: .leading)
                    }
                    
                    if showFirstLaunchTip {
                        Text("First time here? Grab a snack — this may take up to a minute.")
                            .font(.system(size: subtitleFontSize,
                                          weight: .heavy,
                                          design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.6))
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
        BootSoundPlayer.shared.play(resource: soundName, ext: soundExt)
    }
}

//MARK: - Audio helper

final class BootSoundPlayer: NSObject, @unchecked Sendable {
    static let shared = BootSoundPlayer()
    private var player: AVAudioPlayer?
    
    func play(resource: String, ext: String) {
        guard let audioDataAsset = NSDataAsset(name: "BootSound") else {
            return
        }
        
        // Session activation and player setup are blocking calls, so run them off the main thread.
        Task.detached(priority: .userInitiated) { [weak self] in
#if !os(macOS)
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.ambient, mode: .default, options: [.duckOthers])
            try? session.setActive(true, options: [])
#endif
            do {
                let audio = try AVAudioPlayer(data: audioDataAsset.data)
                audio.volume = 1.0
                audio.prepareToPlay()
                audio.play()
                self?.player = audio
            } catch {
                // Ignore: boot chime is optional
            }
        }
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
                    .background(Color.black.opacity(0.9))
                    .foregroundStyle(.white)
            }
            .task {
                try? await Task.sleep(nanoseconds: 4_500_000_000)
                ready = true
            }
        }
    }
    return Demo()
}
