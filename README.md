# Lyricall

Lyricall is a free, open-source menu bar app that floats synced lyrics above your Mac desktop. It follows Apple Music, Spotify and other players that share their playback details with macOS Now Playing. Lyrics come from [LRCLIB](https://lrclib.net/).

The Liquid Glass bar picks up colors from the album cover and stretches to fit the lyrics. Drag it anywhere, then lock it to click through to the window underneath.

<img src="Docs/compact.png" width="520" alt="Lyricall showing the current lyric and the next line in blue and pink glass">

<img src="Docs/compact-long.png" width="715" alt="The bar stretched to fit a longer lyric with an amber album palette">

## Install

Choose the build for your macOS version. Both are universal builds for Apple silicon and Intel Macs.

- [**macOS 26 Tahoe and later**](https://github.com/masalaempire/Lyricall/releases/tag/v0.1.0): Native Liquid Glass, as shown in the screenshots above.
- [**macOS 15 Sequoia**](https://github.com/masalaempire/Lyricall/releases/tag/v0.1.0-macos15): Compatibility build with an opaque, album-tinted background instead of Liquid Glass.

1. Download the universal `.dmg` from the release linked above. If a build is unavailable, you can [build the Tahoe version from source](#build-from-source) or follow the [Sequoia build instructions](https://github.com/masalaempire/Lyricall/blob/v0.1.0-macos15/README.md#build-from-source).
2. Open the disk image and drag **Lyricall** onto the **Applications** shortcut.
3. Eject the disk image, then open **Lyricall** from Applications. Look for the quotation bubble in the menu bar.

The app is ad-hoc signed and has no Apple notarization. If macOS blocks the first launch, review [Apple’s guidance on opening downloaded apps](https://support.apple.com/en-us/102445). Only use **System Settings → Privacy & Security → Open Anyway** if you trust the download.

To update, quit Lyricall and replace the copy in Applications with the newer version.

## Using Lyricall

Play a song or select **Preview** in the menu for a silent demonstration. **End Preview** returns to your current player without changing playback. When playback pauses or a synced match is unavailable, the bar disappears and the menu shows the status.

| Action | How it works |
| --- | --- |
| Move the lyrics | Drag anywhere on the bar. Lyricall remembers its position. |
| Lock the bar | Choose **Lock Position** to pass clicks through to the app underneath. Choose **Unlock Position** to drag again. The setting persists across launches. |
| Recenter or hide | **Reset Position** centers the bar above the Dock. **Hide Lyrics** and **Show Lyrics** control visibility. |
| Adjust sync | **Timing** changes the current song’s offset in 0.1-second steps. Plus shows lyrics sooner. Click the number to reset it. |
| Retry a lookup | Select the circular arrow to retry or reconnect to the player. |

### Appearance

- **Compact** starts 420 points wide. The bar expands around its bottom center to fit the current and upcoming lyrics, respects line breaks and wraps at the screen edge. Adjust **Min width** to change the resting width.
- **Immersive** shows [surrounding lines](Docs/immersive.png) with progressive blur. Choose 3, 5 or 7 lines. **Minimal** shows one lyric with a shadow.
- **Use album colors** tints the glass from the cover. When the cover is missing or the setting is off, the bar uses [a moss tint](Docs/fallback.png). **Shade** adjusts contrast.
- With **Reduce Motion** enabled, lines fade in place. **Reduce Transparency** gives the lyrics an opaque background.

## Compatibility and privacy

Lyricall reads the system's active Now Playing session through the private MediaRemote framework via [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter). macOS updates can affect access. A player needs to publish a title, usable artist information and a playback position. Browser tab titles and live streams can lack these fields. The app does not capture audio, modify playback, or require Accessibility or Screen Recording access.

For matching, the app sends track title, artist, and, when available, album and duration to [LRCLIB's public API](https://lrclib.net/docs). Browser media can also appear in Now Playing. Hiding the panel only hides the window. Quit Lyricall to stop monitoring. Album artwork is processed locally. The last 32 successful lyric matches are cached in memory. The application saves window position and display settings locally.

Word timing comes from [Lyricsfile](https://github.com/tranxuanthang/lyricsfile) or enhanced LRC. When an end time is missing, the app uses the next word or the end of the line to guide the highlight. Regular LRC highlights an entire line. Tracks with only unsynced text never scroll fabricated lyrics. Simultaneous vocal parts share one focus, with the most recently started line taking precedence.

## Build from source

Open **Lyricall.xcodeproj** in Xcode 26.3 or later, select the **Lyricall** scheme and run on **My Mac**. The project includes its dependencies as source and needs no MusicKit keys or paid developer account.

To build a universal app from the project root, run

```sh
make build
open dist/Lyricall.app
```

| Command | Purpose |
| --- | --- |
| `make test` | Offline Swift tests for parsing, matching and the playback clock |
| `make live-test` | Also check two public LRCLIB tracks. Requires a network connection and depends on the current catalog. |
| `make diagnostics` | Check the local adapter, playback states, window behavior and layout. Saves sample menu views in `.build/renders`. |
| `make icon` | Regenerate the app icon from its Swift drawing code |
| `make build` | Compile the app and embedded framework, copy to `dist` and verify the signature |

For a visual check of the actual glass, run `LYRICALL_CHECK_GLASS=1 make diagnostics`. It briefly displays the floating panel over a white window and a dark wallpaper using timed sample lyrics and synthetic covers. It does not record the screen. Run `LYRICALL_CHECK_WIDTH=1 make diagnostics` for just the resizing, movement, automatic line changes, wrapping and screen-edge checks.

The app and window code are in `Lyricall/`. The local Swift package in `LyricCore/` contains the LRCLIB client, timing model, parsers and tests. Xcode builds the embedded Objective-C adapter separately. The included Perl launcher runs it as a child process using macOS's /usr/bin/perl.

## License

Lyricall is [MIT licensed](LICENSE). The license applies to the project's code, not to lyrics or artwork returned by other services.

- [MediaRemote Adapter](https://github.com/ungive/mediaremote-adapter/tree/9e9dcbe4f05e322a35e818c256b3e960c3a74f28) at `9e9dcbe` is BSD-3-Clause. Source and headers are in `Vendor/MediaRemoteAdapter`, with the upstream launcher in `Resources`.
- [Yams 6.4.1](https://github.com/jpsim/Yams/tree/6.4.1) and its bundled libyaml are MIT licensed. The package builds the upstream Yams and CYaml sources in `LyricCore/Vendor`.
- [Third-party notices](Resources/Notices.txt) are included in the app bundle.
