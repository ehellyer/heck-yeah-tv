//
//  StreamSwitchingActivity.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 4/8/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// The "hang on, tuning in" screen: black with a big spinner, shown while a stream starts or reloads.
struct StreamSwitchingActivity: View {
    
    var body: some View {
        ZStack {
            Color.playerBackground
            
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: .activityIndicator))
                .controlSize(.large)
                .scaleEffect(2)
        }
    }
}

#Preview {
    StreamSwitchingActivity()
}
