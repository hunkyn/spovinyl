# Spovinyl

A personal vinyl-turntable app for iPhone and iPad that controls Spotify playback. Spotify plays the music. This app is the turntable.

Status: milestone 0. Cloud build plus a small Spotify connection test screen. The turntable UI comes next. See [PLAN.md](PLAN.md).

## Download the unsigned IPA

- Direct link (always the newest build of any branch): [Spovinyl.ipa](https://github.com/hunkyn/spovinyl/releases/download/latest-ipa/Spovinyl.ipa). The release is called `latest-ipa` on the Releases page.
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
4. Uploads the IPA as an artifact and publishes it on the `latest-ipa` release.

The Spotify SDK (v5.0.1, `SpotifyiOS.xcframework`) is committed in `Vendor/`.

## Project layout

- `project.yml` — XcodeGen project spec (app target, Info.plist keys, URL scheme).
- `Spovinyl/SpovinylApp.swift` — app entry, URL callback handling, scene phase handling.
- `Spovinyl/SpotifyController.swift` — App Remote wrapper: authorize, connect, player state, play/pause.
- `Spovinyl/ContentView.swift` — connection test screen.
- `Spovinyl/Config.swift` — Client ID, redirect URI, bundle ID.
- `Vendor/SpotifyiOS.xcframework` — Spotify iOS SDK v5.0.1.
