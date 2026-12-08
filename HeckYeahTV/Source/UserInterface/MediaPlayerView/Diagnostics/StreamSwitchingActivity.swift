//
//  StreamSwitchingActivity.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 4/8/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

struct StreamSwitchingActivity: View {
    
    var body: some View {
        ZStack {
            Color.black
            
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: .gray))
                .controlSize(.large)
                .scaleEffect(2)
        }
    }
}

#Preview {
    StreamSwitchingActivity()
}
