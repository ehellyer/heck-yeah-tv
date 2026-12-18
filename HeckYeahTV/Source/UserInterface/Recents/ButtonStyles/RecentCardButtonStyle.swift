//
//  RecentCardButtonStyle.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/18/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// The Recents card button: Liquid Glass tinted with the guide's channel cell colors, so the video shows through.
///
/// - tvOS focus: solid white with a shadow, lifted 5%, like the guide's focused channel cell.  (A custom style also
///   turns off the default tvOS focus effect.)
/// - macOS hover: the guide block's blue hover outline.
/// - iOS: interactive glass, which reacts to touch.
struct RecentCardButtonStyle: ButtonStyle {
    
    let isPlaying: Bool
    let isFocused: Bool
    let metrics: RecentsMetrics
    
    func makeBody(configuration: Configuration) -> some View {
        RecentCardButtonBody(configuration: configuration, isPlaying: isPlaying, isFocused: isFocused, metrics: metrics)
    }
}

/// The style's body, a view so it can track hover.
private struct RecentCardButtonBody: View {
    
    let configuration: ButtonStyleConfiguration
    let isPlaying: Bool
    let isFocused: Bool
    let metrics: RecentsMetrics
    
    @State private var isHovered = false
    
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: metrics.cornerRadius)
        
        configuration.label
            .modifier(RecentCardBackground(isPlaying: isPlaying, isFocused: isFocused, shape: shape))
            .overlay {
                if isHovered && not(isFocused) {
                    shape.strokeBorder(GuideColors.blockHoverStroke, lineWidth: 1)
                }
            }
            .contentShape(shape)
            .shadow(color: isFocused ? .shadow : .clear, radius: 18, y: 12)
            .scaleEffect(scale(isPressed: configuration.isPressed))
            .animation(.easeOut(duration: 0.15), value: isFocused)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
#if !os(tvOS)
            .onHover { isHovered = $0 }
#endif
    }
    
    private func scale(isPressed: Bool) -> CGFloat {
        if isFocused {
            return metrics.focusScale
        }
        return isPressed ? 0.98 : 1
    }
}

/// White when focused (tvOS), glass otherwise.  (A modifier, because the two backgrounds are different kinds.)
private struct RecentCardBackground: ViewModifier {
    
    let isPlaying: Bool
    let isFocused: Bool
    let shape: RoundedRectangle
    
    func body(content: Content) -> some View {
        if isFocused {
            content.background(shape.fill(Color.focusedBackground))
        } else {
            content.glassEffect(glass, in: shape)
        }
    }
    
    private var glass: Glass {
        let tinted = Glass.regular.tint(RecentsPresentation.glassTint(isPlaying: isPlaying))
#if os(iOS)
        return tinted.interactive()
#else
        return tinted
#endif
    }
}
