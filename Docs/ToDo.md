# ToDo / Bug List

Bugs and follow-ups found while working on a feature but outside its scope. Each is fixed on its own branch after the feature lands, unless it starts to affect that feature.

Bugs are numbered `B#` and to-dos `T#`. Check an item off here when it's fixed, and keep the details below until it's merged.

## Summary

### Bugs

- [x] **B1** Analytics: `channel_viewed` always reports `source: "guide"`
- [x] **B2** Analytics: Settings `screen_viewed` fires 2–3 times per visit (closed, can't reproduce)
- [ ] **B3** Player: SwiftVLC briefly loads the IPTV URL when switching from a tuner channel to IPTV
- [ ] **B4** Guide: focus assert on `GuideRowCell` when focus is restored by code
- [ ] **B5** Analytics: `screen_viewed("Player")` is noisy
- [ ] **B6** Recents: unfavoriting a channel leaves its row behind, and two channels share one row
- [ ] **B7** Menu: swiping all the way left opens the sidebar from screens below a section's root

### To-dos

- [ ] **T1** Visual polish seen in the tvOS simulator
- [ ] **T2** Analytics: events missing on some platforms
- [ ] **T3** Analytics: events defined but never logged

---

## Bugs

### B1. Analytics: `channel_viewed` always reports `source: "guide"`

*Found during `feature/tvos-sidebar-navigation` (2026-12-02).*

**Problem:** Every `channel_viewed` event says the channel came from the Guide, wherever it was picked. A channel selected in Recents is logged as `"source": "guide"`.

**Where:** The `BaseSwiftDataController.selectedChannel` setter (`BaseSwiftDataController.swift`, ~line 60) hard-codes the source:

```swift
let source: ChannelSource = .guide // Default to guide, could be enhanced to track actual source
analytics.log(.channelViewed(channelId: channel.id, channelName: channel.title, source: source))
```

**Repro (tvOS):** Open the menu, go to Recents, select a channel. The console shows `📊 Analytics: channel_viewed - ["source": "guide", ...]`.

**Idea:** Have the callers pass the source (the Guide's `GuideViewController.selectChannel` and Recents' `ChannelView`), using the existing `ChannelSource` enum in `AnalyticsEvent.swift`. Boot and restore code also sets `selectedChannel`, so decide what source those should report.

**Note:** `recent_channel_selected` was deleted because `channel_viewed` with `source: "recents"` covers it, so fixing the source is now the only way Recents selections get counted. The first-launch default channel pick also logs `channel_viewed`; decide whether it should.

**Fix (`bugfix/channel-source-analytics`):** The `selectedChannel` setter no longer logs. User picks go through the new `selectChannel(_:screenName:)`, which logs `channel_viewed` with the screen the channel was picked from. Passing `nil` clears the selection and logs nothing. `ChannelSource` was replaced by a typed `ScreenName` enum, which `trackScreen` also uses.
- The tvOS Guide and the SwiftUI `GuideView` pass `.guide`. `ChannelView` and `ChannelViewLoader` take a required `screenName`, and Recents passes `.recents`.
- Boot and reset set `selectedChannel` directly, so the first-launch default channel isn't logged, because it isn't a user choice.
- Picks made with the Favorites only filter on still report `guide`.
- **Analytics data change:** the `channel_viewed` parameter `source` is renamed `screen_name`. Screen names are snake_case (`guide`, `recents`, `settings`, `av_player`, `vlc_player`). `screen_viewed` used to send `"Guide"`, `"Recents"`, `"Settings"` and `"Player"`, so reports will show the old and new values as different screens.

### B2. Analytics: Settings `screen_viewed` fires 2–3 times per visit

*Found during `feature/tvos-sidebar-navigation` (2026-12-02).*

**Problem:** One visit to Settings logs `screen_viewed` with `screen_name: "Settings"` two or three times, which inflates screen-view counts.

**Where:** `.trackScreen("Settings")` in `SettingsView.swift` (~line 283). The modifier is in `View+Analytics.swift`.

**Repro (tvOS):** Open the menu, select Settings in the sidebar. One visit logged:

```
11:21:46.604  📊 Analytics: screen_viewed - ["screen_name": "Settings"]
11:21:46.625  📊 Analytics: screen_viewed - ["screen_name": "Settings"]
11:21:58.224  📊 Analytics: screen_viewed - ["screen_name": "Settings"]
```

**Suspected cause:** `trackScreen` probably logs from `onAppear`, which runs again while the TabView sets up the tab and again after popping back from a Settings detail screen. Decide what counts as one visit. Check iOS and macOS too.

**Decision:** A visit is each time the screen becomes visible. Returning to Settings from a pushed screen is a real view and should log again (the third log above is correct). Only the two logs 21 ms apart were a bug.

**Closed (2026-12-04), can't reproduce on current master (`8efa1a7`):** Temporary `onAppear`/`onDisappear` logging in `ScreenTrackingModifier`, run in the simulators:
- **tvOS (Apple TV 4K):** menu → Settings logged once. Pushing Channel Bundle logged `onDisappear`, and Back logged Settings once more.
- **iOS (iPhone 18 Pro Max):** five Settings logs, each a real arrival (section switch, or Back from Tuner Details / Channel Bundle). Every `onAppear` had an `onDisappear` before it, and none were 21 ms apart.
- **macOS:** not checked.

The 12-02 repro was captured while the tvOS menu was being rebuilt. The double `onAppear` likely came from the replaced `TabView(.sidebarAdaptable)` menu. No code was changed. Reopen if the double log shows up again.

**Seen during the repro (not B2):**
- iOS Guide logs no `screen_viewed` while it shows an empty state. `GuideView` attaches `.trackScreen` only to the channel scroll view, not to `NoChannelsInChannelBundle` / `NoChannelsFavorites`. (Relates to T2.)
- tvOS: in one run, Back in the Guide scrolled the list instead of expanding the sidebar. Left did expand it. Not verified, so check whether Back-to-sidebar regressed.

### B3. Player: SwiftVLC briefly loads the IPTV URL when switching from a tuner channel to IPTV

*Found during `feature/tvos-sidebar-navigation` (2026-12-02).*

**Problem:** When switching from an HDHomeRun channel (VLC) to an IPTV channel (AVPlayer), the VLC view is still on screen and starts loading the new IPTV URL. It gets TLS errors and then stops, while `UnifiedPlayerView` swaps in `AVPlayerView`. Playback ends up correct, but the two players race and VLC opens a connection it doesn't need.

**Repro (tvOS):** Play WTVR-HD 6.1 (VLC), then select 3ABN English (IPTV) in the Guide:

```
10:33:42.987  SwiftVLC: Loading channel URL: https://3abn.bozztv.com/.../playlist.m3u8
10:33:42.988  AVPlayer: Loading IPTV channel '3ABN English' from https://3abn.bozztv.com/.../playlist.m3u8
10:33:42.990  SwiftVLC: Stop requested
10:33:43.074  libVLC [libvlc] TLS session handshake error
10:33:43.074  libVLC [libvlc] HTTP connection failure
10:33:44.037  AVPlayer: Playback started for https://3abn.bozztv.com/...
```

**Suspected cause:** `VLCPlayerView` and `SwiftVLCPlayerView` watch `swiftDataController.selectedChannel` themselves. VLC reacts in the same update where `UnifiedPlayerView.usesAVPlayer(for:)` picks AVPlayer, so it starts loading before it's removed. The playback watchdog also starts and stops in this window. Related to the AVPlayer-first IPTV work (commit 52a6368).

### B4. Guide: focus assert on `GuideRowCell` when focus is restored by code

*Found during `feature/tvos-sidebar-navigation` (2026-12-02).*

**Problem:** Whenever the guide moves focus by code, UIKit logs this two or three times:

```
[Assert] Ignoring attempt to add focus items in already-visited container ... GuideRowCell
```

It happens when the program carousel closes and focus returns to its program cell (an existing path), and when the new menu sidebar closes and focus is redirected to the playing channel.

**Suspected cause:** `GuideRowCell.preferredFocusEnvironments` includes its own child views (favorite toggle, channel name, program collection), so the focus engine reaches the same container twice while searching. Return environments that don't overlap, or let the collection view handle its own cells.

**Note:** this may be what causes the guide to scroll about 90 pt when focus is restored (see the sidebar notes on `feature/tvos-sidebar-navigation`).

### B5. Analytics: `screen_viewed("Player")` is noisy

*Found in the analytics audit (2026-12-03).*

**Problem:** `.trackScreen("Player")` is on `VLCPlayerView` and `AVPlayerView`, so it fires every time the player view is created. That includes every channel change and every AVPlayer ↔ VLC swap, so it isn't really a screen view.

**Idea:** Log the "Player" screen view when the user returns to full-screen TV (the menu closes), or remove it and rely on the playback events in T3.

**Note:** B1 split the single `"Player"` screen name into `av_player` and `vlc_player` (`ScreenName.avPlayer` / `.vlcPlayer`), which names the player engine rather than the screen. Decided (2026-12-04): keep logging them separately for now. Revisit if `channel_viewed` starts recording the channel provider, which would make the split unnecessary.

### B6. Recents: unfavoriting a channel leaves its row behind, and two channels share one row

*Reported 2026-12-03.*

**Problem:** On the Recently Viewed screen, toggling `isFavorite` off on a channel leaves that row on screen, and the row below slides up into its place, so two channels end up drawn on the same row. Toggling `isFavorite` again brings the unfavorited channel back.

**Where:** `RecentsView.swift`. Rows are a `ForEach(recentChannelIds, id: \.self)` of `ChannelViewLoader` in a `LazyVStack`, and the list comes from a `@Query` on `RecentlyViewedChannel`.

**To check first:** `RecentsView` passes `hideFavoritesView: true`, so the favorite star shouldn't show on Recents at all. Confirm which platform and control toggles it. `ChannelViewLoader` and `ChannelView` take `hideFavoritesView` as `@State var`, which only uses the first value passed in.

**Suspected cause:** Changing `isFavorite` saves the model, which re-runs the `@Query` and `onChange(of: recentChannelIds)` (that scrolls and moves focus). Recents shouldn't filter by favorite at all, so either the list briefly changes and the `LazyVStack` gets its layout wrong, or a row's identity changes while its old view stays on screen.

**Analysis (2026-12-04, `bugfix/unfavorite-row-overlap`, no code changes yet). Blocked on which screen and platform:**
- **Recents has no favorite control on any platform.** `RecentsView` has passed `hideFavoritesView: true` since 5001a97 (2026-02-20). In the tvOS simulator, each Recents row is a single button with no star.
- **The symptom matches the Guide with "Favorites only" ON**, where unfavoriting a channel removes its row. In the tvOS simulator, with FOX, ROAR and Comet starred, unfavoriting ROAR removed the row cleanly. Comet moved up to ROAR's y, with no visible overlap.
- **One oddity matches "left behind".** After unfavoriting ROAR while it was playing, the focused element was drawn as Comet's name, but Select acted like ROAR. It closed the menu without playing or logging, which is the "channel already playing" path in `GuideViewController.selectChannel`. That run was noisy (the menu timed out between presses), so this needs a clean repro.
- **Possible cause to check:**
  - The toggle path: `FavoriteToggleView` → `toggleIsFavorite` (save) → `reloadVisibleRows()`, which reconfigures the visible cells with their *old* channel IDs. The didSave observer then rebuilds `channelBundleMap` after a debounce, and `GuideViewController`'s observation calls `reloadData()` after another one.
  - Between those steps, `numberOfRows` and `cellForRowAt` read the *new* map while the table still holds the old rows. The focused star's cell is the one being removed, and tvOS may keep the focused cell on screen while the next row's cell takes its place.
  - Possible fix: when Favorites only is on, delete the row with `deleteRows`/`insertRows`, or a diffable data source, instead of `reloadData()`, and move focus to a neighbor first.
- **Need from Ed:** which screen and platform showed the two channels on one row (tvOS Guide with Favorites only? iOS/macOS?), and whether the unfavorited channel was the one playing.

### B7. Menu: swiping all the way left opens the sidebar from screens below a section's root

*Reported 2026-12-03.*

**Problem:** On a screen one level below a section's root, such as Settings → Bundle Edit, swiping all the way left expands the menu sidebar.

**Rule:** Swiping all the way left should only reach the sidebar when the selected section is showing its root view. (Back already follows this rule: on a pushed Settings screen it pops instead.)

**Where:** `MenuTabView.expandSidebarWhenLeftMovementFails()` (`MenuTabView.swift`, ~line 143) opens the sidebar on any `UIFocusSystem.movementDidFailNotification` heading left. Its only exception is the program carousel. It doesn't know whether Settings' `navigationPath` (owned by `SettingsContainerView`) is empty.

**Idea:** Let sections report whether they're at their root, for example a flag on `MenuSidebarModel` that `SettingsContainerView` updates from `navigationPath`, and check it in the guard.

---

## To-dos

### T1. Visual polish seen in the tvOS simulator

*Found during `feature/tvos-sidebar-navigation` (2026-12-02).*

- Titles of pushed Settings screens ("Channel Bundle", "Tuner Details") are dim grey over the video and hard to read.
- On the Tuner Details row, the green "Online" status is hard to read when the row is focused (white background).
- After scrolling, the top guide row is cut off sharply at the top of the guide (below the menu's section pill), with no fade.
- While the program carousel is open, the menu's section pill shows through behind the carousel title.
- Settings shows both the menu's section pill ("< Settings") and its own large "Settings" title. Decide whether to keep both.
- The Settings push/pop logs `[API] cannot add handler to 0 from 0 - dropping` each time. It looks like system noise, but confirm.

### Analytics audit, all platforms (2026-12-03)

An audit of every `AnalyticsEvent` against its call sites on tvOS, iOS and macOS. Already done on the sidebar branch:
- Added the missing `favorites_filter_toggled` to the iOS/macOS Favorites only toggle (`MenuPickerView`).
- Deleted the duplicate events `recents_screen_viewed`, `settings_screen_viewed` and `recent_channel_selected`.

The rest is T2, T3 and B5.

### T2. Analytics: events missing on some platforms

- **tvOS Guide screen view:** only the SwiftUI `GuideView` (iOS/macOS) has `.trackScreen("Guide")`. The tvOS guide (`ChannelsContainer` and the UIKit `GuideViewController`) never logs `screen_viewed("Guide")`.
- **Player controls screen view (iOS/macOS):** `PlayerOverlay`, the Player tab, has no `.trackScreen`.
- **"Show all channels" (all platforms):** the button on the empty-favorites screen (`NoChannelsFavorites.swift`) sets `showFavoritesOnly = false` without logging `favorites_filter_toggled`.

### T3. Analytics: events defined but never logged

Decide and wire up (or delete):

- **`channel_favorited` / `channel_unfavorited`:** starring a channel is never logged, and there are two code paths:
  - tvOS: `FavoriteToggleView` calls `swiftDataController.toggleIsFavorite(...)`.
  - iOS/macOS: `FavoriteView` toggles `bundleEntry.isFavorite` directly and saves.
  - Consider routing both through `toggleIsFavorite` and logging once.
- **`tuner_toggled`:** `DeviceDetailView` calls `provider.isEnabled.toggle()` directly, bypassing `BaseSwiftDataController.toggleProviderChannelLineupInclusion(provider:)`. Not logged on any platform.
- **`tuner_discovered`, `tuner_connection_failed`:** no call sites. These belong in the HDHomeRun discovery and import code (`HomeRunController` / `HomeRunImporter`), not the UI.
- **`playback_started`, `playback_stopped`, `playback_error`:** no call sites. The players already detect these moments, so the hooks exist:
  - `AVPlayerView`: logs "Playback started", and calls `onPlaybackFailure`.
  - `SwiftVLCPlayerView`: the "Playing" state, and `markUnplayable()`.
  - Decide how VLC fallback and stall recovery should count.
