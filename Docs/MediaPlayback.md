# Heck Yeah TV — Media Playback (UnifiedPlayerView, Discontinuities & Watchdogs)

Date drafted: November 24, 2026

Source: `HeckYeahTV/Source/UserInterface/MediaPlayerView`

## Summary

Heck Yeah TV plays two kinds of streams:

- **HDHomeRun** tuner channels: raw MPEG-TS over HTTP.
- **IPTV** channels: mostly HLS (`.m3u8`), many with server-side ad insertion (e.g. PlutoTV).

No single player handles both well, so `UnifiedPlayerView` picks a player per channel:

| Channel source | Player | Fallback |
|---|---|---|
| HDHomeRun | VLC | — (VLC watchdog reloads, then shows the unplayable overlay) |
| IPTV | AVPlayer | VLC, if AVPlayer fails, never starts, stalls, or plays audio with no video |

Both players are guarded by a `Watchdog` that polls playback once per second:

- The **AVPlayer watchdog** decides when to give up on AVPlayer and fall back to VLC.
- The **VLC watchdog** reloads frozen streams and, as the last resort, marks a stream unplayable.

## The Problem: Ad-Break Discontinuities

### Symptom

While watching a PlutoTV channel (e.g. `https://jmp2.uk/plu-5ca525b650be2571e3943c63.m3u8`) in VLC, the picture froze when a commercial break started. About 7 seconds later the old watchdog marked the stream unplayable. Changing to another channel and back fixed it every time.

### Root Cause

Found with libVLC debug logging (VLC 3.0.23):

1. PlutoTV serves HLS with **separate renditions**: one video playlist, two audio playlists (English and English Audio-Description) and a WebVTT subtitle playlist.
2. Ads are stitched in on the server. Each ad boundary is an `#EXT-X-DISCONTINUITY`: timestamps reset and the codec parameters may change.
3. At each boundary VLC 3's adaptive (HLS) demuxer logs `Ending demuxer stream. [discontinuity]` and restarts. With separate renditions it frequently never resumes: the demuxer position (`cur` in `cached.i_time` log lines) **freezes**, even though VLC keeps refreshing the playlists and downloading new segments.
4. VLC does not report an error. It stays in `.buffering`/`.playing`, and `mediaPlayerTimeChanged` keeps firing with an unchanged time.

Reloading the stream (a fresh `VLCMedia`) always recovers, because it starts a new demuxer at the live edge. That is exactly what the manual channel switch did.

### What Did Not Fix It

- **VLC media options.** The existing discontinuity-related options (`no-ts-trust-pcr`, `clock-jitter`, etc.) don't prevent the freeze.
- **Software decoding.** The first logs showed `VT-DS err=-12906` (VideoToolbox could not create a decoder), which pointed at the decoder. Forcing avcodec (`forceSoftwareDecode`, `"codec": "avcodec,all"`) removed those errors, but the freezes continued. The decoder was not the cause.
- **`avcodec-debug`.** Not used: the stall is in the demuxer/clock, upstream of the decoder, and the output is extremely noisy.

### The Fix

- **IPTV plays in AVPlayer first.** AVFoundation handles HLS discontinuities and separate renditions natively; PlutoTV ad breaks play seamlessly.
- **VLC stays as the fallback** for IPTV streams AVPlayer can't play, and for all HDHomeRun channels.
- **The VLC watchdog** detects a frozen stream within about 3 seconds and reloads it, so streams that do end up in VLC recover automatically.
- **VLC moved to libVLC 4.** VLCKit 3 (TVVLCKit / MobileVLCKit via CocoaPods) was replaced by the `SwiftVLC` Swift package (libVLC 4), which rewrote HLS adaptive streaming and discontinuity handling. The watchdog rules were kept unchanged.

## Why Two Players

| | AVPlayer | VLC (SwiftVLC / libVLC 4) |
|---|---|---|
| HLS ad insertion / discontinuities | Seamless | VLC 3 froze; libVLC 4 handles them better, and the watchdog reloads any stall |
| Separate audio/subtitle renditions | Native media selection | Supported, but fragile at discontinuities |
| Raw MPEG-TS over HTTP (HDHomeRun) | Not supported | Supported |
| Format/codec coverage | HLS and Apple-supported codecs only | Very broad |
| Decoding | Hardware (VideoToolbox) | libVLC 4 defaults (hardware where available) |
| Volume range | 0–100% | 0–200% (amplification) |

AVPlayer earlier had stall problems with some IPTV streams, which is why VLC had been the only player. The AVPlayer watchdog now catches those cases and hands the stream to VLC instead of leaving it stuck.

## Player Selection Flow

