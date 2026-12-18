//
//  CrossPlatformControllerRepresentable.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 9/24/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//


import SwiftUI

/// Write a view controller representable once, run it on UIKit and AppKit.  Implement the `…ViewController` methods
/// and the extensions below forward the platform's `UI…`/`NS…` calls to them.
@MainActor
protocol CrossPlatformControllerRepresentable: PlatformViewControllerRepresentable {
    
    func makeViewController(context: Context) -> PlatformViewController
    
    func updateViewController(_ viewController: PlatformViewController, context: Context)
    
    static func dismantleViewController(_ viewController: PlatformViewController, coordinator: Coordinator)
}

#if canImport(UIKit)
//MARK: - UIKit forwarding
extension CrossPlatformControllerRepresentable where PlatformViewController == UIViewController {
    
    func makeUIViewController(context: Context) -> PlatformViewController {
        return makeViewController(context: context)
    }
    
    func updateUIViewController(_ uiViewController: PlatformViewController, context: Context) {
        return updateViewController(uiViewController, context: context)
    }
    
    static func dismantleUIViewController(_ uiViewController: UIViewController, coordinator: Coordinator) {
        dismantleViewController(uiViewController, coordinator: coordinator)
    }
}
#elseif canImport(AppKit)
//MARK: - AppKit forwarding
extension CrossPlatformControllerRepresentable where PlatformViewController == NSViewController {
    
    func makeNSViewController(context: Context) -> PlatformViewController {
        return makeViewController(context: context)
    }
    
    func updateNSViewController(_ nsViewController: PlatformViewController, context: Context) {
        return updateViewController(nsViewController, context: context)
    }
    
    static func dismantleNSViewController(_ nsViewController: NSViewController, coordinator: Coordinator) {
        dismantleViewController(nsViewController, coordinator: coordinator)
    }
}
#endif
