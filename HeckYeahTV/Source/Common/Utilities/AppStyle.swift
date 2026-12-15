//
//  AppStyle.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 11/5/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

@MainActor
struct AppStyle {

    /// The space around each app menu screen on macOS (see MenuPickerView).
    static let macMenuPadding: CGFloat = 16
    
    static var cornerRadius: CGFloat {
        return 20
    }
    
#if os(tvOS)
    static let rowHeight : CGFloat = 110
#else
    static let rowHeight : CGFloat = 70
#endif
    
    @MainActor
    struct BootSplashScreen {
#if os(tvOS)
        static let titleFontSize: CGFloat =  120
        static let subtitleFontSize: CGFloat =  50
        static let imageFrame: CGFloat = 200
#elseif os(iOS)
        static let titleFontSize: CGFloat =  UIDevice.current.userInterfaceIdiom == .pad ? 80 : 50
        static let subtitleFontSize: CGFloat =  UIDevice.current.userInterfaceIdiom == .pad ? 40 : 24
        static let imageFrame: CGFloat = 100
#elseif os(macOS)
        static let titleFontSize: CGFloat =  80
        static let subtitleFontSize: CGFloat =  32
        static let imageFrame: CGFloat = 100
#else
        static let titleFontSize: CGFloat =  90
        static let subtitleFontSize: CGFloat =  40
        static let imageFrame: CGFloat = 100
#endif
        
    }
    
    @MainActor
    struct FavoritesView {
#if os(tvOS)
        static let width: CGFloat = 100
        static let scaleEffect: CGFloat = 1.2
        static let height : CGFloat = AppStyle.rowHeight
        static let internalHorizontalPadding: CGFloat = 15
        static let internalVerticalPadding: CGFloat = 15
#else
        static let width: CGFloat = 60
        static let scaleEffect: CGFloat = 1.5
        static let height : CGFloat = AppStyle.rowHeight
        static let internalHorizontalPadding: CGFloat = 15
        static let internalVerticalPadding: CGFloat = 15
#endif
    }
    
    @MainActor
    struct ChannelView {
#if os(tvOS)
        static let minWidth: CGFloat = 420
        static let height: CGFloat = AppStyle.rowHeight
        static let logoFrame: CGFloat = 70
        static let internalHorizontalPadding: CGFloat = 15
        static let internalVerticalPadding: CGFloat = 15
        static let favButtonTrailing: CGFloat = 25
        static let countryFlagSize = CGSize(width: 30, height: 20)
#else
        static let minWidth: CGFloat = 300
        static let height : CGFloat = AppStyle.rowHeight
        static let logoFrame: CGFloat = 60
        static let internalHorizontalPadding: CGFloat = 15
        static let internalVerticalPadding: CGFloat = 15
        static let favButtonTrailing: CGFloat = 15
        static let countryFlagSize = CGSize(width: 20, height: 13)
#endif
    }
    
    @MainActor
    struct ProgramView {
#if os(tvOS)
        static let internalHorizontalPadding: CGFloat = 15
        static let internalVerticalPadding: CGFloat = 15
        static let width: CGFloat = 320
        static let height : CGFloat = AppStyle.rowHeight
        static let programSpacing: CGFloat = 15
#else
        static let internalHorizontalPadding: CGFloat = 15
        static let internalVerticalPadding: CGFloat = 15
        static let width: CGFloat = 260
        static let height : CGFloat = AppStyle.rowHeight
        static let programSpacing: CGFloat = 15
#endif
    }

    @MainActor
    struct ProgramCarousel {
#if os(tvOS)
        static let channelNameBottomPadding: CGFloat = 40
#else
        static let channelNameBottomPadding: CGFloat = 20
#endif
    }
    
    @MainActor
    struct GuideView {
#if os(tvOS)
        static let programSpacing: CGFloat = 35
        static let rowSpacing: CGFloat = 15
#else
        static let programSpacing: CGFloat = 15
        static let rowSpacing: CGFloat = 10
#endif
        
        private static let focusGrowth: CGFloat = 5 // Fixed pixel growth
        
        static func scaleAmount(for size: CGSize, isFocused: Bool) -> CGFloat {
            guard isFocused else { return 1.0 }
            let minDimension = max(size.width, 1.0)
            let scaleFactor = (minDimension + focusGrowth) / minDimension
            return scaleFactor
        }
        
