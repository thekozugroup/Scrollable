# Movie playback QA

The parent observed Resurf build 144 autoplay a movie from 0:00, remain paused when skipping from 0:05 to 0:15, and restart at 0:00 with autoplay after closing and reopening. Scrollable now follows those observed behaviors rather than storing playback position. It offers 15-second backward and 10-second forward controls, clamps to the media bounds, displays elapsed and total time, and exposes AVKit fullscreen for video. Audio does not autoplay.

`tests/movie_resume.swift` generates a synthetic 20-second movie using AVFoundation, then checks autoplay, paused seeking, bounds, fresh-player reopening and time formatting. It runs as part of `scripts/test-preview-mac.sh` with a built helper. This is an in-process native player test; fullscreen, keyboard behavior and visual layout still require the parent’s GUI check.
