# Spovinyl — Plan

Status: M0, M1, M2, and the requested M3 parts built; the newest IPA is on the `latest-ipa` release. Release `v0.3.0` adds the crate: pinned Spotify records saved on the device, added by pasting a link, played on tap, and removed by tap-and-hold. Release `v0.3.1` reconnects to Spotify quietly, saves the access token in the Keychain, changes the room background to blue-green, and makes the record sheen brighter. Release `v0.3.2` fills the round label with cover art. Release `v0.4.0` adds the like button, the settings sheet, long-term token refresh, shuffle and repeat, last-track restore, crate options, and a cleaner turntable screen. Release `v0.4.1` adds the old Spotify-app sign-in as an automatic fallback when web sign-in fails, plus a manual "Use Spotify app sign-in" button. Release `v0.4.2` makes the round cover label larger (60% of the record diameter) so the artwork is easier to see. Release `v0.5.0` adds Apple Music as a second music source, with a music source switch in Settings. Apple Music uses the device's Music library and the system Music app (Media Player framework), so it needs no sign-in, key, or paid developer account. It is the default source. Spotify stays available. Release `v0.5.1` moves the source change and the Apple Music connect work out of the SwiftUI view update, and asks for library access with the async API. Release `v0.5.2` stops Apple Music from reading the Music app state at launch or in a one-second loop, reads it only after Music app events, on return from the Music app, or with Refresh, keeps the Apple Music connection across backgrounding, checks the usage text before asking for access, and adds a last-run note in Settings for device diagnosis. Release `v0.5.3` stops Apple Music from reading the player when the playback-state notification fires, sends play, pause, skip, seek, shuffle, repeat, and crate play commands after the button update, waits 0.5 s before reading on a track change, and adds finer step markers to the last-run note. Release `v0.5.4` moves the Apple Music play/pause screen update out of the tap, adds earlier step markers, and writes a short stack trace into the last-run note for a system signal. Release `v0.5.5` guards playback position, duration, and time labels against NaN and infinity, which crashed the control bar when the app returned to the foreground.

## 1. What we build

A personal iOS/iPadOS app that looks and feels like a vinyl turntable, and plays music from Apple Music or Spotify.

- The audio plays in the official service app: the Music app for Apple Music, or the Spotify app for Spotify. Our app is the turntable: it sends commands and shows what is playing.
- Our app stores no music and has no audio engine.
- Apple Music (default): plays from the user's own Apple Music library. It uses the Media Player framework with the system Music player, so it needs no Apple Developer key, no entitlement, and no sign-in inside Spovinyl. An Apple Music subscription is needed for cloud and streaming songs. Like is disabled because this library access is read-only.
- Spotify: needs the Spotify app installed and a Spotify Premium account.
- Target: an IPA for the user's own iPhone/iPad. No App Store release, no sharing.

## 2. Can it work? (checked December 2026)

| Point | Finding |
|---|---|
| Playback control | The Spotify iOS SDK ("App Remote") can play, pause, resume, seek, skip, and play any Spotify URI. It also gives the current track, artist, album, position, context (playlist/album), and playback restrictions. |
| Album art | The SDK gives art only as an image object (not a URL). Load it with the SDK image call. |
| No server needed | App Remote alone needs no backend. Spotify login happens through the Spotify app. |
| Spotify developer app | Since 8 Dec 2026, Spotify has a "Personal" tier: sign up and start building at once. The owner needs Premium. Limit: owner plus 5 other users. This fits our use. |
| SDK state | Latest release v5.0.1 (Aug 2025). Install with Swift Package Manager or add `SpotifyiOS.xcframework` to the project. |
| Testing | App Remote does not work in the iOS Simulator. All tests run on the real iPad. |
| Known risks | Open reports (2026): login callback fails with `unknown_error` on iOS 26.4.2 + Spotify 9.1.48; some player calls fail after connect; the content API (browse home/library) is unreliable and returns at most 20 items. |

### What the risks mean

- We must prove Spotify login and control on the real iPad **before** we build the UI. This is Milestone 0.
- Fallback if Spotify-app login is broken on the current version: get a token with the Spotify Web API (login with PKCE, in-app, no secret, no server) that includes the `app-remote-control` scope, then give that token to App Remote and call `connect()`.
- Do not depend on the SDK content API for browsing. Pin records by URI (paste a Spotify link). Later, if needed, list playlists with the Web API.

