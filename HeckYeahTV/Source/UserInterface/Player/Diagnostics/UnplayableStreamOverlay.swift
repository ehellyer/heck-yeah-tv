//
//  UnplayableStreamOverlay.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 4/6/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// Shown when both players have given up on a stream.  A big "play.slash": it's not you, it's the stream.
struct UnplayableStreamOverlay: View {
    var body: some View {
        Image(systemName: "play.slash")
            .font(.system(size: 100))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(.playerUnplayableIcon)
            .shadow(color: .shadow, radius: 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.playerUnplayableScrim)
    }
}

#Preview {
    UnplayableStreamOverlay()
}
