# Heck Yeah TV

A cross-platform TV app for iOS, iPadOS, tvOS, and macOS that helps cord-cutters watch free live TV from public internet streams and over-the-air channels via HDHomeRun network tuners.

Project status: Under active development. Core features implemented, additional features in progress.

---

## Goals
- Deliver a smooth, native Apple-platform experience for free live TV
- Aggregate IPTV internet streams and HDHomeRun OTA channels into one guide
- Provide fast channel surfing with Favorites and Recents
- Offer a clean, SwiftUI-first codebase that's easy to extend
- Support multiple channel bundles for different viewing preferences, each with its own favorite channels

---

## Current Features

### Implemented ✅

**Channel Management**
- Channel bundles system for organizing channels into custom groups
- IPTV channel catalog with 10,000+ free internet channels from 180+ countries
- HDHomeRun network tuner discovery and integration
- Over-the-air (OTA) channel lineup from discovered tuners
- Manual refresh for IPTV channels and HDHomeRun devices
- Add/remove individual channels to/from bundles, or Add All / Remove everything listed in Choose Channels
- Channel providers: every source (the iptv-org catalog, each HDHomeRun tuner) is a `ChannelProvider`, linked to the bundles that use it
- Enable/disable tuners for inclusion in bundles
- New tuner prompt: when a new tuner shows up, the app asks whether to add it to every bundle (or Not Now)
- Empty state views with contextual messaging
- Automatic cleanup of orphaned channels when devices are removed (bundle entries and favorites stay, and relink when the channel comes back)

**Filtering & Organization**
- Country-based filtering with flag icons
- Category-based filtering in Choose Channels (news, sports, movies, etc.), using the app's fixed `ProgramCategory` list
- Search term filtering for channel names
- Favorites Only toggle (in the app menu)
- Guide category filter (in the app menu): only channels with something in that category on now. Picking the current category again clears it. Not saved between launches, and it turns Favorites Only off (the two are mutually exclusive). Switching bundles turns both filters off
- Recents: the last 10 channels, most recent first, for quick switching between channels far apart in the guide
- Channel bundle switching with active bundle indicator

**Playback**
- Unified player: IPTV plays in AVPlayer first, with automatic fallback to libVLC 4 (SwiftVLC) for streams AVPlayer can't play
- HDHomeRun channels play in libVLC 4 for robust MPEG-TS support
- Recovery from playback stalls at HLS ad-break discontinuities
- Audio track selection
- Closed caption/subtitle support with track selection
- Volume controls with mute functionality (iOS/macOS/tvOS)
- Stream quality indicators
- Playback watchdogs for detecting stalled and unplayable streams, with automatic reloads
- Automatic reload when audio and video drift apart on HDHomeRun streams (over 500 ms, the lip-sync has left the building)
- Graceful error handling with retry capability

**Playback on iOS** (iPhone and iPad only; the TV and the Mac stay put)
- Picture in Picture, from either player
- Background Playback setting: keep listening (or watching, in PiP) after leaving the app
- Phone calls and other audio interruptions pause playback, and it picks back up afterward if it was playing (and iOS says so)
- Now Playing info and controls on the Lock Screen and in Control Center
- `PlaybackSession` keeps all of the above consistent between AVPlayer and VLC

**User Interface**
- SwiftUI-first design across all platforms (the tvOS guide is UIKit for focus control and performance with large channel lists)
- Redesigned guide: a hero band (logo, now playing, progress, synopsis, clock), a time grid with a ruler and a live "now" line, Jump to Now, and context menus (Watch, Favorite, Program Details)
- One `GuideModel` drives both guides (SwiftUI on iOS/macOS, UIKit on tvOS), so they agree on what's on
- Redesigned Recents: a card grid in the guide's style (2 columns on iPhone in portrait, 3 everywhere else), with see-through Liquid Glass cards showing the logo, current program and progress
  - The playing channel is tinted and labeled "Playing"; selecting it just closes the menu
  - On Apple TV, focus starts on the second card (the channel you were just watching)
  - Context menu: Watch, Favorite, Program Details and Remove from Recents (removes only the history entry; not offered for the playing channel)
