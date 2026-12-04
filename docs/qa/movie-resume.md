# Movie open, pause, seek, close, and reopen

The parent observed Resurf build 144 autoplay a movie from 0:00, remain paused when skipping from 0:05 to 0:15, and restart at 0:00 with autoplay after closing and reopening.

`tests/movie_resume.swift` generates a 20-second synthetic H.264 movie and saves it through the production vault RPC. It loads the capture from the isolated vault and mounts the production `CaptureReader` in one never-ordered, nonactivating AppKit panel, with the application activation policy set to prohibited. It finds the descendant `AVPlayerView` and checks actual AVPlayer time and playback state. It unmounts and remounts the same capture and confirms that the player and view instances are new and the retired view released its player.

In the measured run, playback started automatically. The player reached 5 seconds through a programmatic seek and remained paused at 15.000 seconds after the second seek. The reopened reader's new player started at 0.000 seconds and advanced past 0.1 seconds while playing. The fixture attempted in-process accessibility actions first. The hidden panel did not expose usable actions for Pause or Forward 10 seconds, so the run used the mounted AVPlayer API for pause and both seeks. A separate direct check exercises production `MediaPlayback.skip` and time clamps.

Run the fixture through `scripts/test-preview-mac.sh /absolute/path/to/scrollable`. The runner compiles the current production reader source with the supplied helper and only the synthetic movie. The fixture covers the real SwiftUI reader and AVKit lifecycle. It leaves Library click routing, physical control clicks, fullscreen, keyboard behavior, and visual layout to foreground acceptance.

## Library video previews

Build 144 showed **Video previews → On hover** in Appearance, with **Scrub** selected and **Play** available. Scrollable now exposes both modes. Imported covers can use the saved poster and preview strip. Other video cards generate previews from their managed original. Moving off a card restores its poster and ends playback. The native fixture checked that early and late AVFoundation frames differ, both ends of a preview strip return their expected colors, and a strip with mismatched dimensions is rejected. [Publisher appearance guide](https://resurf.so/guides/appearance)
