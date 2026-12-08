# ToDo / Bug List

Bugs and follow-ups found while working on a feature but outside its scope. Each is fixed on its own branch after the feature lands, unless it starts to affect that feature.

Bugs are numbered `B#` and to-dos `T#`. Check an item off here when it's fixed, and keep the details below until it's merged.

## Summary

### Bugs

- [x] **B1** Analytics: `channel_viewed` always reports `source: "guide"`
- [x] **B2** Analytics: Settings `screen_viewed` fires 2–3 times per visit (closed, can't reproduce)
- [x] **B3** Player: SwiftVLC briefly loads the IPTV URL when switching from a tuner channel to IPTV
- [ ] **B4** Guide: focus assert on `GuideRowCell` when focus is restored by code (deferred)
- [ ] **B5** Analytics: `screen_viewed("Player")` is noisy (deferred)
- [x] **B6** Guide (tvOS): unfavoriting the top row with Favorites only on leaves the row behind
- [x] **B7** Menu: swiping all the way left opens the sidebar from screens below a section's root
- [x] **B8** Settings: Tuner Details opens with focus on Delete Tuner (tvOS)
- [x] **B9** Player: changing channel while paused leaves the new channel paused
- [x] **B10** Guide (tvOS): selecting a channel sometimes doesn't close the menu
- [x] **B11** Settings (tvOS): typing in a text field closes the keyboard screen (closed, working as designed)

### To-dos

- [x] **T1** Visual polish seen in the tvOS simulator
- [x] **T2** Analytics: events missing on some platforms
- [x] **T3** Analytics: events defined but never logged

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

**Fix (`bugfix/vlc-loads-iptv-url`):** Confirmed cause: `VLCPlayerView` read `selectedChannel` itself, so it re-rendered with the IPTV channel in the same update that `UnifiedPlayerView` swapped it for `AVPlayerView`. Its `onChange(of: url)` loaded the URL before `onDisappear` stopped it. Now `VLCPlayerView` takes `let channel: Channel?` from `UnifiedPlayerView`, like `AVPlayerView`, so only `UnifiedPlayerView` reads `selectedChannel`, and VLC only ever gets a channel it should play.

**Verified (tvOS simulator, 2026-12-04):** FOX 35.1 (VLC) → 30A The Beach Show (IPTV) logged only `AVPlayer: Loading` and `SwiftVLC: Stop requested`. VLC didn't load the IPTV URL, and libVLC logged no TLS or HTTP errors. Switching back to FOX 35.1 played in VLC. Not tested: the AVPlayer → VLC fallback path (it creates `VLCPlayerView` with the failed channel, so its logic is unchanged).

**Seen during the test (not B3):** WRIC-TV 108.1 failed in VLC with `HTTP connection failure` from the tuner and was marked unplayable. That's likely the tuner or channel, not the app.

### B4. Guide: focus assert on `GuideRowCell` when focus is restored by code

*Found during `feature/tvos-sidebar-navigation` (2026-12-02).*

**Status:** Deferred (2026-12-04).

**Problem:** Whenever the guide moves focus by code, UIKit logs this two or three times:

```
[Assert] Ignoring attempt to add focus items in already-visited container ... GuideRowCell
```

It happens when the program carousel closes and focus returns to its program cell (an existing path), and when the new menu sidebar closes and focus is redirected to the playing channel.

**Suspected cause:** `GuideRowCell.preferredFocusEnvironments` includes its own child views (favorite toggle, channel name, program collection), so the focus engine reaches the same container twice while searching. Return environments that don't overlap, or let the collection view handle its own cells.

**Note:** this may be what causes the guide to scroll about 90 pt when focus is restored (see the sidebar notes on `feature/tvos-sidebar-navigation`).

**Analysis (2026-12-04, `bugfix/guide-row-focus-assert`, no code changes). The suspected cause is ruled out:**
- **Reproduced on master** in the tvOS simulator: 4 asserts in one short run, at the focus restore when the menu opens and around the program carousel opening and closing. They don't happen on every sidebar close.
- **Experiment:** with `GuideRowCell.preferredFocusEnvironments` removed entirely, the same run still logged 4 asserts. Focus still ended in the right place (the playing channel's name after the sidebar closes, and the program cell after the carousel closes). The override isn't the cause, and it was restored.
- **Next suspect:** the assert names a `_UIFocusRegionContainerProxy` for the cell. Each row is a horizontal `UICollectionView`, a focus item container and scroll view, nested inside a `UITableView` cell. UIKit's focus search may reach the cell's region twice, once from the table and once from the nested collection view's coordinate space. It could be harmless UIKit noise for nested scroll views. Next step: a minimal repro, a table cell holding a horizontal collection view, to see whether UIKit logs it with no app code involved.
- **Scroll jump (likely separate):** the first sidebar close after the menu opens moved the playing row about 104 pt (FOX's name went from y=640 to y=744). Later closes didn't move it, and the carousel close and Up/Down didn't scroll. The jump happened during a run with no assert, so the two may not be related.

### B5. Analytics: `screen_viewed("Player")` is noisy

*Found in the analytics audit (2026-12-03).*

**Status:** Deferred (2026-12-04).

**Problem:** `.trackScreen("Player")` is on `VLCPlayerView` and `AVPlayerView`, so it fires every time the player view is created. That includes every channel change and every AVPlayer ↔ VLC swap, so it isn't really a screen view.

**Idea:** Log the "Player" screen view when the user returns to full-screen TV (the menu closes), or remove it and rely on the playback events in T3.

**Note:** B1 split the single `"Player"` screen name into `av_player` and `vlc_player` (`ScreenName.avPlayer` / `.vlcPlayer`), which names the player engine rather than the screen. Decided (2026-12-04): keep logging them separately for now. Revisit if `channel_viewed` starts recording the channel provider, which would make the split unnecessary.

### B6. Guide (tvOS): unfavoriting the top row with Favorites only on leaves the row behind

*Reported 2026-12-03 as a Recents bug. Corrected 2026-12-04: it's the tvOS Guide.*

**Platform:** tvOS only. The tvOS Guide is the UIKit implementation (`GuideViewController` / `GuideRowCell`), not the SwiftUI `GuideView` that iOS and macOS use. It's UIKit on purpose. With large datasets, SwiftUI on tvOS had two problems that weeks of attempts couldn't fix: focus couldn't be made to work correctly, and performance was very poor. Neither happened on iOS or macOS. UIKit has the focus APIs the guide needs and handles the dataset well.

**Steps to reproduce:**
1. Mark two or more channels as favorites.
2. Turn on Favorites only, so the guide shows only those channels.
3. Move focus to the favorite toggle (star) on the **top row** and toggle it off.

**What happened:** The unfavorited row is left behind, and the rows below move up one row. The top row is then drawn twice, with two channels in the same row.

**What was expected:** The unfavorited row is removed from the list, and all the rows below shift up to fill the space.

**Where:**
- `GuideViewController.swift`:
  - `toggleFavoriteChannel` → `toggleFavorite(id:)` → `reloadVisibleRows()`.
  - The `channelBundleMap` observation in `setupSwiftDataObservation()`, which calls `reloadData()`.
  - The data source (`numberOfRows` / `cellForRowAt`).
- `FavoriteToggleView.swift`: `viewTapped` calls `toggleIsFavorite`, then the delegate.
- `BaseSwiftDataController.swift`: `toggleIsFavorite` saves, and the didSave observer then rebuilds `channelBundleMap` after a debounce.

**Notes from the 2026-12-04 simulator runs (before the corrected steps):**
- **Recents has no favorite control on any platform.** `RecentsView` has passed `hideFavoritesView: true` since 5001a97 (2026-02-20).
- **The second row redrew cleanly.** In the tvOS Guide with Favorites only on, unfavoriting the *second* of three favorites (ROAR) removed the row cleanly, with no visible overlap. The report is about the *top* row, which wasn't tested.
- **One oddity fits "left behind."** After unfavoriting the playing channel, the focused element was drawn as the next channel's name, but Select acted on the removed channel. It closed the menu without playing, which is the "already playing" path in `GuideViewController.selectChannel`. That run was noisy, because the menu timed out between presses.

**Suspected cause (unconfirmed):**
- After the save, `reloadVisibleRows()` reconfigures the visible cells with their *old* channel IDs.
- The map is then rebuilt and `reloadData()` runs, after two debounces. Until then, `numberOfRows` and `cellForRowAt` read the *new* map while the table still holds the old rows.
- The focused cell is the one being removed. tvOS keeps the focused cell on screen, so the stale focused cell can stay drawn where the next row's cell now sits. For the top row there's no row above for focus to fall back to.

**Possible fix:**
- Move focus to a neighbor first: the row below, or above if it was the last row.
- Then remove the row with `deleteRows(at:)`, or a diffable data source, instead of `reloadData()`.
- Don't have `reloadVisibleRows()` reconfigure cells with old IDs once the map has changed.

**Cause (confirmed 2026-12-04):**
- On tvOS, `reloadData()` doesn't recycle the cell holding focus. When that cell's row is gone, the old cell stays in the table, drawn over the cell that now shows that row, until focus leaves it. `cellForRow(at:)` even returns the old cell for its old index path.
- When the removed row was the playing channel, `targetFocusView` (its channel name) was inside the old cell. `preferredFocusEnvironments` sent focus straight back into it, so the overlap persisted.

**Fix (`bugfix/unfavorite-row-overlap`):**
- **Before `reloadData()`:** `GuideViewController.noteIfFocusedRowIsRemoved()` records whether the focused row is going away.
- **On the next focus update:** `didUpdateFocus(in:with:)` sees focus in or leaving the old cell and calls `focusAfterRowRemoval(removedCell:)`. That moves focus to the favorite star of the row that took its place, which lets the table drop the old cell.
- **No rows left:** focus goes to the "Turn Off Favorites Only" button in the no favorites view.
- **Other changes:**
  - `GuideRowCell.favoriteButtonView` is now `private(set)`.
  - `toggleFavorite(id:)` only calls `reloadVisibleRows()` when Favorites only is off. When it's on, the observer's reload redraws the rows.

**Verified (tvOS simulator, 2026-12-04):** removing the top row (playing and not playing), a middle row, the last row, and the only favorite. Every case redrew cleanly, with focus on the next row's star, or on the no favorites button.

**Seen during the test (not B6):** the menu didn't auto-close while the "no favorite channels" view was showing (about 30 s with no dismiss), though it closes normally on the Guide. Check whether the inactivity timer resets on that view.

### B7. Menu: swiping all the way left opens the sidebar from screens below a section's root

*Reported 2026-12-03.*

**Problem:** On a screen one level below a section's root, such as Settings → Bundle Edit, swiping all the way left expands the menu sidebar.

**Rule:** Swiping all the way left should only reach the sidebar when the selected section is showing its root view. (Back already follows this rule: on a pushed Settings screen it pops instead.)

**Where:** `MenuTabView.expandSidebarWhenLeftMovementFails()` (`MenuTabView.swift`, ~line 143) opens the sidebar on any `UIFocusSystem.movementDidFailNotification` heading left. Its only exception is the program carousel. It doesn't know whether Settings' `navigationPath` (owned by `SettingsContainerView`) is empty.

**Idea:** Let sections report whether they're at their root, for example a flag on `MenuSidebarModel` that `SettingsContainerView` updates from `navigationPath`, and check it in the guard.

**Fix (`bugfix/sidebar-swipe-below-root`):** `MenuSidebarModel` tracks which sections are below their root (`setIsAtRoot(_:for:)` / `isAtRoot(_:)`), and the Left-movement guard in `expandSidebarWhenLeftMovementFails()` checks the selected section. Settings reports from the root `SettingsView`'s `onAppear` / `onDisappear`, not from `navigationPath`. Tuner Details and the Channel Bundle sub-screens are pushed with destination `NavigationLink`s that never touch the path, but the root disappears on every push. The flag is kept per section, so leaving Settings can't block Left in the Guide.

**Verified (tvOS simulator, 2026-12-04):** Left opens the sidebar on the Settings root and the Guide root, and doesn't open it on Channel Bundle or Tuner Details. Back from either still pops to the Settings root with the sidebar closed. The section pill (Select) still opens the sidebar from any screen; that's unchanged.

**Seen during the test (not B7):** on Tuner Details, the initial focus lands on **Delete Tuner**. Logged as B8.

### B8. Settings: Tuner Details opens with focus on Delete Tuner (tvOS)

*Found while verifying B7 (2026-12-04).*

**Status:** Deferred (2026-12-04).

**Problem:** Pushing Tuner Details from Settings → Network Tuners puts the initial focus on the destructive **Delete Tuner** button. A `confirmationDialog` still has to be accepted (`DeviceDetailView.swift` ~line 156), so one stray Select doesn't delete the tuner. But a destructive action shouldn't be the default focus.

**Where:** `DeviceDetailView.swift`. Delete Tuner (~line 36) is probably the first focusable control.

**Idea:** Use `.defaultFocus` to put initial focus on a harmless control, such as the enable toggle, or move Delete Tuner below the other controls.

**Fixed (`feature/settings-refactor`, commit 9f11c78):** the new tvOS `TunerDetailScreen` gives **Use This Tuner** the default focus, and Forget Tuner (was Delete Tuner) is last on the screen. **Verified (tvOS, 2026-12-07)** by Ed.

### B9. Player: changing channel while paused leaves the new channel paused

*Reported 2026-12-05.*

**Problem:** With playback paused, selecting a different channel loads it paused. Changing channel should turn pause off first, then set the selected channel, so the new channel plays.

**Fix (`bugfix/unpause-on-channel-change`):** `BaseSwiftDataController.selectChannel(_:screenName:)`, which every user channel pick goes through (the tvOS Guide, the iOS/macOS Guide, and Recents), sets `isPlayerPaused` to false before it changes `selectedChannel`, on every pick. Both players read the pause state when loading a channel (VLC through `reconcile()`, AVPlayer through `load(url:shouldPlay:)`), so the order matters. There's deliberately no condition on the channel (Ed, 2026-12-05). Selecting the channel that's already playing is allowed on all platforms: it closes the menu and turns pause off if paused. The tvOS Guide (`GuideViewController.selectChannel`) no longer skips the same channel, and `ChannelView` now closes the menu on iOS and macOS too, not only on tvOS. Boot and reset set `selectedChannel` directly and don't touch pause.

**Verified (tvOS simulator, 2026-12-05):** Paused on FOX 35.1, then selected Comet 35.3 from the Guide. VLC loaded and played Comet with no Paused badge. (That run used an earlier version that kept re-selecting the playing channel paused. The condition has since been removed and not re-run.) Only tuner channels (VLC) were tested. The IPTV path (AVPlayer) reads the same pause state when it loads, but it wasn't run.

### B10. Guide (tvOS): selecting a channel sometimes doesn't close the menu

*Reported 2026-12-05.*

**Problem:** Selecting a channel in the Guide sometimes plays it but leaves the menu (guide) open, until the inactivity timer closes it. Most of the time the menu closes right away.

**Seen:** in the tvOS simulator during the T3 playback test, picking the IPTV channel "30A The Beach Show" while a tuner channel (VLC) was playing played the channel, but the menu stayed up until auto-dismiss. Tuner picks in the same run closed the menu right away. Ed has seen it happen too. It's not yet known whether it's tied to switching from VLC to AVPlayer.

**Where to start:** `GuideViewController.selectChannel(_:)` sets `appState.showAppMenu = false` inside `withAnimation` on every pick, after `setPlayingChannel`. Check whether something reopens the menu or blocks the change, for example the player swap in `UnifiedPlayerView`, a focus change, or `MenuInactivityMonitor`.

**Seen again (2026-12-07, `feature/settings-refactor`, tvOS simulator):** selecting a channel in the Guide didn't close the menu; selecting the same channel a second time did.

**Cause (found 2026-12-07 with temporary logs):** it happens when the pick switches players, for example from a tuner channel (VLC) to an Internet TV channel (AVPlayer). Selecting the channel swaps the player view right away, inside `setPlayingChannel` (the AVPlayer view's `.onAppear` fired mid-`selectChannel`). `showAppMenu = false`, set straight after that update, really did change the value, but SwiftUI never redrew for it: the "showAppMenu changed" `onChange` only fired 15 s later, when the inactivity timer set it again. Nothing reopened the menu; the close was just never drawn.

**Fix (`bugfix/guide-select-menu-reopen`, merged to `master`):** close the menu first, then change channel, in `GuideViewController.selectChannel` (tvOS Guide) and `ChannelView` (iOS/macOS Guide and Recents on every platform). The update that swaps the player then also draws the closed menu.

**Verified (tvOS simulator, 2026-12-07):** by Ed, tuner → Internet TV picks in the Guide and in Recents close the menu every time.

### B11. Settings (tvOS): typing in a text field closes the keyboard screen

*Reported 2026-12-07 (`feature/settings-refactor`, tvOS simulator).*

**Problem:** Entering text in a Settings text field (first seen in the bundle editor's "Channel name contains..." search field) dismisses the text input screen.

**Tried:** on the branch, the tvOS search field no longer updates the "channels matching filter" count while typing (the row reload was a suspect). It still happens in the simulator, so that wasn't it, or wasn't all of it.

**To do:** confirm on a real Apple TV (the simulator feeds Mac keyboard input differently), and check whether it also happens on `master`. Note which field, how the text was entered (remote vs Mac keyboard), and whether just the keyboard screen closes or the whole menu.

**Closed (2026-12-07):** working as designed, per Ed after testing. Typing works in the redesigned Settings (search and bundle name fields).

---

## To-dos

### T1. Visual polish seen in the tvOS simulator

*Found during `feature/tvos-sidebar-navigation` (2026-12-02).*

- [x] Titles of pushed Settings screens ("Channel Bundle", "Tuner Details") are dim grey over the video and hard to read.
  - Fixed with a new `settingsNavigationTitle(_:)` (in `SettingsContainerView.swift`). On tvOS it draws the title white in the toolbar's principal slot, like the Settings root; other platforms use `navigationTitle`. Every Settings screen uses it.
- [x] On the Tuner Details row, the green "Online" status is hard to read when the row is focused (white background).
  - Fixed with `TunerStatusColor` in `SettingsView.swift`: darker green and red on the focused tvOS row, for both the text and the antenna icon.
  - "Not Used" on the same row was invisible when focused (a fixed `.gray`). It's now `.secondary`.
- [x] After scrolling, the top guide row is cut off sharply at the top of the guide (below the menu's section pill), with no fade.
  - Done (2026-12-05). A gradient mask was tried and then removed, because it interfered with the edge style the guide already has. No code change.
- [x] While the program carousel is open, the menu's section pill shows through behind the carousel title.
  - Fixed: the pill is hidden and disabled while the carousel is open (`MenuTabView`).
- [x] Settings shows both the menu's section pill ("< Settings") and its own large "Settings" title. Decide whether to keep both.
  - Decided (2026-12-05): keep both for now.
- [x] The Settings push/pop logs `[API] cannot add handler to 0 from 0 - dropping` each time. It looks like system noise, but confirm.
  - Confirmed system noise (2026-12-05). It's logged once per push and once per pop, from the system `[API]` category rather than the app. No effect was seen on navigation, focus or Back.
- [x] Capitalize both words of "Favorites Only" in the UI on all platforms (added 2026-12-04): the tvOS sidebar toggle, the iOS/macOS menu toggle, and the no favorites view text.
- [x] tvOS sidebar: the "Favorites Only" star is yellow whenever the row isn't focused, on or off (added 2026-12-04). Before, it was white when off. On the focused (white) row it stays black, for contrast.

**Seen while verifying (2026-12-05), deferred to the Settings design update:**

The whole Settings screen needs a design update. These are left for that work, not fixed here:
- Channel Bundle shows its "Channel Bundle" title, then a form section header that also reads "Channel Bundle" right below it.
- On Tuner Details, the "Paused" badge overlaps the "Firmware" section text.
- Tuner Details opened with focus on "Deactivate" this time (B8 saw "Delete Tuner"). B8 is deferred.

### Analytics audit, all platforms (2026-12-03)

An audit of every `AnalyticsEvent` against its call sites on tvOS, iOS and macOS. Already done on the sidebar branch:
- Added the missing `favorites_filter_toggled` to the iOS/macOS Favorites only toggle (`MenuPickerView`).
- Deleted the duplicate events `recents_screen_viewed`, `settings_screen_viewed` and `recent_channel_selected`.

The rest is T2, T3 and B5.

### T2. Analytics: events missing on some platforms

- **tvOS Guide screen view:** only the SwiftUI `GuideView` (iOS/macOS) has `.trackScreen("Guide")`. The tvOS guide (`ChannelsContainer` and the UIKit `GuideViewController`) never logs `screen_viewed("Guide")`.
- **Player controls screen view (iOS/macOS):** `PlayerOverlay`, the Player tab, has no `.trackScreen`.
- **"Show all channels" (all platforms):** the button on the empty-favorites screen (`NoChannelsFavorites.swift`) sets `showFavoritesOnly = false` without logging `favorites_filter_toggled`.

**Done (`todo/analytics-missing-events`, 2026-12-05):**
- **tvOS Guide:** `ChannelsContainer` (the SwiftUI host of the UIKit guide) logs `screen_viewed("guide")`.
- **iOS/macOS Guide:** `GuideView` now logs `guide` from its outer `ZStack`, so it's logged once per visit, empty or not. Before, it was logged only from the channel scroll view.
- **No favorites screen:** `NoChannelsFavorites` logs a new `guide_empty` screen view on all platforms, to count how often it's seen. The Guide itself still logs `guide`.
- **Player tab (iOS/macOS):** `PlayerOverlay` logs a new `player_controls` screen view.
- **Now Playing (tvOS sidebar):** picking it logs a new `now_playing` screen view. It closes the menu and returns to the full-screen player.
- **"Turn Off Favorites Only" button:** logs `favorites_filter_toggled(is_enabled: false)`.
- New `ScreenName` cases: `guideEmpty` (`guide_empty`), `playerControls` (`player_controls`), `nowPlaying` (`now_playing`).
- Not tracked: `NoChannelsInChannelBundle`, the empty bundle screen.
- **Verified (tvOS simulator):** opening the menu logged `guide`, and Now Playing logged `now_playing`, once each. `guide_empty`, `player_controls` and the button event were not run in the simulator.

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

**Progress (`todo/analytics-missing-events`, 2026-12-05):** everything except playback is wired up.
- **Favorites:** `toggleIsFavorite` logs `channel_favorited` / `channel_unfavorited`. The iOS/macOS `FavoriteView` now calls it too, so every platform logs once.
- **`tuner_toggled`:** logged by `toggleProviderChannelLineupInclusion`, for HDHomeRun tuners only. Tuner Details' Activate/Deactivate button now calls it, which also saves.
- **`tuner_discovered`:** logged in `HomeRunImporter` only for a never-seen tuner, the same moment the new tuner prompt is queued.
- **`tuner_connection_failed`:** logged in `HomeRunController.fetchAll` when a found tuner fails its details or lineup fetch. These two run on actors, so they hop to the main actor with `MainActor.run`.
- **`favorites_filter_toggled`:** moved into the `showFavoritesOnly` setter, so it's logged once per real change. The three UI call sites were removed: the sidebar, the menu toggle, and the no favorites button.
- **Screen views:** `bundle_add`, `bundle_edit` and `tuner_details` now log from their screens.
- **Playback (`todo/playback-analytics`, 2026-12-05):** `PlaybackAnalytics` (in `UnifiedPlayerView.swift`) is owned by `AVPlayerView` and `SwiftVLCPlayerView`.
  - **`playback_started`:** once per stream, the first time the player actually plays it: AVPlayer's `hasStartedPlaying`, or VLC's first `.playing`. Stall reloads, error retries and resuming from pause don't count.
  - **`playback_stopped`:** when a started stream goes away (channel change, background, the player giving up, or the view leaving). `duration` includes pauses; pause is ignored for now (Ed's decision).
  - **`playback_error`:** `avplayer_fallback: <reason>` when AVPlayer gives up and hands the stream to VLC, and `vlc_unplayable` when VLC gives up.
  - **Verified (tvOS simulator):** tuner → tuner → IPTV → tuner logged a started/stopped pair for each channel, with SD/HD quality. The IPTV channel stalled in AVPlayer and logged `playback_error` (`avplayer_fallback: stalled…`), then stopped, then a new `playback_started` from VLC.
  - **AVPlayer → VLC fallback:** one channel shows up as two start/stop pairs, one per player. That's fine (Ed, 2026-12-05).