## 3. App design

### Look

A blue-green listening room: the record and tonearm float on a mid-tone blue-green room background so the black vinyl stands out, with cream text and one warm accent color. No cabinet, no neon, no glass.

### Screens

1. **Turntable** (main, always shows what Spotify plays — also when playback was started on the phone or another device)
   - **Record:** black disc with groove rings and a light sheen. It fills the screen (about 96% of the width when height permits) and has no cabinet around it. The spin follows the playback position and stops on pause. The visual speed is 1/8 of the real 33⅓ RPM (25 degrees per second, 14.4 seconds per turn) so it looks calm. The center label holds the album art, shown still and unedited (no spin, blur, or overlay, per Spotify rules). The round label covers 60% of the record diameter, so the art is large; the art fills the label and is clipped to the circle at the four corners, as the user asked, so no square edge shows.
   - **Tonearm:** a pivot base, arm, and small rest post sit on the room background. The arm rests to the right of the record when paused/disconnected; it swings over the record when playing, with the stylus on the grooves. Drag the record or the scrubber below to seek. The scrubber below the deck is the only progress display.
   - **Controls:** shuffle and repeat toggles, scrubber, large play/pause (a round knob), previous/next, and a heart like button that adds or removes the current track from Liked Songs in Spotify. Disabled when Spotify reports a restriction (Free accounts). A short note ("Saved to Liked Songs" / "Removed from Liked Songs") appears after a like change, with a light tap.
   - **Song details:** title, artist, and album as plain text. The "From …" line, the "Playback by Spotify" line, and the OPEN SPOTIFY link are removed from the turntable to reduce clutter; attribution and the spotify.com link stay in Settings > About.
2. **Crate:** a shelf of pinned records (tracks, albums, playlists, artists, podcasts). Add by pasting a full Spotify link or URI. The app reads the title, subtitle, and cover from Spotify; if that read fails, the user can give a name and the record still plays. Tap a sleeve to play it on the turntable. Tap-and-hold to remove it (the pin is removed, not the Spotify library item). Empty state explains how to add one. Opened from the `CRATE` button in the turntable header.
3. **Connect / Settings sheet:** Opened from the gear button in the turntable header. Connect or reconnect to Spotify, account info (account and on-demand playback state), add record, about + open.spotify.com link. Shows clear messages for: Spotify app missing, not Premium (on-demand playback limited), connection lost, token expired. Built in v0.4.0.

### Layout

- The vinyl is the focus of the screen and fills it; there is no box around it.
- iPad landscape: vinyl and tonearm left (largest part), song details and controls in a column on the right.
- iPad portrait: vinyl and tonearm top, song details as plain text below (no card), transport controls at the bottom.
- iPhone: vinyl and tonearm fill the screen width, song details as plain text below (no card), transport controls at the bottom; crate in a second tab.
- Universal app (iPhone + iPad), adaptive with size classes.

### Motion and sound

- Spin is driven by playback state, not by a local audio clock. Rotation speed slows with a short ease-out when paused.
- "Reduce Motion" on: no continuous spin; show a static "playing" marker beside the record instead.
- No sound effects. Music comes from Spotify. Our app never plays audio, so it needs no background-audio mode.

### Accessibility

- VoiceOver labels and actions for play/pause, seek, previous/next, add record.
- Dynamic Type for all text. Hit targets at least 44 pt.
- The status is never shown by color or motion alone.

### Spotify rules we follow

- App name and icon do not include or copy the Spotify brand. "Spovinyl" is fine.
- Album art is shown as provided, not cropped, blurred, animated, or covered.
- Track, artist, and album text comes unmodified from Spotify.
- Spotify logo/icon attribution and a link back to Spotify appear on the playing screen.
- Playback restrictions from Spotify decide which controls are enabled.

## 4. Technical design

