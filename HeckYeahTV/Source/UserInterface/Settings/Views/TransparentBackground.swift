//
//  TransparentBackground.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 2/11/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import UIKit
import SwiftUI

// :) Hack to make parts of SwiftUI to style the way I want it to look.  Good grief Ed, this is awful! :)
/// Clears the background of the hosting view two levels up, so a full-screen cover (iOS) or the tvOS app menu shows
/// the video behind it.  Relies on UIKit's private view nesting, so it may stop working in any OS release.
struct TransparentBackground: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        Task { @MainActor in
            view.superview?.superview?.backgroundColor = .clear
        }
        return view
    }
    func updateUIView(_ uiView: UIView, context: Context) {}
}
