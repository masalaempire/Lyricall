# Lyricall

Lyricall is a floating lyrics bar for macOS 26. It follows the active Now Playing source, including Apple Music, Spotify and other compatible music apps, and matches songs against [LRCLIB](https://lrclib.net/). It runs in the menu bar, uses native Liquid Glass, and needs no MusicKit keys or paid developer account.

![Compact lyrics over a dark wallpaper](Docs/compact.png)

![The same bar stretching to fit a longer lyric, with a different album palette](Docs/compact-long.png)

## Run

Open **Lyricall.xcodeproj**, select the **Lyricall** scheme and run on **My Mac** in Xcode 26.3 or newer. All dependencies are included as source. For a local, ad-hoc signed universal build, run `make build` from the project root and open `dist/Lyricall.app`. The build is intended for local use and is not notarized.

Select the quotation bubble in the menu bar. **Preview** plays a silent example. **End Preview** returns to your current player. Neither action changes your music. The lyrics disappear when playback pauses or there is no synced match. Check the menu for the current status.

- **Compact** starts at 420 points above the Dock. The bar stretches around its bottom center to fit the current and upcoming lines. It respects line breaks and wraps at the screen edge without shrinking the type. Change **Min width** in **Appearance**.
- **Immersive** shows up to 3, 5 or 7 lines with progressive blur. **Minimal** shows one lyric with a shadow.
- **Use album colors** tints the glass with colors taken from the cover. Missing covers and turning this option off use the moss palette. **Shade** adjusts contrast. Reduce Motion uses a simple fade and Reduce Transparency gives the lyrics an opaque background.
- Clicks pass through the lyrics. Choose **Move Lyrics** in the menu and drag once to reposition the window. Click-through resumes on release. Use **Reset Position** to return to the Dock or **Hide Lyrics** to keep the panel off screen.
- **Timing** adjusts the current track in 0.1 second steps. Plus brings the lyrics forward. Click the number to reset it.
- Use the circular arrow to retry a lookup or reconnect if the player is unavailable.

## Compatibility and privacy

Lyricall reads the system's active Now Playing session through the private MediaRemote framework via [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter). macOS updates can affect access. A player needs to publish a title, usable artist information and a playback position. Browser tab titles and live streams can lack these fields. The app does not capture audio, modify playback, or require Accessibility or Screen Recording access.

For matching, the app sends track title, artist, and, when available, album and duration to [LRCLIB's public API](https://lrclib.net/docs). Browser media can also appear in Now Playing. Hiding the panel only hides the window. Quit Lyricall to stop monitoring. Album artwork is processed locally. The last 32 successful lyric matches are cached in memory. The application saves window position and display settings locally.

Word timing comes from [Lyricsfile](https://github.com/tranxuanthang/lyricsfile) or enhanced LRC. When an end time is missing, the app uses the next word or the end of the line to guide the highlight. Regular LRC highlights an entire line. Tracks with only unsynced text never scroll fabricated lyrics. Simultaneous vocal parts share one focus, with the most recently started line taking precedence.

## Development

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
