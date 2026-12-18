//
//  FocusableButtonStyle.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 11/18/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// The Recents row button look: colors from `AppStyle.ChannelRow` for focused / playing, and a gentle grow on focus
/// (scaled by the button's measured size, so big buttons don't balloon).
struct FocusableButtonStyle: ButtonStyle {
    let isPlaying: Bool
    let cornerRadius: CGFloat
    let isFocused: Bool
    
    @State private var buttonSize: CGSize = .zero
    
    func makeBody(configuration: Configuration) -> some View {
        
        let foregroundColor: Color = AppStyle.ChannelRow.foregroundColor(isFocused: isFocused)
        let backgroundColor: Color = AppStyle.ChannelRow.backgroundColor(isFocused: isFocused, isPlaying: isPlaying)

        configuration.label
            .foregroundStyle(foregroundColor)  // Move this BEFORE other modifiers
            .background(
                GeometryReader { geometry in
                    Color.clear
                        .onAppear {
                            buttonSize = geometry.size
                        }
                        .onChange(of: geometry.size) { oldValue, newValue in
                            buttonSize = newValue
                        }
                }
            )
            .background(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(backgroundColor)
            )
            .scaleEffect(AppStyle.ChannelRow.scaleAmount(for: buttonSize, isFocused: isFocused))
            .animation(.easeInOut(duration: 0.2), value: isFocused)
    }
}