```mermaid
flowchart TD
    A[Channel selected] --> B{IPTV channel?}
    B -- No: HDHomeRun --> V[VLCPlayerView]
    B -- Yes --> C{URL in avPlayerFailedURLs?}
    C -- Yes --> V
    C -- No --> P[AVPlayerView]
    P --> W{AVPlayer watchdog:<br/>playing OK?}
    W -- Yes --> P
    W -- No --> F["onPlaybackFailure(url)<br/>insert URL into avPlayerFailedURLs"]
    F --> V
    V --> X{VLC watchdog}
    X -- progressing --> V
    X -- stalled after playing --> R[Reload stream<br/>up to 3 times]
    R --> V
    X -- never played / reloads exhausted --> U[UnplayableStreamOverlay]
```

- `avPlayerFailedURLs` is `@State` in `UnifiedPlayerView`. A stream that failed in AVPlayer stays on VLC for the rest of the app session; it is not persisted across launches.
- `VLCPlayerView` also covers "no channel selected" (VLC handles a `nil` channel by stopping).

## AVPlayer Watchdog (`AVPlaybackController`)

AVPlayer rarely reports failure for live streams it can't really play: it may wait forever, stall, or play audio with no video. `checkPlayback()` runs once per second and calls `onPlaybackFailure` (once per load) when any rule trips:

| Rule | Threshold | Typical cause |
|---|---|---|
| `AVPlayerItem.status == .failed` | Immediate | Unsupported format, network/HTTP error |
| Playback did not start | `startupTimeout` = 10s | Stream never becomes playable |
| No progress after starting | `stallTimeout` = 6s | Mid-stream stall (AVPlayer re-buffers short hiccups itself) |
| Audio plays but no video frame is displayed | `videoStartTimeout` = 5s after start | Video can't be decoded (seen on the tvOS Simulator: `VT-DS err=-8969`, audio only) |

Notes:

- **Progress** means `timeControlStatus == .playing` and `currentTime()` changed since the last check.
- **Video check:** it uses `AVPlayerLayer.isReadyForDisplay`, so it only applies when the item has a video track. Audio-only streams pass.
- **Polling instead of KVO:** this keeps all state on the main actor.
- **Overlay:** AVPlayer never shows the unplayable overlay itself. VLC gets the stream and its watchdog makes the final call.

## VLC Watchdog (`SwiftVLCPlaybackController`)

```mermaid
stateDiagram-v2
    [*] --> Startup: load / resume / reload
    Startup --> Playing: playback time advances
    Startup --> Unplayable: no progress for 7s and never played
    Startup --> Reloading: no progress for 7s after a previous play
    Playing --> Reloading: no progress for 3s
    Reloading --> Startup: fresh Media, play
    Reloading --> Unplayable: 3 reloads without 20s of healthy playback
    Playing --> Playing: 20s healthy after a reload resets the reload budget
    Unplayable --> [*]: user selects another channel
```

| Item | Value | Why |
|---|---|---|
| Progress signal | `player.currentTime` actually changes while `.playing` | VLC 3 stayed in `.playing` while frozen |
| `startupStallThreshold` | 7s | Opening, reloading and resuming take a few seconds |
| `midStreamStallThreshold` | 3s | Once playing, a 3s freeze is treated as a stuck demuxer |
| `maxStallRecoveries` | 3 | Prevents endless reload loops on a broken stream |
| `stallRecoveryResetInterval` | 20s | Ad breaks put a discontinuity every 30–60s, so each break needs a fresh budget |

How it works:

- **Startup vs mid-stream:** `lastPlaybackTime == nil` marks startup. It is reset whenever monitoring (re)starts.
- **Unplayable:** sets `isStreamUnplayable`. `VLCPlayerView` shows `UnplayableStreamOverlay` and the controller stops the player. Selecting a different channel clears the flag.
- **VLC errors:** libVLC's own error state/event is handled separately: up to `maxErrorRetries` (3) retries in `handleError()`.

### A/V Drift Reload

On HDHomeRun streams, audio and video could drift apart after a blip (lost packets) or an ad break, and only a channel change put them back in sync. libVLC has no A/V offset API, but it logs how late audio or video is, so the controller watches those warnings (in every build) and reloads the stream when the drift is too large.

| Item | Value | Why |
|---|---|---|
| Signals | `picture is too late to be displayed (missing N ms)` (video), `playback (way) too late (N µs)` (audio) | libVLC's own lateness warnings |
| `driftThreshold` | 500 ms | Short bursts (up to ~400 ms) recover by themselves |
| `driftStartupGrace` | 10s after `.playing` | Startup bursts of ~1s are normal |
| `driftReloadCooldown` | 30s | A channel can't get stuck reloading |

- The reload is `restartCurrentStream()`: fresh media for the same URL, the same thing a channel change does.
- No reload while paused. Drift reloads don't count toward `maxStallRecoveries`.

