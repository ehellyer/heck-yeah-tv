//
//  PreviewDetector.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 1/3/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// Tells code whether it's running in an Xcode preview, so it can skip real network and playback work.
enum PreviewDetector {
    /// True inside an Xcode preview (DEBUG builds only; release builds are never in a preview).
    static var isRunningInPreview: Bool {
#if DEBUG
        return ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
#else
        return false
#endif
    }
}

