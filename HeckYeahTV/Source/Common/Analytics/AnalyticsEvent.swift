//
//  AnalyticsEvent.swift
//  HeckYeahTV
//
//  Created by Ed Hellyer on 4/17/26.
//  Copyright © 2026 Hellyer Multimedia. All rights reserved.
//

import Foundation

/// Every analytics event the app can send, strongly typed so nobody fat-fingers `"chanel_veiwed"` into Firebase.
/// New event?  Add it here, give it a `name` and its `parameters`, and the compiler nags you about the rest.
enum AnalyticsEvent: Sendable {
    
    // MARK: - Channel Events
    
    /// The user picked a channel to watch, and from which screen.  Boot-time auto picks don't count; we only track humans.
    case channelViewed(channelId: String, channelName: String, screenName: ScreenName)
    
    /// A channel earned a gold star.
    case channelFavorited(channelId: String, channelName: String)
    
    /// A channel lost its gold star.  Harsh, but fair.
    case channelUnfavorited(channelId: String, channelName: String)
    
    // MARK: - Tuner Events
    
    /// A brand-new HDHomeRun showed up, plus how many channels it brought to the party.  Old friends rejoining don't count.
    case tunerDiscovered(deviceId: String, deviceName: String, channelCount: Int)
    
    /// Found an HDHomeRun, asked it for details or its lineup, and got the silent treatment.
    case tunerConnectionFailed(deviceId: String, error: String)
    
    /// An HDHomeRun was switched into or out of the lineup (Activate/Deactivate on Tuner Details).
    case tunerToggled(deviceId: String, isEnabled: Bool)
    
    // MARK: - Import/Refresh Events
    
    /// The user hit "reload IPTV channels" and waited patiently.  Probably.
    case iptvRefreshRequested(channelCount: Int, success: Bool)
    
    /// The user asked us to go look for tuners again, just in case one wandered in.
    case homeRunRefreshRequested(deviceCount: Int, success: Bool)
    
    // MARK: - Filter Events
    
    /// Favorites Only went on or off.  Logged by the `showFavoritesOnly` setter, so every switch counts once, whichever button did it.
    case favoritesFilterToggled(isEnabled: Bool)
    
    /// Choose Channels was narrowed to a country.  Armchair travel, IPTV edition.
    case countryFilterApplied(countryCode: String, countryName: String)
    
    /// Choose Channels was narrowed to a category.  Sports?  News?  Twelve cooking channels?  No judgment.
    case categoryFilterApplied(categoryId: String, categoryName: String)

    /// The guide was narrowed to what's on now in one category, or back to all ("all").  Logged by the `guideCategory` setter.
    case guideCategoryFilterApplied(categoryId: String)

    // MARK: - Navigation Events
    
    /// Somebody looked at a screen.  Usually sent by `.trackScreen(_:)`; the name comes from `ScreenName`.
    case screenViewed(screenName: String)
    
    // MARK: - Playback Events
    
    /// Pictures are moving.  Victory.  Once per stream, when the player first actually plays it (see `PlaybackAnalytics`).
    case playbackStarted(channelId: String, streamQuality: String)
    
    /// Pictures stopped moving, and how long they moved for.  Pauses don't stop the clock.
    case playbackStopped(channelId: String, duration: TimeInterval)
    
    /// A player gave up on the stream: `avplayer_fallback: <reason>` (off to VLC) or `vlc_unplayable` (the end of the road).
    case playbackError(channelId: String, error: String)
    
    // MARK: - Subtitle Events
    
    /// Subtitles on.  For the hard of hearing, the noisy living room, and the mumblers on screen.
    case subtitlesEnabled(channelId: String, trackName: String)
    
    /// Subtitles off.  Back to reading lips.
    case subtitlesDisabled(channelId: String)
    
    /// Swapped one subtitle track for another.  Same show, different words.
    case subtitleTrackChanged(channelId: String, trackName: String)
    
    // MARK: - Audio Track Events
    
    /// Picked a different audio track: another language, or the commentary nobody asked for.
    case audioTrackChanged(channelId: String, trackName: String)
    
    // MARK: - Bundle Events
    
    /// A brand new channel bundle is born.  Mazel tov.
    case bundleCreated(bundleName: String, channelCount: Int)
    
    /// A channel bundle has left the building.
    case bundleDeleted(bundleName: String, channelCount: Int)
    
    /// Switched to a different bundle, i.e. a whole different guide.
    case bundleSwitched(bundleName: String, channelCount: Int)
    
    /// A channel made the cut for a bundle.
    case channelAddedToBundle(channelId: String, channelName: String, bundleName: String)
    
    /// A channel got voted off the bundle.
    case channelRemovedFromBundle(channelId: String, channelName: String, bundleName: String)
    