### Clock Master

libVLC 4's default clock (`clock-master` "auto", audio drives the clock) is kept on purpose. `clock-master=input` (follow the stream's PCR, as VLC 3 did) was tried and made audio cut in and out: audio was always ~200 ms "too late" for the input clock, so libVLC flushed its buffers every 2–3 s (`playback way too late (…): flushing buffers`).

### Audio Session After the Boot Chime

The app has one `AVAudioSession`. The boot chime (`BootSoundPlayer` in `BootSplashView.swift`) uses `.ambient`. When it finishes (or can't play), it switches the session to `.playback` + `.moviePlayback`, so the players start on a TV-appropriate session.

## iOS: Calls, Background Playback and Picture in Picture

iPhone and iPad only. `PlaybackSession` (`Player/Session/PlaybackSession.swift`) holds the rules both players follow. Each player asks `allowsPlayback(in: scenePhase)` instead of checking for an active scene. When the answer turns false, the player stops. When it turns true again, the player reloads, so playback always rejoins the live stream. tvOS and macOS keep the old rule: play only while the scene is active.

| Situation | Plays? | Why |
|---|---|---|
| App on screen (`.active`) | Yes | |
| Control Center, Notification Center, call banner, app switcher (`.inactive`) | Yes | The app is still on screen; this used to stop playback |
| App in the background, Picture in Picture showing | Yes | Video continues in the PiP window |
| App in the background, Background Playback on | Yes | Audio continues (e.g. phone locked) |
| PiP closed with its X while in the background | No, until the app is opened again | Like Apple's TV app.  Now Playing is cleared and the audio session released, so the app doesn't stay in the Dynamic Island or on the lock screen |
| Audio interruption (call, alarm, Siri) | No | A stop, not a pause; see below |

- **Interruptions (F2):** when an interruption begins, playback stops. When it ends, playback rejoins the live stream if it was playing before and iOS sends `.shouldResume`. Otherwise it loads paused and the play badge shows. iOS doesn't promise an "ended" for every "began", so if the app is back on screen and still interrupted 3 seconds later, it ends as paused.
- **Background Playback (F3):** Settings → Playback → Background Playback, on by default (`PlaybackSession.isBackgroundPlaybackEnabledKey`). It keeps audio playing in the background, and lets PiP start by itself when going to the Home Screen. Needs `UIBackgroundModes` `audio` in the iOS Info.plist.
- **Now Playing (F3):** Control Center and the lock screen show the channel name, "Channel N" and the logo. The logo is drawn on a square in the guide's logo tile colors (`GuideColors.channelCell` with 8% white), because Now Playing artwork goes through JPEG, which has no transparency. Play/pause there set `isPlayerPaused`; skip and seek are off (live TV).
- **Picture in Picture (F4):** a PiP button in the iOS player controls, shown when the current player can do PiP. AVPlayer uses `AVPictureInPictureController` (`AVPlayerPictureInPicture`). VLC uses SwiftVLC's `PiPVideoView` in place of `VideoView` on iOS. "Return to app" closes the app menu so the video shows. Neither player reliably reports why PiP closed, so `pictureInPictureDidStop()` waits 1 second: if the app is still in the background, the X closed it.
- **Pause isn't saved:** `isPlayerPaused` is no longer stored in UserDefaults; every launch starts playing.
- **Main actor and system callbacks:** the Now Playing artwork closure and the PiP "possible" KVO closure are made in `nonisolated` helpers. iOS calls them on its own queues, and closures made inside these main actor classes would stop the app when called off the main thread.

## Related Fix: VLC Audio Track Selection

With VLCKit 3, track "indexes" were elementary stream (ES) ids tied to one media instance. Stale ids after reloads selected the wrong rendition, and a late-arriving audio rendition led to a `-1` selection, which VLC treats as **Disable** (silent audio).

The SwiftVLC player avoids both:

- **Reset on new media:** track state is cleared whenever new media loads or reloads.
- **Republish on `.tracksChanged`:** late audio renditions appear in the menu when libVLC reports them; no polling.
- **Keep VLC's default:** the selection starts as the track libVLC already chose; `-1` means "no selection", never "disable".
- **Validate before applying:** `TrackItem.index` is a position in the current track list and is range-checked, so a stale index can't disable or misselect audio.

## Audio & Subtitle Menus

`PlayerOverlay` shows the audio-track and closed-caption menus whenever `appState.availableAudioTracks` / `availableSubtitleTracks` are non-empty. Both players publish into the same `AppStateProvider` properties:

| | VLC | AVPlayer |
|---|---|---|
| Track source | `player.audioTracks` / `subtitleTracks` | HLS media selection groups (`.audible`, `.legible`) |
| `TrackItem.index` | Position in the track list | Position in the option list |
| Subtitles offered | First subtitle track only (intentional) | All non-forced subtitle/caption options |
| "Off" | `-1` | `-1` (`select(nil, in: legibleGroup)`) |

The menus use an inline `Picker` so the selected item gets a native checkmark on iOS, tvOS and macOS. On macOS they also use `.menuIndicator(.hidden)` and a plain button style to match the round overlay buttons.

## Diagnostics

Useful console lines:

| Log line | Meaning |
|---|---|
| `AVPlayer: Playback started for …` | AVPlayer is progressing |
| `AVPlayer: Video rendering confirmed …` | First video frame displayed |
| `AVPlayer: Unable to play … (reason) - falling back to VLC` | AVPlayer watchdog gave up; VLC takes over |
| `SwiftVLC: No playback progress for Xs (threshold Ys) …` | VLC watchdog detected a freeze |
| `SwiftVLC: Playback stalled mid-stream … reloading attempt n of 3` | VLC reload in progress |
| `SwiftVLC: Playback healthy since last stall recovery - resetting recovery count` | Reload budget restored |
| `SwiftVLC: Marking stream as unplayable: …` | Final failure; overlay shown |
| `SwiftVLC: A/V drift of N ms (limit 500 ms) - reloading stream. libVLC: …` | Drift reload in progress |
| `AVPlayer: Detected N audio tracks and M subtitle tracks …` | Track menus populated |
| `PlaybackSession: Audio interrupted - stopping playback …` | Call, alarm or Siri took the audio |
| `PlaybackSession: Audio interruption ended - resuming live` / `staying paused` | Interruption over |
| `PlaybackSession: Picture in Picture closed in the background - stopping playback` | PiP closed with its X |

libVLC's own log is forwarded to the app log in DEBUG builds at `.error` (`libVLC [module] message`). To investigate VLC stalls, temporarily lower `minimumLevel` in `startLibVLCLoggingIfNeeded()` in `SwiftVLCPlayerView.swift` and look for:

- `Ending demuxer stream. [discontinuity]` at the ad boundary.
- A `cur` value in `cached.i_time … cur …` lines that stops changing.
- `buffer too late (…): dropped` / `More than 11 late frames` (A/V clock drift after a discontinuity).

## Known Limitations & Future Work

- **VLC media options are minimal.** libVLC 4 runs with its defaults plus `network-caching=1000` and `http-reconnect`. The VLC 3 tuning options (and `forceSoftwareDecode`) were not carried over; add them back only if a need is shown. `clock-master=input` was tried and reverted (see Clock Master).
- **Drift detection relies on libVLC's warnings.** If audio falls behind video without libVLC logging it as late, the drift reload won't trigger; `no-ts-trust-pcr` is the next thing to try.
- **The fallback lasts only one session.** A stream that fails in AVPlayer goes back to AVPlayer on the next launch.
- **AVPlayer volume is capped.** App volume settings above 100 play at normal level, because AVPlayer can't amplify.
- **VLC subtitles don't show in PiP.** SwiftVLC's native iOS PiP shows the video only.
- **SwiftVLC audio session warnings.** Xcode flags "AVAudioSession Hang Risk" in SwiftVLC's `PiPController+AudioSession.swift` (it sets up the session on the main thread). It's package code, left as is.
- **VLC PiP needs a device.** SwiftVLC reports PiP as unavailable on the iOS Simulator.
- **The Simulator differs from devices.** The tvOS Simulator can't decode video for some streams in AVPlayer (BBC Top Gear), and the iOS device plays them fine. Fallback covers it, but test on devices.

## Source Files

Paths are relative to `HeckYeahTV/Source/UserInterface/Player/`.

| File | Role |
|---|---|
| `Engine/UnifiedPlayerView.swift` | Chooses AVPlayer or VLC per channel; tracks AVPlayer-failed URLs |
| `Engine/AVPlayer/AVPlayerView.swift` | `AVPlayerView`, `AVPlaybackController` (watchdog, track selection), `AVPlayerLayer` view |
| `Engine/VLCPlayer/VLCPlayerView.swift` | VLC host view; unplayable overlay and switching indicator |
| `Engine/VLCPlayer/SwiftVLCPlayerView.swift` | `SwiftVLCPlayerView`, `SwiftVLCPlaybackController` (libVLC 4 player, media options, watchdog and reload, track handling) |
| `Diagnostics/Watchdog.swift` | Shared once-per-second polling actor used by both players |
| `Session/PlaybackSession.swift` | iOS: interruptions, background playback, Now Playing, PiP controls |
| `Session/AVPlayerPictureInPicture.swift` | iOS: AVPlayer's Picture in Picture |
| `Overlay/Views/PlayerOverlay.swift` | Audio track and closed caption menus; PiP button (iOS) |
