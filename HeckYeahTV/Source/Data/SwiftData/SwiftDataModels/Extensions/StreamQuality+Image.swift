//
//  StreamQuality+Image.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/18/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif


/// Extension that adds image generation capabilities to `StreamQuality` enum values.
///
/// Because sometimes you need a pretty badge to show off your 4K UHD glory,
/// and sometimes you're stuck with "SD" (hey, at least it's honest).
@MainActor
extension StreamQuality {

    /// Returns a template-mode image for this stream quality, because who wants to render the same badge 47 times?
    ///
    /// This computed property implements a lazy caching strategy that would make your CS professor proud:
    /// - First attempt: Check the cache like a responsible developer
    /// - Cache miss: Sigh heavily, create a fresh `StreamQualityView`, render it to an image, and stash it for next time
    /// - Unknown quality: Returns `nil` faster than you can say "404"
    ///
    /// The resulting image uses `.alwaysTemplate` rendering mode, so you can tint it to your heart's content
    /// without creating a million variations. You're welcome.
    ///
    /// - Returns: A cached `PlatformImage` ready for your UI, or `nil` if the quality is unknown
    ///           (or if the universe decides to throw a tantrum and image rendering fails).
    var image: PlatformImage? {
        let streamQuality = self
        guard streamQuality != .unknown else {
            return nil
        }
        
        // Check if we need to invalidate cache based on content size category
#if !os(macOS)
        let currentCategory = UIApplication.shared.preferredContentSizeCategory
        if Self.lastContentSizeCategory != currentCategory {
            Self.cachedImages.removeAll()
            Self.lastContentSizeCategory = currentCategory
        }
#endif
        
        var image = Self.cachedImages[streamQuality]
        // If cache-miss, create a new image and cache it.
        if image == nil {
            let view = StreamQualityView(streamQuality: self)
            
            // Force layout so Auto Layout does its thing and gives us proper bounds
#if os(macOS)
            let fittingSize = view.fittingSize
            view.frame = CGRect(origin: .zero, size: fittingSize)
            view.layoutSubtreeIfNeeded()
            let renderedImage = view.asImage()
            renderedImage.isTemplate = true
            image = renderedImage           
#else
            view.layoutIfNeeded()
            image = view.asImage().withRenderingMode(.alwaysTemplate)
#endif
            Self.cachedImages[streamQuality] = image
        }
        return image
    }
    
    /// The sacred cache where we store our precious rendered images.
    ///
    /// Built once, reused forever (or until the app terminates or Dynamic Type changes).
    private static var cachedImages: [StreamQuality: PlatformImage] = [:]
    
    /// Tracks the last content size category to detect Dynamic Type changes.
#if !os(macOS)
    private static var lastContentSizeCategory: UIContentSizeCategory = UIApplication.shared.preferredContentSizeCategory
#endif
}
