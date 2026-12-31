# Spovinyl

A personal vinyl-turntable app for iPhone and iPad that controls Apple Music or Spotify playback. Apple Music or Spotify plays the music. This app is the turntable.

Status: milestone 2 complete, and the requested milestone 3 parts (turntable screen, crate, quiet Spotify reconnect, round cover label, like button, settings sheet, token refresh, shuffle/repeat, last-track restore, and crate options, version 0.4.2 with Spotify-app sign-in fallback and a larger cover label). Version 0.5.0 adds Apple Music as the default music source, with a source switch in Settings, library albums and playlists in the crate, and the system Music app as the player. Spotify stays available. Version 0.5.1 fixes a crash when the source changes to Apple Music. Version 0.5.2 stops Apple Music from reading the Music app state at launch or in a loop, adds Refresh, keeps the connection while the app is away, and shows a last-run note in Settings if the app stops early. Version 0.5.3 removes the player read on playback-state changes and sends Apple Music commands after the button update. Version 0.5.4 moves the Apple Music play/pause screen update out of the tap and adds a short stack trace to the last-run note. Version 0.5.5 guards time labels and positions against NaN and infinity. Version 0.6.0 adds a one-tap \"Pin playing album\" button in the crate, a search field and reload button in the Apple Music library picker, and marks a pinned album as now playing when its song plays. Version 0.6.1 fills in missing Apple Music covers, such as radio songs, from the Apple catalog. See [PLAN.md](PLAN.md).

## Apple Music

No key or sign-in is needed for Apple Music. On first connect, allow Spovinyl to use Apple Music. Spovinyl then follows and controls the Music app and reads albums and playlists from your library. An Apple Music subscription is needed for cloud and streaming songs. The heart button is off in Apple Music mode because the library access is read-only. The full Apple Music catalog (MusicKit) is not used; it needs a paid Apple Developer Program account.

## Download the unsigned IPA

- Direct link (always the newest build of any branch): [Spovinyl.ipa](https://github.com/hunkyn/spovinyl/releases/download/latest-ipa/Spovinyl.ipa). The release is called `latest-ipa` on the Releases page.
- Versioned releases: every version tag makes its own release (for example `v0.1.0`). Download `Spovinyl.ipa` from the [Releases](https://github.com/hunkyn/spovinyl/releases) page.
- Per run: open the latest green run of the "Build unsigned IPA" workflow under Actions, then download the artifact `Spovinyl-unsigned-ipa` and unzip it.

The IPA is unsigned. Sign it with your own tool before you install it.

## Spotify developer app

Create one app at https://developer.spotify.com/dashboard with these values:

- Name: `Spovinyl`
- Redirect URI: `spovinyl://callback`
- Bundle ID: `com.spovinyl.app`

Then give the Client ID to the build. Two ways:

- Set the repository variable `SPOTIFY_CLIENT_ID` (Settings > Secrets and variables > Actions > Variables). The workflow writes it into `Spovinyl/Config.swift` during the build. It is not a secret.
- Or edit `Spovinyl/Config.swift` and replace `YOUR_SPOTIFY_CLIENT_ID`.

## Build

The build runs on GitHub Actions (`macos-26` runner, Xcode 26). The workflow is `.github/workflows/build-ipa.yml`. It does this:

1. Installs XcodeGen and generates `Spovinyl.xcodeproj` from `project.yml`.
2. Builds the app for device with signing turned off.
3. Packs `Payload/Spovinyl.app` into `Spovinyl.ipa` and checks that `SpotifyiOS.framework` is inside.
4. Uploads the IPA as an artifact.
5. On a branch push: updates the `latest-ipa` prerelease.
6. On a version tag push (`v*`): checks that the tag matches `CFBundleShortVersionString` in `project.yml`, then creates a release for that tag with `Spovinyl.ipa` and marks it as the latest release.

The Spotify SDK (v5.0.1, `SpotifyiOS.xcframework`) is committed in `Vendor/`.

## Release a new version

1. Change `CFBundleShortVersionString` (and `CFBundleVersion`) in `project.yml`.
2. Commit and push to `main`.
3. Tag the commit and push the tag:

   ```sh
   git tag v0.1.0
   git push origin v0.1.0
   ```

4. The workflow builds the IPA and publishes the release `v0.1.0`. A tag that does not match the app version fails the build.

## Project layout

- `project.yml` — XcodeGen project spec (app target, Info.plist keys, URL scheme).
- `Spovinyl/SpovinylApp.swift` — app entry, URL callback handling, scene phase handling.
- `Spovinyl/PlaybackModel.swift`, `PlaybackTypes.swift` — shared player layer: selects the music source (Apple Music or Spotify), saves the choice, and forwards state and commands.
- `Spovinyl/AppleMusicController.swift` — Apple Music player: library permission, system Music app control, now-playing state, artwork, shuffle/repeat/seek, library album and playlist list for the crate.
- `Spovinyl/AppleArtworkFetcher.swift` — finds a cover in the Apple catalog when Media Player has no artwork for a streamed song.
- `Spovinyl/Diagnostics.swift` — small step log and last-run note for finding device problems.
- `Spovinyl/SpotifyController.swift`, `TokenStore.swift`, `SpotifyAuth.swift`, `LastTrackStore.swift` — App Remote wrapper: Spotify sign-in with refresh, quiet reconnect, player state, play/pause, like, shuffle/repeat; Keychain token storage; saved last track per source.
- `Spovinyl/ContentView.swift` — main turntable screen.
- `Spovinyl/TurntableDeck.swift`, `RecordView.swift`, `TonearmView.swift`, `ControlBar.swift` — the turntable drawing, gestures, and transport controls.
- `Spovinyl/CrateView.swift`, `RecordStore.swift` — the pinned-record crate, link parsing, and local storage.
- `Spovinyl/SettingsView.swift` — the settings sheet: connection, account info, add record, and about.
- `Spovinyl/Assets.xcassets` — app icon (drawn by `tools/make_icon.py`).
- `Spovinyl/Config.swift` — Client ID, redirect URI, bundle ID.
- `Vendor/SpotifyiOS.xcframework` — Spotify iOS SDK v5.0.1.