    /// Add All in Choose Channels: every channel in the results went into the bundle.  `categoryId` is `nil` for every category.
    case channelsBulkAdded(count: Int, countryCode: String, categoryId: String?)
    
    /// Remove in Choose Channels: the results that were in the bundle came out.  `categoryId` is `nil` for every category.
    case channelsBulkRemoved(count: Int, countryCode: String, categoryId: String?)
    
    /// A source (a tuner, or Internet TV) was switched on or off for one bundle in the bundle editor.
    case bundleSourceToggled(providerType: ChannelProviderType, isIncluded: Bool)
    
    // MARK: - Settings Events
    
    /// Use Internet TV went on or off, for every bundle.  The channels are hidden, not deleted.
    case internetTVToggled(isEnabled: Bool)
    
    /// Contact Support in About.  Somebody needs a hand.
    case supportContacted
    
    // MARK: - Event Properties
    
    /// The snake_case event name Firebase sees.  Rename one and last month's charts stop making sense, so don't.
    var name: String {
        switch self {
            // Channel Events
            case .channelViewed: return "channel_viewed"
            case .channelFavorited: return "channel_favorited"
            case .channelUnfavorited: return "channel_unfavorited"
                
            // Tuner Events
            case .tunerDiscovered: return "tuner_discovered"
            case .tunerConnectionFailed: return "tuner_connection_failed"
            case .tunerToggled: return "tuner_toggled"
                
            // Import/Refresh Events
            case .iptvRefreshRequested: return "iptv_refresh_requested"
            case .homeRunRefreshRequested: return "homerun_refresh_requested"
                
            // Filter Events
            case .favoritesFilterToggled: return "favorites_filter_toggled"
            case .countryFilterApplied: return "country_filter_applied"
            case .categoryFilterApplied: return "category_filter_applied"
            case .guideCategoryFilterApplied: return "guide_category_filter_applied"
                
            // Navigation Events
            case .screenViewed: return "screen_viewed"
                
            // Playback Events
            case .playbackStarted: return "playback_started"
            case .playbackStopped: return "playback_stopped"
            case .playbackError: return "playback_error"
                
            // Subtitle Events
            case .subtitlesEnabled: return "subtitles_enabled"
            case .subtitlesDisabled: return "subtitles_disabled"
            case .subtitleTrackChanged: return "subtitle_track_changed"
                
            // Audio Track Events
            case .audioTrackChanged: return "audio_track_changed"
                
            // Bundle Events
            case .bundleCreated: return "bundle_created"
            case .bundleDeleted: return "bundle_deleted"
            case .bundleSwitched: return "bundle_switched"
            case .channelAddedToBundle: return "channel_added_to_bundle"
            case .channelRemovedFromBundle: return "channel_removed_from_bundle"
            case .channelsBulkAdded: return "channels_bulk_added"
            case .channelsBulkRemoved: return "channels_bulk_removed"
            case .bundleSourceToggled: return "bundle_source_toggled"
                
            // Settings Events
            case .internetTVToggled: return "internet_tv_toggled"
            case .supportContacted: return "support_contacted"
        }
    }
    
