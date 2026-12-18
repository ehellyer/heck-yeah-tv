//
//  AppStyle.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 11/5/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// Sizes and fonts for the older screens (splash, channel name rows, program carousel), per platform.  The guide uses
/// `GuideMetrics` and `GuideColors`, Recents `RecentsMetrics`, and Settings `SettingsStyle`.
@MainActor
struct AppStyle {

    /// The space around each app menu screen on macOS (see MenuPickerView).
    static let macMenuPadding: CGFloat = 16
    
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
    
    /// `ChannelName` and `ChannelViewSubTitle` (Settings channel rows, program carousel).
    @MainActor
    struct ChannelView {
#if os(tvOS)
        static let logoFrame: CGFloat = 70
        static let internalHorizontalPadding: CGFloat = 15
        static let countryFlagSize = CGSize(width: 30, height: 20)
#else
        static let logoFrame: CGFloat = 60
        static let internalHorizontalPadding: CGFloat = 15
        static let countryFlagSize = CGSize(width: 20, height: 13)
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
    struct Fonts {

        static let gridRowFont: Font = {
#if os(tvOS)
            .subheadline
#else
            .body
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
///
/// The values live in ColorAssets.xcassets (the Guide folder), each with an Increase Contrast variant.  UIKit code
/// uses the generated `UIColor(resource:)` symbols directly, so the colors still resolve for the view's traits.
enum GuideColors {
    static let surface = Color(.guideSurface)
    static let ruler = Color(.guideRuler)
    static let channelCell = Color(.guideChannelCell)
    static let channelCellPlaying = Color(.guideChannelCellPlaying)
    static let playingRow = Color(.guidePlayingRow)
    static let block = Color(.guideBlock)
    static let blockStroke = Color(.guideBlockStroke)
    static let blockNow = Color(.guideBlockNow)
    static let blockHover = Color(.guideBlockHover)
    static let blockHoverStroke = Color(.guideBlockHoverStroke)
    static let noGuideBlock = Color(.guideNoGuideBlock)
    static let badge = Color(.guideBadge)
    /// Progress bars, the outline of the block the hero band shows, and the tint (icons, switches, links) in Settings.
    static let accent = Color(.guideAccent)
    /// The now line and time pill, and delete and offline in Settings.
    static let nowLine = Color(.guideNowLine)
    static let star = Color(.guideStar)
    static let text = Color(.guideText)
    static let secondaryText = Color(.guideSecondaryText)
    /// Secondary text on a white focused card (tvOS); the primary text there is `surface`.
    static let focusedSecondaryText = Color(.guideFocusedSecondaryText)

    /// Jump to Now and other ruler buttons: neutral, so they don't read as the red time pill.
    static let rulerButton = Color(.guideRulerButton)
    static let rulerButtonStroke = Color(.guideRulerButtonStroke)

    /// The hero band's round icon buttons (favorite, menu, close).
    static let heroButton = Color(.guideHeroButton)
    static let heroButtonStroke = Color(.guideHeroButtonStroke)
}