        static func foregroundColor(isFocused: Bool) -> Color {
            if isFocused {
                return .guideForegroundFocused
            } else {
                return .guideForegroundNoFocus
            }
        }
        
        static func backgroundColor(isFocused: Bool, isPlaying: Bool, isProgramNow: Bool) -> Color {
            if isProgramNow {
                return .programNowPlayingBackground
            } else if isFocused {
                return .guideBackgroundFocused
            } else {
                return isPlaying ? .guideSelectedChannelBackground : .guideBackgroundNoFocus
            }
        }
    }
    
    @MainActor
    struct Fonts {
        
        static let programViewFont: Font = {
#if os(tvOS)
            .subheadline
#else
            .subheadline
#endif
        }()
        
        static let gridRowFont: Font = {
#if os(tvOS)
            .subheadline
#else
            .body
#endif
        }()
        
        static let titleFont: PlatformFont = {
#if os(tvOS)
            .systemFont(ofSize: 28, weight: .semibold)
#elseif os(iOS)
            .systemFont(ofSize: 17, weight: .semibold)
#else
            .systemFont(ofSize: 17, weight: .semibold)
#endif
        }()
        
        static let subtitleFont: PlatformFont = {
#if os(tvOS)
            .systemFont(ofSize: 24)
#elseif os(iOS)
            .systemFont(ofSize: 13)
#else
            .systemFont(ofSize: 13)
#endif
        }()
        
        static let programTimeSlotFont: PlatformFont = {
#if os(tvOS)
            .systemFont(ofSize: 23, weight: .bold)
#elseif os(iOS)
            .systemFont(ofSize: 17, weight: .bold)
#else
            .systemFont(ofSize: 17, weight: .bold)
#endif
        }()
        
        static let programTitleFont: PlatformFont = {
#if os(tvOS)
            .systemFont(ofSize: 23, weight: .regular)
#elseif os(iOS)
            .systemFont(ofSize: 17, weight: .regular)
#else
            .systemFont(ofSize: 17, weight: .regular)
#endif
        }()
        
        static let streamQualityFont: PlatformFont = {
#if os(tvOS)
            .systemFont(ofSize: 15, weight: .regular)
#elseif os(iOS)
            .systemFont(ofSize: 8, weight: .regular)
#else
            .systemFont(ofSize: 8, weight: .regular)
#endif
        }()
    }
}

/// The app's dark navy palette, from the guide redesign mock-ups.  The guide and Settings use it on every platform.
enum GuideColors {
    static let surface = Color(guideHex: 0x0B1120)
    static let ruler = Color(guideHex: 0x0C1322)
    static let channelCell = Color(guideHex: 0x121B2F)
    static let channelCellPlaying = Color(guideHex: 0x183A66)
    static let playingRow = Color(guideHex: 0x132B4D)
    static let block = Color(guideHex: 0x1A2440)
    static let blockStroke = Color(guideHex: 0x24314F)
    static let blockNow = Color(guideHex: 0x1D3B66)
    static let blockHover = Color(guideHex: 0x26365A)
    static let blockHoverStroke = Color(guideHex: 0x60A5FA)
    static let noGuideBlock = Color(guideHex: 0x141D33)
    static let badge = Color(guideHex: 0x24314F)
    /// Progress bars, the outline of the block the hero band shows, and the tint (icons, switches, links) in Settings.
    static let accent = Color(guideHex: 0x38BDF8)
    /// The now line and time pill, and delete and offline in Settings.
    static let nowLine = Color(guideHex: 0xF43F5E)
    static let star = Color(guideHex: 0xFACC15)
    static let text = Color(guideHex: 0xF1F5F9)
    static let secondaryText = Color(guideHex: 0x94A3B8)

    /// Jump to Now and other ruler buttons: neutral, so they don't read as the red time pill.
    static let rulerButton = Color.white.opacity(0.14)

    /// The hero band's round icon buttons (favorite, menu, close).
    static let heroButton = Color(guideHex: 0x1E293B)
    static let heroButtonStroke = Color(guideHex: 0x334155)
}

private extension Color {
    init(guideHex hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}
