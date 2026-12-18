//
//  StreamQualityView.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 9/19/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// A view that renders a stream quality badge with rounded corners and a border.
///
/// This isn't your grandma's `UILabel` - it's a fancy label *with style*.
/// Think of it as putting lipstick on a pig, except the pig is actually pretty cute
/// and the lipstick is Auto Layout constraints.
///
/// The view creates a white-bordered, rounded rectangle badge that displays
/// quality text like "SD", "HD", "4K", etc. Perfect for when you want to
/// flex about your streaming resolution.
@MainActor
class StreamQualityView: PlatformView {
    
    // MARK: - Initialization
    
    /// Creates a new stream quality badge view.
    ///
    /// Constructs a view that renders the given quality as a styled badge.
    /// The initial frame size is irrelevant since Auto Layout will resize it
    /// based on the label's intrinsic content size (as the prophecy foretold).
    ///
    /// - Parameter streamQuality: The quality level to display. Choose wisely.
    init(streamQuality: StreamQuality) {
        super.init(frame: CGRect(x: 0, y: 0, width: 50, height: 25))  // Arbitrary size, Auto Layout will fix our mistakes
        self.translatesAutoresizingMaskIntoConstraints = false
        self.clipsToBounds = false
        self.commonInit(streamQuality)
    }
    
    /// Storyboard initialization - not supported because we have standards.
    ///
    /// If you somehow manage to call this, the app will crash spectacularly
    /// with a `logFatal` message. Consider this a feature, not a bug.
    required init?(coder: NSCoder) {
        logFatal("init(coder:) has not been implemented")
    }
    
    // MARK: - Private Setup
    
    /// Sets up the view's appearance and layout constraints.
    ///
    /// Creates a label with the quality text, wraps it in a rounded rectangle border,
    /// and configures Auto Layout so everything sizes itself properly. It's like magic,
    /// but with more code and slightly less disappointment.
    ///
    /// Platform-specific styling:
    /// - **macOS**: Uses layer-backed rendering (because `NSView` is fancy)
    /// - **iOS/tvOS**: Direct layer access (because `UIView` is straightforward)
    ///
    /// - Parameter streamQuality: The quality to display in the badge.
    private func commonInit(_ streamQuality: StreamQuality) {
        
        // Create the label that will show our quality text
        let label = PlatformLabel()
        label.frame = self.bounds //Initial size
        label.translatesAutoresizingMaskIntoConstraints = false
        
        // Make font responsive to Dynamic Type
#if os(macOS)
        label.font = AppStyle.Fonts.streamQualityFont
#else
        let baseFont = AppStyle.Fonts.streamQualityFont
        let metrics = UIFontMetrics(forTextStyle: .caption1)
        label.font = metrics.scaledFont(for: baseFont)
        label.adjustsFontForContentSizeCategory = true
#endif
        
        label.textColor = PlatformColor(resource: .lightContent)
#if os(macOS)
        label.stringValue = streamQuality.name ?? ""
        label.isEditable = false
        label.isSelectable = false
        label.isBezeled = false
        label.drawsBackground = false
        label.alignment = .natural
#else
        label.text = streamQuality.name
#endif
        // Set up Auto Layout constraints - padding of 5pt horizontal, 3pt vertical
        // because we're not animals who put text right up against the border
        self.addSubview(label)
        label.leadingAnchor.constraint(equalTo: self.leadingAnchor, constant: 5).isActive = true
        self.trailingAnchor.constraint(equalTo: label.trailingAnchor, constant: 5).isActive = true
        label.topAnchor.constraint(equalTo: self.topAnchor, constant: 3).isActive = true
        self.bottomAnchor.constraint(equalTo: label.bottomAnchor, constant: 3).isActive = true
        
        // Tell Auto Layout: "You WILL respect the label's size, no negotiation"
        label.setContentCompressionResistancePriority(.required, for: .vertical)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.setContentHuggingPriority(.required, for: .vertical)
        self.setContentCompressionResistancePriority(.required, for: .vertical)
        self.setContentCompressionResistancePriority(.required, for: .horizontal)
        self.setContentHuggingPriority(.required, for: .horizontal)
        self.setContentHuggingPriority(.required, for: .vertical)

        // Style the container with rounded corners and a border
        // Same visual result on all platforms, different APIs because... reasons
        
#if os(macOS)
        if self.wantsLayer == false { self.wantsLayer = true }
        layer?.cornerRadius = 6.0
        layer?.borderWidth = 0.8
        layer?.borderColor = PlatformColor(resource: .lightContent).cgColor
        layer?.masksToBounds = false
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.contentsScale = 4.0
        layer?.allowsEdgeAntialiasing = true
        layer?.minificationFilter = .trilinear
        
#else
        layer.cornerRadius = 6.0
        layer.borderWidth = 1.0
        layer.borderColor = PlatformColor(resource: .lightContent).cgColor
        layer.masksToBounds = false
        self.backgroundColor = .clear
#endif
    }
}
