//
//  NoChannelsFavorites.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 1/3/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// The guide's empty state with Favorites Only on and no favorites: a sad star and a button to turn the filter off.
struct NoChannelsFavorites: View {
    
    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]

    var body: some View {
        VStack(spacing: 15) {
            Image(systemName: "star.slash.fill")
                .font(.system(size: 48))
                .foregroundStyle(.yellow)
            Text("You have no favorite channels")
                .font(.headline)
                .foregroundStyle(.guideForegroundNoFocus)
            Text("Turn off the Favorites Only filter, then add some channels as your favorites by tapping the star icon.")
                .font(.subheadline)
                .foregroundStyle(.guideForegroundNoFocus)
            
            Button {
                swiftDataController.showFavoritesOnly = false
            } label: {
                Text("Turn Off Favorites Only")
                    .font(.headline)
            }
            .padding(.top, 20)
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity)
        .frame(maxHeight: .infinity)
        .padding(40)
#if os(tvOS)
        .focusSection()
#endif
        .background(Color.clear)
        // Counts how often the no favorites screen is seen, on all platforms (the Guide itself logs "guide").
        .trackScreen(.guideEmpty)
    }
}

#Preview {
    NoChannelsFavorites()
}