- **Stack:** Swift, SwiftUI, iOS/iPadOS 17 or 18+ (decide from the iPad's version). One Xcode project, one app target. Spotify SDK as a binary dependency (SPM or `SpotifyiOS.xcframework` in the repo). No third-party libraries unless needed.
- **Structure:**
  - `SpotifyController` (`@MainActor`, `ObservableObject`): wraps `SPTAppRemote`; handles `authorizeAndPlayURI`, token callback, connect/disconnect, player-state subscription, image loading. `TokenStore` saves the access token in the Keychain for quiet reconnects.
  - `PlaybackModel`: UI state built from `SPTAppRemotePlayerState` — title, artist, album, duration, isPaused, restrictions, shuffle/repeat, artwork `UIImage`.
  - `VinylClock`: adds elapsed time to the last known position while playing (Spotify only sends state changes, not ticks). Drives record spin and progress.
  - `RecordStore`: pinned records saved in `UserDefaults` (URI, title, image).
  - Views: `TurntableView`, `RecordView`, `TonearmView`, `ControlBar`, `CrateView`, `ConnectSheet`.
- **Data flow:** UI action → `SpotifyController` → Spotify app. Spotify app → SDK callbacks → `PlaybackModel` → views.
- **Lifecycle:** on launch and on foreground, reconnect with the saved Keychain token and fetch state without the Spotify login screen. Keep the last song on screen with a small offline/reconnecting status. If the token expired, run the authorize flow again when the user taps Reconnect (or refresh silently when using the Web API fallback token).
- **Info.plist:** URL scheme for the redirect URI; `LSApplicationQueriesSchemes` = `spotify`; `NSAppTransportSecurity` default. No special entitlements.
- **Spotify dashboard:** one app named "Spovinyl" with redirect URI `spovinyl://callback` and the app's bundle ID (e.g. `com.<name>.spovinyl`). Client ID kept in a config file (not a secret, but not published).

## 5. Build and IPA delivery (set)

Decisions: free Apple ID only, Spotify Premium, iPadOS 26, iPad only for daily use. The user installs the IPA with their own tool (SideStore is not part of this plan).

**GitHub Actions builds an unsigned IPA.**
- Runner: `macos-26` with Xcode 26. XcodeGen generates `Spovinyl.xcodeproj` from `project.yml`.
- Build for device with signing off (`CODE_SIGNING_ALLOWED=NO`), then pack `Payload/Spovinyl.app` into `Spovinyl.ipa`.
- The workflow fails if `SpotifyiOS.framework` is missing from the IPA.
- The IPA is uploaded as the artifact `Spovinyl-unsigned-ipa` on every run.
- On every branch push, the IPA is also attached to the prerelease `latest-ipa`: https://github.com/hunkyn/spovinyl/releases/download/latest-ipa/Spovinyl.ipa
- On a version tag push (`v*`), the workflow checks that the tag matches `CFBundleShortVersionString` in `project.yml` and publishes a versioned release tagged with that version (asset `Spovinyl.ipa`, marked latest). Tags do not update `latest-ipa`; branch pushes do not create versioned releases.
- The private repo has about 193 macOS minutes per month on the free plan. One build takes a few minutes.
- The Spotify Client ID is not a secret. The workflow reads the optional repository variable `SPOTIFY_CLIENT_ID` and writes it into `Spovinyl/Config.swift`; without the variable the app builds with a placeholder and shows a setup hint.

**Not in scope:** SideStore/AltStore setup, paid Apple Developer Program, TestFlight.

**Config values that must match:** Spotify dashboard app "Spovinyl" (redirect URI `spovinyl://callback`, bundle ID `com.spovinyl.app`), the Xcode project, and the Info.plist URL scheme.

## 6. Milestones

- **M0 — Risk check (first):** create the empty Xcode project and the GitHub Actions build. Install the app on the iPad. Add a bare Spotify connect test: login, connect, show track title/artist, play/pause. This proves the build chain, signing, and Spotify login on the real device. If login fails, test the Web API PKCE token fallback before going on.
- **M1 — Turntable core:** now-playing state, record spin, tonearm, album art sleeve, progress, play/pause, seek, previous/next, reconnect on foreground, error states.
- **M2 — Crate:** add/remove pinned records by URI, play them, cover images (built in v0.3.0). Like button added in v0.4.0.
- **M3 — Finish:** iPad/iPhone layouts, empty/error/restriction states, accessibility, Reduce Motion, app icon, settings sheet. Final personal IPA and short install notes.

## 7. Decisions (set)

1. Free Apple ID only; no paid Apple Developer Program.
2. The user installs the unsigned IPA. SideStore setup is not needed.
3. iPadOS 26.
4. Spotify Premium: yes.

## 8. Milestone 0 status

Build side (done):
1. `project.yml` (XcodeGen): SwiftUI app target, iOS 17+, Spotify SDK v5.0.1 from `Vendor/SpotifyiOS.xcframework`.
2. `.github/workflows/build-ipa.yml`: generates the project, builds unsigned, packs the IPA, checks the Spotify framework, uploads the artifact, updates the `latest-ipa` release.
3. Connection test screen: authorize, connect, show track/artist/album/art/position, play/pause, error messages, setup hint when the Client ID is missing.
4. Merged to `main`; tag `v0.1.0`; versioned release flow added to the workflow.

User side (needed for the Spotify login test):
1. Create the Spotify developer app: name "Spovinyl", redirect URI `spovinyl://callback`, bundle ID `com.spovinyl.app`.
2. Send the Client ID, or set it as the repository variable `SPOTIFY_CLIENT_ID`.
3. Install the unsigned IPA with the chosen tool on the iPad and test.

## 9. Milestone 1 status

Built (version 0.2.3, build 5):
1. `SpotifyController`: now-playing state (track, artist, album, art, duration, position, pause state, playback restrictions), seek, previous/next, play/pause, reconnect and state refresh on foreground.
2. Turntable screen (`ContentView`, `TurntableDeck`, `RecordView`, `TonearmView`, `ControlBar`, `Theme`): walnut plinth, record whose angle comes from the playback position, tonearm, scrubber with time labels, drag on the record or the scrubber to seek, play/pause knob, previous/next, connect panel, error banner, "OPEN SPOTIFY" link, Reduce Motion support (no spin, static Playing marker), app icon (`Spovinyl/Assets.xcassets`, drawn by `tools/make_icon.py`).
3. Version 0.2.1 fixes: the tonearm angles come from the pivot and record center, so the stylus lands on the grooves while playing; the arm rests on a small post on the plinth when not playing, fully visible; the progress ring on the record is removed (one progress control below); the spin updates at 60 Hz.
4. Version 0.2.2 changes: the visual spin is 1/8 of the real LP speed (25 degrees per second, 14.4 seconds per turn) and still comes from the playback position, so it stays in sync with Spotify; the album art replaces the cream label text at the center of the record and stays still (Spotify rule); the sleeve card is removed and `SleeveView.swift` is deleted; song details are plain text under the deck (centered in portrait, left in landscape); the transport controls (previous, play/pause, next) sit at the bottom of the screen.
5. Version 0.2.3 changes: the walnut plinth and its wood grain are removed; the record is sized from the deck (up to 96% of the width, or 79% of the height) so it fills the screen; the tonearm pivot, base, arm, and a small rest post sit on the dark room background; the arm rests at -25 degrees to the right of the record; song details and controls stay at the bottom on iPhone and in the right column on iPad.
6. Not yet checked on a device: the device test of the Spotify login and the turntable (M0 and M1).

## 10. Milestone 2 status

Built (version 0.3.0, build 6):
1. `RecordStore.swift`: `PinnedRecord` model (URI, kind, title, subtitle, cover PNG data) saved as JSON in `UserDefaults`; `RecordLink` turns `open.spotify.com` links (including `/intl-xx/` and `/user/<name>/playlist/<id>`) and `spotify:` URIs into a Spotify URI, with a duplicate check.
2. `SpotifyController`: `play(uri:completion:)` asks the Spotify app to play a pinned record and updates the turntable state; `fetchRecordDetails(uri:completion:)` reads `SPTAppRemoteContentItem` title, subtitle, and cover image from the Spotify app.
3. `CrateView.swift`: crate sheet opened from the `CRATE` header button; pinned record grid with covers shown unchanged, add sheet with Paste button and optional name, tap to play and return to the turntable, tap-and-hold to remove with a confirmation, empty state, error banner, and VoiceOver labels/actions.
4. Not yet checked on a device: the crate flow (add, cover, play, remove) needs the real iPad and Spotify connection.

## 11. Version 0.3.1 status

Built (version 0.3.1, build 7):
1. `TokenStore.swift`: saves the Spotify access token in the Keychain (`AfterFirstUnlockThisDeviceOnly`), so the app can reconnect after a relaunch without the Spotify login screen.
2. Quiet reconnect: the app reconnects with the saved token on launch, on foreground, and once after an unexpected drop. The last track, details, and album art stay on screen. A small status pill shows Reconnecting or Offline, and a short offline note with a Reconnect button replaces the controls only while Spotify is not connected. The big connect panel appears only when there is no last song.
3. Background: the room background is now blue-green, so the black vinyl stands out. The groove and sheen highlights are brighter, so the slow spin is easier to see.
4. Not yet checked on a device: Keychain reconnect after relaunch, quiet reconnect while backgrounded, and how the new background looks on the iPad.
5. Version 0.3.2: the cover art fills the entire round center label and is clipped to the circle, so the square edge no longer shows. The art stays still; the four corners of the square are cut by the circle.

## 12. Milestone 3 status

Built (version 0.4.0, build 10):
1. Like button: `SpotifyController` reads `track.isSaved`, checks the saved state with `fetchLibraryState(forURI:callback:)` when a song starts, and adds or removes the current track in Liked Songs through `SPTAppRemoteUserAPI` (`addItemToLibrary(withURI:callback:)`, `removeItemFromLibrary(withURI:callback:)`). The heart sits at the left of the transport row, fills with the accent color when saved, shows a spinner while Spotify replies, gives a light tap, and shows a short "Saved to Liked Songs" / "Removed from Liked Songs" note. It is disabled for episodes and when no track plays. It also reads `SPTAppRemoteUserCapabilities.canPlayOnDemand` for the settings sheet.
2. Settings sheet (`SettingsView.swift`): opened from the gear button in the turntable header. Sections: Spotify connection (status, clear messages for app missing, connection lost, expired access, on-demand playback limited, Connect/Reconnect/Allow access again button), Open Spotify button, Forget token button with confirmation (clears Keychain tokens and the last song, shows Connect again), Spotify account note, Crate (pinned count and Add record sheet), About (version/build, personal-use note, open.spotify.com link, Spotify attribution).
3. Long-term sign-in: `SpotifyAuth.swift` signs in with Spotify via PKCE in an `ASWebAuthenticationSession` window (scope `app-remote-control`, no secret, no server). `TokenStore.swift` saves the access token, refresh token, and expiry together in the Keychain (old plain-token entries migrate on read). `SpotifyController` refreshes an expired access token with the refresh token before connecting and retries once when Spotify rejects the token. If refresh fails, tokens are cleared and the app shows "Spotify access expired" with Allow access again. After web sign-in, the app tries App Remote connect and opens Spotify once if needed.
4. Persistence: `LastTrackStore.swift` saves the last track and cover PNG in UserDefaults, and `SpotifyController` restores it on launch, so the turntable shows the last song while it reconnects after a full close.
5. Shuffle and repeat: `SpotifyController` reads `playbackOptions.isShuffling` and `repeatMode`, and calls `setShuffle(_:callback:)` and `setRepeatMode(_:callback:)`. `ControlBar` adds compact Shuffle and Repeat buttons (off, all, one) above the scrubber, disabled by Spotify restrictions.
6. Small-phone header: `ContentView` header uses `ViewThatFits` to drop the CRATE text, then the SPOVINYL brand, when width is tight.
7. Crate: `RecordStore.rename(_:to:)`; `CrateView` marks the now-playing record with an accent cover outline and a NOW PLAYING label (matches track URI or context URI), adds an options menu and long-press options for Play, Rename, Open in Spotify, and Remove (with confirmation), a rename alert, and VoiceOver actions.
8. Turntable screen cleanup: removed the "From …" line and the "Playback by Spotify" / OPEN SPOTIFY footer; attribution and link remain in Settings > About.
9. Version 0.4.1 fallback: if the web sign-in page fails, returns a redirect error, or token exchange fails, `SpotifyController` automatically calls the old Spotify-app sign-in (`authorizeAndPlayURI("")`), keeps the token received on `spovinyl://callback`, and connects. The connect panel and Settings also show a manual "Use Spotify app sign-in" button; if the Spotify app is missing, the message says so.
10. Version 0.4.2: the round cover label grows from 48% to 60% of the record diameter (the cover area is about 56% larger). The grooves and sheen still show around the label.
11. Not yet checked on a device: web sign-in and PKCE redirect with the Spotify dashboard setting, token refresh and expired-token path, opening Spotify after sign-in, like/unlike and saved-state checks, shuffle/repeat, last-track restore after a full close, crate options/rename/open, settings layout, and small-phone header.

## 13. Version 0.5.2 status

Built (version 0.5.2, build 15):
1. `Diagnostics.swift`: keeps a short step log in Application Support, catches uncaught exceptions and signals, and saves a "Last run note" in Settings (with Copy and Clear) when a run stops before it closes normally.
2. `AppleMusicController`: the system Music player is made only after library access is allowed; the app opens and connects without reading the Music app state; there is no one-second polling timer; notification handlers defer and share one state read; the user reads the state by returning from the Music app or tapping Refresh; the connection stays open while the app is in the background so the return refresh works; the build checks `NSAppleMusicUsageDescription` before it calls Media Player.
3. Not yet checked on a device: Apple Music connect, returning from the Music app, Refresh, and playback control on iPhone/iPad.

## 14. Version 0.5.3 status

Built (version 0.5.3, build 16):
1. `AppleMusicController`: the playback-state notification no longer triggers a player read, because it fires during play/pause; play and pause update the screen by themselves. Play, pause, next, previous, seek, shuffle, repeat, and crate play commands run on the next run loop, after the button update. A track-change read waits 0.5 s so the Music app can finish the change. Step markers now cover each command and each read part (item, artwork, save, playback, modes).
2. Not yet checked on a device: play and pause from Spovinyl, and the other Apple Music commands.

## 15. Version 0.5.4 status

Built (version 0.5.4, build 17):
1. `AppleMusicController.togglePlayPause` only notes steps and schedules work; the screen state and the Music command run on the next run loop.
2. `Diagnostics` writes the call stack on a system signal (SIGTRAP, SIGSEGV, and so on) and puts the first 10 frames in the last-run note. App stripping is off so the frames keep their names.
3. Not yet checked on a device: play and pause after the tap change.

## 16. Version 0.5.5 status

Built (version 0.5.5, build 18):
1. The 0.5.4 stack pointed to `ControlBar.body`. The Music app can return a NaN playback time when it is idle, and `Theme.time` converted it to `Int`, which traps with signal 5.
2. `Theme.time` returns `0:00` for NaN or infinity and caps the value. `AppleMusicController` stores 0 for a non-finite position or duration and clamps the live position. `ContentView` clamps the displayed seconds and slider fraction.
3. Not yet checked on a device: reopen the app after pause and check that it stays open.

## 17. Version 0.6.0 status

Built (version 0.6.0, build 19):
1. `CrateView`: when Apple Music is connected with a song, the crate shows a "Pin playing album" button. It pins the current album with its title, artist, and cover. A pinned playing album is marked NOW PLAYING, even when playback started in the Music app.
2. `AddRecordView`: the Apple Music library picker has a search field and a Reload library button, so a large library is easier to use.
3. `AppleMusicController`: reads the current album ID from the playing item; `PlaybackModel` exposes it. Spotify stays unchanged.
4. Not yet checked on a device: pin the playing album, play it from the crate, search the library, reload the library, and check the NOW PLAYING marker.

## 18. Version 0.6.1 status

Built (version 0.6.1, build 20):
1. Media Player can give no artwork for songs streamed from Apple Music, such as radio. `AppleArtworkFetcher` now looks up the song in the public iTunes Search API by store ID, or by title and artist, and downloads a 600x600 cover. It needs no key.
2. `AppleMusicController` loads the local artwork first. When it is missing, it fetches the catalog cover, saves it with the last track, and posts a notice.
3. `RecordStore` fills in the cover on a pinned album when the cover arrives, and on launch for pinned Apple Music albums that still have no cover.
4. Not yet checked on a device: the cover on the turntable and in the crate while Apple Music radio plays.

