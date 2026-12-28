//
//  SharedAppState.swift
//  Heck Yeah TV
//
//  Created by Ed Hellyer on 10/7/25.
//  Copyright © 2025 Hellyer Multimedia. All rights reserved.
//

import Foundation
import Observation

/// The real `AppStateProvider`.  Properties backed by `UserDefaults` survive a relaunch (wrapped in
/// `access`/`withMutation` so they're still observable); plain stored properties start fresh every launch.
/// Previews and tests use `MockSharedAppState` instead.
@MainActor @Observable
final class SharedAppState: AppStateProvider {

    /// The app-wide instance, injected as `InjectedValues[\.sharedAppState]`.
    static var shared = SharedAppState()
    
    private init() { }
    
    /// Not saved: every launch starts playing.
    var isPlayerPaused: Bool = false
    
    var showAppMenu: Bool {
        get {
            access(keyPath: \.showAppMenu)
            return UserDefaults.showAppMenu
        }
        set {
            withMutation(keyPath: \.showAppMenu) {
                UserDefaults.showAppMenu = newValue
            }
        }
    }
    
    var showProgramDetailCarousel: ChannelProgram? = nil
    
    var selectedTab: AppSection {
        get {
            access(keyPath: \.selectedTab)
            return UserDefaults.selectedTab
        }
        set {
            withMutation(keyPath: \.selectedTab) {
                UserDefaults.selectedTab = newValue
            }
        }
    }
    
    var scanForTuners: Bool? {
        get {
            access(keyPath: \.scanForTuners)
            return UserDefaults.scanForTuners
        }
        set {
            withMutation(keyPath: \.scanForTuners) {
                UserDefaults.scanForTuners = newValue
            }
        }
    }
    
    var selectedChannelBundleId: ChannelBundleId {
        get {
            access(keyPath: \.selectedChannelBundleId)
            return UserDefaults.selectedChannelBundleId
        }
        set {
            withMutation(keyPath: \.selectedChannelBundleId) {
                UserDefaults.selectedChannelBundleId = newValue
            }
        }
    }
    
    var dateLastHomeRunChannelProgramFetch: Date? {
        get {
            access(keyPath: \.dateLastHomeRunChannelProgramFetch)
            return UserDefaults.dateLastHomeRunChannelProgramFetch
        }
        set {
            withMutation(keyPath: \.dateLastHomeRunChannelProgramFetch) {
                UserDefaults.dateLastHomeRunChannelProgramFetch = newValue
            }
        }
    }
    
    var dateLastIPTVChannelFetch: Date? {
        get {
            access(keyPath: \.dateLastIPTVChannelFetch)
            return UserDefaults.dateLastIPTVChannelFetch
        }
        set {
            withMutation(keyPath: \.dateLastIPTVChannelFetch) {
                UserDefaults.dateLastIPTVChannelFetch = newValue
            }
        }
    }
    
    var dateLastIPTVProgramFetch: Date? {
        get {
            access(keyPath: \.dateLastIPTVProgramFetch)
            return UserDefaults.dateLastIPTVProgramFetch
        }
        set {
            withMutation(keyPath: \.dateLastIPTVProgramFetch) {
                UserDefaults.dateLastIPTVProgramFetch = newValue
            }
        }
    }
    
    var availableSubtitleTracks: [TrackItem] = []
    var selectedSubtitleTrackIndex: Int = -1
    var availableAudioTracks: [TrackItem] = []
    var selectedAudioTrackIndex: Int = -1
    
    var playerVolume: Int32 {
        get {
            access(keyPath: \.playerVolume)
            return UserDefaults.playerVolume
        }
        set {
            withMutation(keyPath: \.playerVolume) {
                UserDefaults.playerVolume = newValue
            }
        }
    }
    
    var preMutedVolume: Int32? = nil
    var isReloadingIPTV: Bool = false
    var isReloadingHomeRun: Bool = false
    var isReloadingEPG: Bool = false
    var epgLoadStatus: String? = nil
    var newTunerPromptProviderIds: [ChannelProviderId] = []
    
    var isFirstLaunch: Bool {
        get {
            access(keyPath: \.isFirstLaunch)
            return UserDefaults.isFirstLaunch
        }
    }
}
