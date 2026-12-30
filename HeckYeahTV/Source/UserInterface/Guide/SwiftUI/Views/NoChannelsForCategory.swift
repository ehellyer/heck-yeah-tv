//
//  NoChannelsForCategory.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/29/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// The guide's empty state when a category filter matches nothing on now: a TV with a filter on its screen, and a
/// button to show every category again.
struct NoChannelsForCategory: View {

    let category: ProgramCategory

    @State private var swiftDataController: BaseSwiftDataController = InjectedValues[\.swiftDataController]

    var body: some View {
        VStack(spacing: 15) {
            Image(systemName: "tv")
                .font(.system(size: 64, weight: .light))
                .foregroundStyle(.lightContent)
                .overlay {
                    // On the TV's screen, a little above center (the stand takes the bottom of the symbol).
                    Image(systemName: "line.3.horizontal.decrease")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(GuideColors.accent)
                        .offset(y: -4)
                }
                .accessibilityHidden(true)
            Text("Nothing in \(category.displayName) is on right now")
                .font(.headline)
                .foregroundStyle(.lightContent)
                .multilineTextAlignment(.center)
            Text("Choose another category, or show every channel.")
                .font(.subheadline)
                .foregroundStyle(.lightContent)
                .multilineTextAlignment(.center)

            Button {
                swiftDataController.guideCategory = nil
            } label: {
                Text("Show All Categories")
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
        .trackScreen(.guideCategoryEmpty)
    }
}

#Preview {
    InjectedValues[\.analytics] = MockAnalyticsService()
    InjectedValues[\.swiftDataController] = MockSwiftDataController()

    return NoChannelsForCategory(category: .travel)
        .background(GuideColors.surface)
}
