//
//  BootGateView.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 8/25/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// Shows the splash screen until boot finishes *and* at least 3 seconds have passed (so the boot chime gets its
/// moment), then the app.
struct BootGateView<T: View>: View {
    
    @Binding var isBootComplete: Bool
    @State var minimumDelayElapsed: Bool = false
    let mainAppContent: () -> T
    
    var body: some View {
        
        if isBootComplete && minimumDelayElapsed {
            self.mainAppContent()
        } else {
            BootSplashView()
                .task {
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                    minimumDelayElapsed = true
                }
                .transition(.opacity.combined(with: .scale))
                .animation(.easeInOut(duration: 0.35), value: (isBootComplete && minimumDelayElapsed))
                .allowsHitTesting(false)
                .id("BootSplashView")
        }
    }
}