- Layout adapts to the screen: compact on iPhone, regular on iPad and Mac, TV-sized on Apple TV
- Player section on every platform: audio tracks, subtitles and the playback debug panel (plus play/pause and volume on iOS/macOS)
- Custom tvOS sidebar that starts hidden, with focus in the content (the system sidebar wouldn't take directions)
- Channel selection with visual feedback
- App menu auto-dismisses after a period of user inactivity
- Splash screen with first-launch messaging
- Settings screens for managing bundles, devices, and filters
- Dark mode support
- All colors live in the asset catalog (`ColorAssets.xcassets`), with Increase Contrast variants (see Colors under [Core Components](#core-components))
- Dynamic Type support
- Glass effect styling for modern UI

**Data & Persistence**
- SwiftData for local persistence
- Channel catalog with program guide integration
- Program guide data from HDHomeRun tuners
- Channels join their provider by `Channel.providerId` (a plain key, not a relationship), so 10,000-channel imports stay quick
- Channels and programs carry categories from one fixed, localizable list (`ProgramCategory`, 25 cases). iptv-org channel categories and HDHomeRun program filters are mapped in the app, and the guide service sends IPTV program categories already mapped
- `ChannelProgramRepository` serves the guide `ProgramSlot` snapshots from a background context; the main thread just paints
- Recently viewed channel history (5000 entry limit)
- Selected channel persistence across launches
- Default channel bundle seeded with default channels on fresh installs
- Automatic migration system for schema updates (see [Docs/SwiftDataSchema.md](Docs/SwiftDataSchema.md))

**Analytics & Monitoring**
- Firebase Analytics integration (collection can be toggled via `AnalyticsService`)
- Firebase Crashlytics crash reporting
- Comprehensive event tracking:
  - Screen views (Guide, Recents, Player, Settings and friends)
  - Channel viewing with source tracking
  - Bundle operations (create, delete, switch)
  - Filter usage (favorites, country, category)
  - IPTV/HomeRun refresh events
  - Subtitle and audio track changes
  - Channel add/remove from bundles
- Mock analytics implementation for previews and tests
- Type-safe event system

**Architecture & Code Quality**
- Dependency injection system for testability
- Protocol-oriented design
- Swift 6 concurrency support (async/await, actors, Sendable)
- Structured logging system
- Error handling with typed errors
- Comprehensive documentation comments

### In Progress 🚧

**Planned Features**
- AirPlay support
- ~~Mini player mode~~ ✅
- Network change detection
- Bundle copying
- ~~A service-fed EPG for every channel, not just tuners~~ ✅
- DVR functionality with AI commercial removal
- ~~Behavior settings (channel selection, watchdog timing)~~ ✅
- Mini guide overlay
- Enhanced diagnostics and logging
- ~~Channel/Program Category filtering on full guide~~ ✅
- ~~Default IPTV channel bundle for fresh installs~~ ✅

---

## Architecture

### Boot Flow
```
App Launch
    ↓
Check for channels in database
    ↓
If empty → Bootstrap (Gated UI)
    • Discover HDHomeRun tuners
    • Fetch IPTV stream metadata
    • Import channels to SwiftData
    • Create default channel bundle
    • Add default channels to the bundle
    ↓
If channels exist → Background refresh
    • Update channel catalogs
    • Refresh EPG data
    • Sync device status
    ↓
Present main UI
```

### Core Components

**Import Pipeline**
- Fetches and imports IPTV channels from iptv-org sources
- Discovers HDHomeRun devices and imports their channel lineups
- Imports HDHomeRun guide data from the HDHomeRun cloud API
- Imports IPTV guide data from the Heck Yeah TV guide service, in concurrent batches
- Concurrent import with progress tracking
- Incremental updates to avoid full catalog reloads

**Data Layer**
- Central data access and manipulation layer
- Efficient channel organization for UI performance
- SwiftData models with migration support
- Type-safe query system
- Reusable channel filtering logic
- Program repository: guide data in time windows, fetched off the main actor

**Playback**
- AVPlayer for IPTV with libVLC 4 (SwiftVLC) fallback; libVLC 4 for HDHomeRun
- Stream health monitoring (separate AVPlayer and VLC watchdogs)
- Playback state management
- Audio/subtitle track management
- Volume and mute control
- iOS `PlaybackSession`: interruptions, background playback, Now Playing and Picture in Picture
- Details in [Docs/MediaPlayback.md](Docs/MediaPlayback.md)

**Colors**
- Every color is a colorset in `SupportingFiles/ColorAssets.xcassets`, so it can be checked and changed in Xcode without touching code
- Folders group colors by feature (Guide, Recents, Settings, Menu, Player, ProgramDetails, Boot, Shared, Debug, Previews). The folders don't add a namespace, so names are unique and prefixed by feature (`GuideSurface`, `MenuBackdrop`…)
- Names describe the role, not the value (`LightContent`, `FocusedBackground`, `Shadow`), and see-through colors keep their opacity in the asset
- Every colorset has an Increase Contrast variant. Colors that replace a system color (`FavoriteStar`, `SettingsOnline`…) keep Apple's light and dark values
- Code uses the generated symbols: `Color(.guideSurface)` / `.foregroundStyle(.lightContent)` in SwiftUI and `UIColor(resource: .guideSurface)` in UIKit, so colors resolve for the current traits
- `GuideColors` (in `AppStyle.swift`) is a thin layer over the Guide folder, so the guide and Settings read the palette by name
- Exceptions: `.clear`; the hierarchical styles (`.primary`, `.secondary`, `.tertiary`), which adapt to glass and vibrancy; opacity computed at run time (ruler ticks, boot dust), which is applied to an asset color; macOS system colors that follow the user's accent color; and the DEBUG-only `Color.random`

**Analytics**
- Protocol-based analytics abstraction
- Production analytics with Firebase
- Mock implementation with thread-safe event storage for previews and tests
- Strongly-typed event system
- Automatic screen tracking

---

## Tech Stack

- **Language**: Swift 6
- **UI Framework**: SwiftUI
- **Persistence**: SwiftData with custom migration
- **Playback**: AVPlayer for IPTV (HLS), libVLC 4 via the SwiftVLC package for HDHomeRun and as the IPTV fallback
- **Concurrency**: Swift structured concurrency (async/await, Task, actors)
- **Networking**: Hellfire package (`NetworkRequest`)
- **Analytics & Crash Reporting**: Firebase Analytics and Crashlytics
- **Utilities**: Hellfire package (`JSONSerializable`)
- **Dependency Management**: Swift Package Manager

Note: libVLC provides excellent compatibility with diverse HLS/TS streams commonly used by IPTV sources.

---

## Platform Requirements

- **Xcode**: 26.0 or later
- **Platform Minimums**:
  - iOS 26+
  - tvOS 26+
  - macOS 26+
- **Dependencies** (all via Swift Package Manager):
  - [Hellfire](https://github.com/ehellyer/Hellfire) 6.x — networking (`NetworkRequest`, `HostRepository` hosts per environment) and `JSONSerializable` coding
  - [SwiftVLC](https://github.com/harflabs/SwiftVLC) 1.x — libVLC 4 playback engine
  - [Firebase iOS SDK](https://github.com/firebase/firebase-ios-sdk) 12.x — Analytics and Crashlytics

---

## Building the Project

1. **Open Project**
   ```bash
   open HeckYeahTV.xcodeproj
   ```

2. **Resolve Packages**
   - Xcode resolves the Swift packages (SwiftVLC, Hellfire, Firebase) automatically on first open

3. **Configure Signing**
   - Select a platform target (iOS, tvOS, or macOS)
   - Set your development team in signing settings

4. **Build & Run**
   - Select target device/simulator
   - Build and run (⌘R)

### Firebase Configuration

Firebase is required at launch:
- `AppDelegate` (in `LegacyAppDelegate.swift`) loads `GoogleService-Info.plist` from the app bundle and calls `FirebaseApp.configure(options:)`
- The plist lives at `HeckYeahTV/SupportingFiles/plist/Firebase/GoogleService-Info.plist`; the app stops with a fatal error if it is missing
- The injected analytics service is `FirebaseAnalyticsService` in all builds (with debug logging of events in DEBUG)
- SwiftUI previews inject `MockAnalyticsService` so preview interactions never reach Firebase

---

## Data Sources

**IPTV Streams**
- Source: iptv-org community catalog
- 10,000+ free internet channels from 180+ countries
- Metadata includes country, category, language, quality indicators
- Automatic filtering of DRM-protected and invalid streams

**HDHomeRun (Silicondust)**
- Discovers tuners on local network via UDP broadcast
- Fetches channel lineups from each device
- Integrates EPG data when available
- Supports multiple tuners simultaneously

**EPG Data**
- JSON guide from the HDHomeRun cloud API, for tuner channels (topped up when less than 6 hours remain)
- IPTV guide from the Heck Yeah TV guide service (its own backend project), matched to channels by guide id
  - Loads automatically after a health check, covers the next 48 hours, and refreshes every 3 hours
  - A load only counts as done if every batch succeeds; if the service goes away mid-load, the rest is cancelled
  - The service currently runs on a local development server only, so IPTV guide data isn't available to external testers or users until it has a public host
- Program information with title, synopsis, times, episode, original air date and categories
- Automatic cleanup of past programs

### Legal & Availability Notice
This app aggregates publicly accessible streams. Availability, stability, and rights to view content vary by provider and region. Users are responsible for complying with local laws and terms of service for each stream. The project does not host or redistribute streams.

---

## Project Structure

```
Docs/                                       # Design docs (media playback, SwiftData schema/ERD),
                                            #   acknowledgements, privacy policy
build_scripts/                              # App Store Connect deploy script
HeckYeahTVTests/                            # Unit tests
HeckYeahTVUITests/                          # UI tests
HeckYeahTV/
├── Source/
│   ├── App/
│   │   ├── Heck_Yeah_TVApp.swift          # App entry point
│   │   └── LegacyAppDelegate.swift         # AppKit/UIKit delegate (Firebase setup)
│   ├── Common/
│   │   ├── Analytics/                      # Analytics system
│   │   ├── Data/
│   │   │   ├── DataControllers/           # Attachment (image) controller
│   │   │   ├── ImportServices/            # IPTV and HDHomeRun import pipeline (channels, tuner guides)
│   │   │   │   ├── Adapters/              # Channelable protocol + DTO conformances (data transformation)
│   │   │   │   ├── DataTransferModels/    # API models (HDHomeRun, iptv-org)
│   │   │   │   ├── Enums/                 # ImportStage
│   │   │   │   ├── HDHomeRun/             # Tuner discovery, probe, controller, importer
│   │   │   │   ├── IPTV/                  # IPTV controller, data sources, importer
│   │   │   │   └── Models/                # FetchSummary, HomeRun data sources / discovery result
│   │   │   ├── LocalNetworkAuthorization/ # Local network permission check
│   │   │   ├── ProgramRepository/         # Guide program windows (background fetch, ProgramSlot)
│   │   │   ├── SharedAppState/            # Observable app state
│   │   │   └── SwiftData/                 # Persistence layer (schema, models, controllers, predicates)
│   │   ├── DependencyInjection/           # DI framework
│   │   ├── Extensions/                     # Swift extensions
│   │   ├── Logging/                        # Debug logging
│   │   ├── PlatformRepresentable/         # UIKit/AppKit representable helpers
│   │   ├── Utilities/                      # App-wide utilities
│   │   └── Views/                          # Shared views (toast)
│   └── UserInterface/                     # One folder per feature, split into type folders (Views, Models, Enums…)
│       ├── Boot/                          # Launch / first-run splash and the boot gate
│       ├── Debug/                         # Developer diagnostics views
│       ├── Guide/
│       │   ├── Shared/                    # GuideModel, metrics, timeline, hero parts (both guides)
│       │   ├── SwiftUI/                   # iOS / macOS guide
│       │   └── UIKit/                     # tvOS guide (custom grid layout)
│       ├── Menu/
│       │   ├── Activation/                # Opening the menu, and auto-closing it when idle
│       │   └── Container/                 # Menu tab view / custom tvOS sidebar
│       ├── Player/
│       │   ├── Diagnostics/               # Watchdog, debug panel, unplayable overlay
│       │   ├── Engine/                    # UnifiedPlayerView, AVPlayer and SwiftVLC (libVLC 4) players
│       │   ├── Overlay/                   # Player section: tracks, subtitles, debug panel
│       │   └── Session/                   # iOS: interruptions, background, Now Playing, PiP
│       ├── ProgramDetails/                # Program details carousel (opened from either guide)
│       ├── Recents/                       # Recents card grid (last 10 channels)
│       ├── Root/                          # Root navigation
│       ├── Settings/                      # App settings
│       └── Shared/                        # Views used by more than one feature
└── SupportingFiles/
    ├── *.xcassets                         # App icons, images, flags, and every app color (ColorAssets)
    ├── Mocking/                           # Preview/test data & mocks
    ├── NewInstallData/                    # Default channels for fresh installs
    └── plist/                             # Per-platform Info.plists, Firebase config
```

---

## Feature Status

### Completed ✅
- Guide View with no channels view and contextual messaging
- Settings View with reload IPTV channels functionality
- Enable/disable channel sources in guide
- Scan for tuners with auto-discovery option
- Include individual device channel lineups in bundles
- Remove offline tuners and cleanup orphaned channels
- Crashlytics and log file support infrastructure
- Comprehensive analytics implementation with Firebase integration
- AVPlayer-first IPTV playback with VLC fallback and ad-break stall recovery
- Migrated from VLCKit 3 (CocoaPods) to SwiftVLC (libVLC 4, Swift Package Manager)
- Auto-dismiss of the app menu after user inactivity
- Guide redesign: hero band with clock, time ruler, now line, Jump to Now, context menus
- tvOS Player screen with audio, subtitles and the debug panel
- iOS Picture in Picture, Background Playback, call interruptions and Now Playing
- Channel providers, with a new tuner prompt that adds new tuners to every bundle
- Add All / Remove in Choose Channels, with an In Bundle view for removing channels directly
- Recents redesign: a Liquid Glass card grid in the guide's style, with the current program and Remove from Recents
- All colors in the asset catalog, with Increase Contrast variants
- Guide category filter: channels or programs in the chosen category that are on now, from the app menu on every platform
- Service-fed EPG for every channel, not just tuners
- Behavior settings

### Planned 📋
- Show selected bundle name on guide
- AirPlay integration
- ~~Mini player mode (Picture in Picture)~~ ✅
- Link to Settings for LAN discovery permissions
- Network change detection and cache invalidation
- Bundle copy functionality
- ~~Default channel bundle for new installs~~ ✅
- DVR with AI commercial removal
- ~~Behavior settings (dismissal, watchdog timing, player config)~~ ✅
- Mini guide overlay with swipe/arrow navigation
- Enhanced settings with diagnostics and logging
- ~~Default IPTV channel set for fresh installs~~ ✅

---

## Contributing

**Code Style**
- Use PascalCase for types, camelCase for properties/methods
- Prefer `let` over `var` when possible
- Use `@MainActor` for UI-related code
- Follow Swift 6 concurrency best practices (Sendable, actors)
- Add documentation comments for public APIs

**Project Organization**
- `UserInterface` has one folder per feature (Guide, Player, Settings…), split into plural type folders: `Views`, `Models`, `Enums`, `ViewModifiers` and so on
- Code used by more than one feature moves up to the nearest `Shared/` folder
- One type per file: each enum, struct, view and extension gets its own file (`fileprivate` helpers can stay with their owner)
- Extensions of data models live in `Common/Data/SwiftData/SwiftDataModels/Extensions`, even when they're UI helpers
- Move files in Xcode, then check the tvOS and macOS target membership came along

**Architecture Guidelines**
- Keep views simple and focused
- Extract business logic into separate types
- Use dependency injection for testability
- Prefer protocols over concrete types for flexibility
- Follow SOLID principles

**SwiftUI Best Practices**
- Use `@State` for view-local state
- Use `@Bindable` for SwiftData models
- Use `@Injected` for dependencies
- Keep `body` implementations readable
- Extract complex views into separate components

**Testing**
- Write unit tests for business logic
- Use `MockAnalyticsService` for analytics testing and in previews (`InjectedValues[\.analytics] = MockAnalyticsService()`)
- Test error conditions and edge cases
- Use preview providers for UI development

**Pull Requests**
- Keep PRs focused on a single feature or fix
- Include clear descriptions and screenshots for UI changes
- Update documentation for new features
- Ensure builds succeed on all platforms
- Add analytics events for user-facing features

---

## Analytics Events

The app tracks the following user interactions:

**Navigation**
- Screen views (Guide, Recents, Player, Now Playing, Settings and its sub-screens, About, and which player is in charge)

**Channel Operations**
- Channel viewed (with source: guide/recents/favorites)
- Channel favorited/unfavorited

**Bundle Management**
- Bundle created/deleted/switched
- Channel added to/removed from bundle
- Channels bulk added/removed
- Bundle source (provider) toggled

**Filtering**
- Favorites filter toggled
- Country filter applied
- Category filter applied

**Playback**
- Playback started/stopped/error
- Subtitles enabled/disabled/changed
- Audio track changed

**Device & Source Management**
- Tuner discovered, connection failed, enabled/disabled
- IPTV refresh (with success/failure)
- HomeRun refresh (with device count and success/failure)
- Internet TV toggled

**Support**
- Support contacted

All events are strongly typed (`AnalyticsEvent`), and collection can be disabled via `AnalyticsService.setAnalyticsEnabled(_:)`.

---

## Known Issues

- VLC occasionally reports no subtitle tracks on some streams
- HDHomeRun discovery requires LAN access permission on first launch
- Some IPTV streams may have intermittent availability
- Network changes may require manual channel refresh

---

## Performance Optimizations

- Lazy loading in channel guide (only renders visible channels)
- Guide rows only draw the program blocks near the visible time range; the rest wait offstage
- Channel bundle map caching for fast UI updates
- Debounced filter updates to reduce queries
- Efficient SwiftData predicates with indexed properties
- Background import tasks to avoid blocking UI
- Watchdog-based stream monitoring to detect playback issues

---

## Privacy

This app does not collect personal information. Network requests are made directly to:
- Stream providers for IPTV content
- HDHomeRun devices on your local network
- iptv-org for channel metadata
- Firebase Analytics for anonymous usage metrics
- Firebase Crashlytics for crash reports

The app requires Local Network access permission to discover HDHomeRun tuners.

See [Docs/PrivacyPolicy2026.md](Docs/PrivacyPolicy2026.md) for the full privacy policy, and third-party providers for their own privacy policies.

---

## License

TBD

---

## Acknowledgements

- The iptv-org community for openly cataloging free IPTV streams
- Silicondust HDHomeRun for making OTA access via network tuners possible
- VideoLAN / libVLC for a robust cross-platform media engine, and SwiftVLC for its Swift bindings
- Hellfire (Hellyer Multimedia) for networking and JSON coding
- Firebase for analytics and crash reporting infrastructure
- Apple for SwiftUI, SwiftData, and excellent developer tools
- The Swift community for language evolution and best practices

Full third-party acknowledgements are in [Docs/Acknowledgements.md](Docs/Acknowledgements.md).

---

## Support

For issues, questions, or feature requests, please file an issue on the project repository.

---

**Last Updated**: December 2026
