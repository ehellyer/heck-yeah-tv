//
//  PlayerDebugInfo.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 11/27/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

#if DEBUG

import Foundation
import Observation

/// DEBUG only: the players' live gossip, for `PlayerDebugPanel`.
///
/// `UnifiedPlayerView` publishes which player it chose and why.  `AVPlaybackController` and `SwiftVLCPlaybackController`
/// publish their watchdog state and stream information about once per second (on each watchdog patrol), and on state changes.
@MainActor
@Observable
final class PlayerDebugInfo {
    
    static let shared = PlayerDebugInfo()
    
    private init() {}
    
    /// UserDefaults key remembering whether the debug panel is shown.  (Toggled by the ladybug button in `PlayerOverlay`)
    static let panelVisibleKey = "debugShowPlayerPanel"
    
    /// Which of the two players currently has the stage.  The raw value is what the panel prints.
    enum ActivePlayer: String {
        case avPlayer = "AVPlayer"
        case vlc = "VLC (SwiftVLC)"
    }
    
    // MARK: - UnifiedPlayerView decision
    
    /// The player `UnifiedPlayerView` is currently showing.
    var activePlayer: ActivePlayer = .vlc
    
    /// Why `UnifiedPlayerView` chose `activePlayer`.
    var selectionReason: String = ""
    
    /// Number of IPTV stream URLs AVPlayer failed to play this session.  (They play through VLC instead)
    var avPlayerFailedURLCount: Int = 0
    
    /// The most recent AVPlayer failure that caused a fallback to VLC.
    var lastAVPlayerFailure: String?
    
    // MARK: - Player state
    
    /// AVPlayer watchdog and stream lines.
    var avPlayerLines: [DebugLine] = []
    var avPlayerUpdatedAt: Date?
    
    /// SwiftVLC watchdog and stream lines.
    var vlcLines: [DebugLine] = []
    var vlcUpdatedAt: Date?
}

/// One "label: value" row in the debug panel.
struct DebugLine: Identifiable, Hashable {
    let label: String
    let value: String
    var isWarning: Bool = false
    
    var id: String { label }
    
    init(_ label: String, _ value: String, isWarning: Bool = false) {
        self.label = label
        self.value = value
        self.isWarning = isWarning
    }
}

/// Formatting helpers shared by the debug publishers.
enum DebugFormat {
    
    /// Seconds with one decimal, e.g. "2.5".
    static func seconds(_ value: TimeInterval) -> String {
        String(format: "%.1f", value)
    }
    
    /// Bits per second as "3.42 Mb/s".
    static func bitrate(bitsPerSecond: Double) -> String {
        guard bitsPerSecond > 0 else { return "-" }
        return String(format: "%.2f Mb/s", bitsPerSecond / 1_000_000)
    }
    
    /// Kilobits per second (libVLC statistics) as "3.42 Mb/s".
    static func bitrate(kilobitsPerSecond: Float) -> String {
        bitrate(bitsPerSecond: Double(kilobitsPerSecond) * 1_000)
    }
    
    /// Bytes as "12.3 MB" (binary megabytes, 1,048,576 bytes each).
    static func megabytes(_ bytes: UInt64) -> String {
        String(format: "%.1f MB", Double(bytes) / 1_048_576)
    }
    
    /// A FourCC media subtype (e.g. 'avc1') as text.
    static func fourCC(_ value: UInt32) -> String {
        let bytes = [24, 16, 8, 0].map { UInt8((value >> $0) & 0xFF) }
        guard bytes.allSatisfy({ $0 >= 0x20 && $0 < 0x7F }) else { return String(format: "0x%08X", value) }
        return String(decoding: bytes, as: UTF8.self)
    }
}

#endif