    /// The details that ride along with the event, snake_case keys and all.
    var parameters: [String: Any] {
        switch self {
            // Channel Events
            case .channelViewed(let id, let name, let screenName):
                return [
                    "channel_id": id,
                    "channel_name": name,
                    "screen_name": screenName.rawValue
                ]
                
            case .channelFavorited(let id, let name),
                    .channelUnfavorited(let id, let name):
                return [
                    "channel_id": id,
                    "channel_name": name
                ]
                
            // Tuner Events
            case .tunerDiscovered(let deviceId, let deviceName, let channelCount):
                return [
                    "device_id": deviceId,
                    "device_name": deviceName,
                    "channel_count": channelCount
                ]
                
            case .tunerConnectionFailed(let deviceId, let error):
                return [
                    "device_id": deviceId,
                    "error": error
                ]
                
            case .tunerToggled(let deviceId, let isEnabled):
                return [
                    "device_id": deviceId,
                    "is_enabled": isEnabled
                ]
                
            // Import/Refresh Events
            case .iptvRefreshRequested(let channelCount, let success):
                return [
                    "channel_count": channelCount,
                    "success": success
                ]
                
            case .homeRunRefreshRequested(let deviceCount, let success):
                return [
                    "device_count": deviceCount,
                    "success": success
                ]
                
            // Filter Events
            case .favoritesFilterToggled(let isEnabled):
                return ["is_enabled": isEnabled]
                
            case .countryFilterApplied(let code, let name):
                return [
                    "country_code": code,
                    "country_name": name
                ]
                
            case .categoryFilterApplied(let id, let name):
                return [
                    "category_id": id,
                    "category_name": name
                ]

            case .guideCategoryFilterApplied(let id):
                return ["category_id": id]

            // Navigation Events
            case .screenViewed(let screenName):
                return ["screen_name": screenName]
                
            // Playback Events
            case .playbackStarted(let channelId, let quality):
                return [
                    "channel_id": channelId,
                    "stream_quality": quality
                ]
                
            case .playbackStopped(let channelId, let duration):
                return [
                    "channel_id": channelId,
                    "duration_seconds": Int(duration)
                ]
                
            case .playbackError(let channelId, let error):
                return [
                    "channel_id": channelId,
                    "error": error
                ]
                
            // Subtitle Events
            case .subtitlesEnabled(let channelId, let trackName),
                    .subtitleTrackChanged(let channelId, let trackName):
                return [
                    "channel_id": channelId,
                    "track_name": trackName
                ]
                
            case .subtitlesDisabled(let channelId):
                return ["channel_id": channelId]
                
            // Audio Track Events
            case .audioTrackChanged(let channelId, let trackName):
                return [
                    "channel_id": channelId,
                    "track_name": trackName
                ]
                
            // Bundle Events
            case .bundleCreated(let name, let count),
                    .bundleSwitched(let name, let count):
                return [
                    "bundle_name": name,
                    "channel_count": count
                ]
                
            case .bundleDeleted(let name, let count):
                return [
                    "bundle_name": name,
                    "channel_count": count
                ]
                
            case .channelAddedToBundle(let channelId, let channelName, let bundleName),
                    .channelRemovedFromBundle(let channelId, let channelName, let bundleName):
                return [
                    "channel_id": channelId,
                    "channel_name": channelName,
                    "bundle_name": bundleName
                ]
                
            case .channelsBulkAdded(let count, let countryCode, let categoryId),
                    .channelsBulkRemoved(let count, let countryCode, let categoryId):
                // Firebase drops nil values, so every category is sent as "all".
                return [
                    "count": count,
                    "country_code": countryCode,
                    "category_id": categoryId ?? "all"
                ]
                
            case .bundleSourceToggled(let providerType, let isIncluded):
                return [
                    "provider_type": providerType.rawValue,
                    "is_included": isIncluded
                ]
                
            // Settings Events
            case .internetTVToggled(let isEnabled):
                return ["is_enabled": isEnabled]
                
            case .supportContacted:
                return [:]
        }
    }
}

// MARK: - Supporting Types

/// Where the user was when something happened.  Sent as `screen_name` by `screen_viewed` and `channel_viewed`.
/// Raw values are snake_case and live forever in the analytics, so pick names like you'd pick a tattoo.
enum ScreenName: String, Sendable {
    /// The channel guide, on every platform.  The main event.
    case guide = "guide"
    /// The "You have no favorite channels" screen: Favorites Only is on and nothing's been starred.  Awkward.
    case guideEmpty = "guide_empty"
    /// "Nothing in News is on right now": a guide category filter matched no channels.
    case guideCategoryEmpty = "guide_category_empty"
    /// Recently Viewed, where channels you flipped past come to be remembered.
    case recents = "recents"
    /// The Player section (`PlayerOverlay`), on every platform.  Tracks, captions, and on iOS / macOS play, pause and volume.
    case playerControls = "player_controls"
    /// "Now Playing" picked in the tvOS sidebar: menu closes, back to the couch.
    case nowPlaying = "now_playing"
    /// The Settings root.  Where the knobs live.
    case settings = "settings"
    /// Editing a channel bundle: its name, sources and channels.  (The filters live in Choose Channels now.)
    case bundleEdit = "bundle_edit"
    /// Making a new channel bundle.  Naming it is the hard part.
    case bundleAdd = "bundle_add"
    /// One tuner's details page.  Firmware versions: thrilling stuff.
    case tunerDetails = "tuner_details"
    /// The Internet TV source: Use Internet TV, refresh, and catalog details.
    case internetTV = "internet_tv"
    /// Choose Channels: filters, the channel list, and the bulk buttons.
    case channelPicker = "channel_picker"
    /// About: version, and the way to the policy, the credits and support.
    case about = "about"
    /// The privacy policy.  Somebody actually read it.
    case privacyPolicy = "privacy_policy"
    /// The acknowledgements.  Credit where it's due.
    case acknowledgements = "acknowledgements"
    /// The full screen player while VLC is doing the heavy lifting (tuner channels, and IPTV that AVPlayer gave up on).
    case vlcPlayer = "vlc_player"
    /// The full screen player while AVPlayer is in charge (IPTV, HLS and friends).
    case avPlayer = "av_player"
}
