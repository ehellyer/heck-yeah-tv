//
//  GuidePresentation.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 12/15/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import SwiftUI

/// What the guide says and which colors it uses, worked out in one place.
///
/// Shared by the SwiftUI guide (iOS, macOS) and the UIKit guide (tvOS), so both show the same text ("Started 5:00 PM",
/// "S03E12 · Title", ruler labels…) and pick the same `GuideColors` for the same state.  UIKit converts the colors with
/// `UIColor(_:)`.
///
/// Functions that read a `Channel` are main actor (as the channel's properties are); the rest work anywhere.
enum GuidePresentation {

    //MARK: - Program blocks

    /// The title of a row with no guide information.
    static let noGuideTitle = "No guide information"

    /// True when `program` started before the timeline's left edge, so the block is cut off there.
    static func startedEarlier(_ program: ProgramSlot, origin: Date) -> Bool {
        return program.startTime < origin
    }

    /// "‹ Title" for a program cut off at the timeline's left edge, else the title.
    static func blockTitle(_ program: ProgramSlot, origin: Date) -> String {
        return startedEarlier(program, origin: origin) ? "‹ \(program.title)" : program.title
    }

    /// "Started 5:00 PM" for a program cut off at the timeline's left edge, else "7:30 – 8:00".
    static func blockSubtitle(_ program: ProgramSlot, origin: Date) -> String {
        if startedEarlier(program, origin: origin) {
            return "Started \(program.startTime.formatted(date: .omitted, time: .shortened))"
        }
        return "\(shortTime(program.startTime)) – \(shortTime(program.endTime))"
    }

    /// "7:30" (no AM/PM; the ruler shows it).
    static func shortTime(_ date: Date) -> String {
        return date.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute())
    }

    /// The share of `program` that has aired at `now`, from 0 to 1.
    static func elapsedFraction(_ program: ProgramSlot, now: Date) -> Double {
        let total = program.endTime.timeIntervalSince(program.startTime)
        guard total > 0 else { return 0 }
        return min(max(now.timeIntervalSince(program.startTime) / total, 0), 1)
    }

    /// Whole minutes left in `program` at `now`.
    static func minutesLeft(_ program: ProgramSlot, now: Date) -> Int {
        let left = program.endTime.timeIntervalSince(max(now, program.startTime))
        return max(Int(left / 60), 0)
    }

    /// "18 min left".
    static func minutesLeftText(_ program: ProgramSlot, now: Date) -> String {
        return "\(minutesLeft(program, now: now)) min left"
    }

    /// A block's fill: the hover color (macOS), else tinted while the program is on.
    static func blockFill(isNow: Bool, isHovered: Bool = false) -> Color {
        if isHovered {
            return GuideColors.blockHover
        }
        return isNow ? GuideColors.blockNow : GuideColors.block
    }

    /// A block's outline: accent while the hero shows it, else the hover or plain stroke.
    static func blockStroke(isSelected: Bool, isHovered: Bool = false) -> Color {
        if isSelected {
            return GuideColors.accent
        }
        return isHovered ? GuideColors.blockHoverStroke : GuideColors.blockStroke
    }

    static func blockStrokeWidth(isSelected: Bool) -> CGFloat {
        return isSelected ? 2 : 1
    }

    /// "News Tonight, 7:30 to 8:00, on now".
    static func blockAccessibilityLabel(_ program: ProgramSlot, now: Date) -> String {
        let onNow = program.isAiring(at: now) ? ", on now" : ""
        return "\(program.title), \(shortTime(program.startTime)) to \(shortTime(program.endTime))\(onNow)"
    }

    /// "No guide information for KQED".
    @MainActor
    static func noGuideAccessibilityLabel(_ channel: Channel?) -> String {
        return "\(noGuideTitle) for \(channel?.title ?? "this channel")"
    }

    //MARK: - Channels

    /// The channel cell's first line: the number, or the name for channels without one (Internet TV).
    @MainActor
    static func channelCellTitle(_ channel: Channel?) -> String {
        return channel?.displayChannelNumber ?? channel?.title ?? " "
    }

    /// The channel cell's second line: the name, or "Internet TV" for channels without a number.
    @MainActor
    static func channelCellSubtitle(_ channel: Channel?) -> String {
        guard let channel else { return " " }
        return channel.displayChannelNumber == nil ? "Internet TV" : channel.title
    }

    /// The compact channel cell's only line (iPhone portrait): the number, or "IPTV".
    @MainActor
    static func compactChannelCellTitle(_ channel: Channel?) -> String {
        return channel?.displayChannelNumber ?? "IPTV"
    }

    /// "Channel 4.1, KNBC, Favorite, Now playing".
    @MainActor
    static func channelAccessibilityLabel(_ channel: Channel?, isFavorite: Bool, isPlaying: Bool) -> String {
        var parts: [String] = []
        if let number = channel?.displayChannelNumber {
            parts.append("Channel \(number)")
        }
        parts.append(channel?.title ?? "Channel")
        if isFavorite { parts.append("Favorite") }
        if isPlaying { parts.append("Now playing") }
        return parts.joined(separator: ", ")
    }

    /// The hero's channel line: "4.1  KNBC", or the name alone.  `nil` without a channel.
    @MainActor
    static func channelLabel(_ channel: Channel?) -> String? {
        guard let channel else { return nil }
        if let number = channel.displayChannelNumber {
            return "\(number)  \(channel.title)"
        }
        return channel.title
    }

    //MARK: - Hero

    /// "S03E12 · Episode Title", either part alone, or `nil` when the program has neither.
    static func episodeText(_ program: ProgramSlot) -> String? {
        let parts = [program.episodeNumber, program.episodeTitle]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { not($0.isEmpty) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// "7:30 PM – 8:00 PM · News", with the day in front when it isn't today.
    static func metaText(_ program: ProgramSlot) -> String {
        var times = "\(program.startTime.formatted(date: .omitted, time: .shortened)) – \(program.endTime.formatted(date: .omitted, time: .shortened))"
        if not(Calendar.current.isDateInToday(program.startTime)) {
            times = "\(program.startTime.formatted(.dateTime.weekday(.abbreviated))) \(times)"
        }
        if let genre = program.genre, not(genre.isEmpty) {
            return "\(times) · \(genre)"
        }
        return times
    }

    /// The hero clock: "6:42 PM".
    static func clockText(_ now: Date) -> String {
        return now.formatted(date: .omitted, time: .shortened)
    }

    /// Under the hero clock: "Saturday, December 12".
    static func clockDateText(_ now: Date) -> String {
        return now.formatted(.dateTime.weekday(.wide).month(.wide).day())
    }

    //MARK: - Time ruler

    /// True for a mark on the hour (bold label, taller tick).
    static func isHourMark(_ mark: Date) -> Bool {
        return Calendar.current.component(.minute, from: mark) == 0
    }

    /// "7:00 PM" on the hour, "7:30" on the half hour, and the weekday at midnight.
    static func rulerLabel(for mark: Date) -> String {
        let isHour = isHourMark(mark)
        if isHour, Calendar.current.component(.hour, from: mark) == 0 {
            return mark.formatted(.dateTime.weekday(.abbreviated).hour().minute())
        }
        if isHour {
            return mark.formatted(.dateTime.hour().minute())
        }
        return shortTime(mark)
    }

    /// The ruler's corner: "Sat, Dec 12".
    static func rulerDateText(_ now: Date) -> String {
        return now.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    /// "Current time 6:42 PM".
    static func nowPillAccessibilityLabel(_ now: Date) -> String {
        return "Current time \(clockText(now))"
    }

    /// The tick under a half-hour mark: its height as a share of the ruler's height, and its opacity.
    static func rulerTick(isHour: Bool) -> (heightFraction: CGFloat, opacity: Double) {
        return isHour ? (0.3, 0.3) : (0.18, 0.18)
    }

    /// Smallest x (from the grid's leading edge) for the center of the red current-time pill, so the pill stays clear
    /// of the pinned channel column while its line is still in view.
    static func nowPillMinimumCenterX(channelColumnWidth: CGFloat, pillWidth: CGFloat) -> CGFloat {
        return channelColumnWidth + pillWidth / 2 + 2
    }
}

/// The guide's Hold Select (tvOS), long-press (iOS) and right-click (macOS) menu items, in menu order.  Both guides
/// build their menus from these, so the titles and symbols match.
enum GuideMenuItem {
    case watch(channelTitle: String?)
    case favorite(isFavorite: Bool)
    /// Only for a program block.
    case programDetails
    /// After a divider.
    case jumpToNow

    var title: String {
        switch self {
            case .watch(let channelTitle):
                return "Watch \(channelTitle ?? "Channel")"
            case .favorite(let isFavorite):
                return isFavorite ? "Remove from Favorites" : "Add to Favorites"
            case .programDetails:
                return "Program Details…"
            case .jumpToNow:
                return "Jump to Now"
        }
    }

    var systemImage: String {
        switch self {
            case .watch:
                return "play.fill"
            case .favorite(let isFavorite):
                return isFavorite ? "star.slash" : "star"
            case .programDetails:
                return "info.circle"
            case .jumpToNow:
                return "clock"
        }
    }
}
