# FoxCapture2

Screen recorder that lives in your macOS menu bar: drag to select an area, or
grab the whole screen, and it records straight to mp4. Native SwiftUI, no
Electron, no cloud. 

Built on the same principles as [ClipboardFox](https://github.com/libracoder/clipboardfox) a plain Swift package, a tiny menu bar app, everything stays on your machine.

This is a fork of the orginal [FoxCapture](https://github.com/libracoder/foxcapture) adding additional features like remember last area, auto-pause on silence, re-encode after stop and fixing a few bugs.

![](menu.jpg)

## Features

- **Area recording**: click Record Area, drag a rectangle on any screen,
  recording starts the moment you release — Esc cancels
- **Full-screen recording**: records the screen your pointer is on
- **Straight to mp4** via ScreenCaptureKit's recording output (H.264 or HEVC,
  30 or 60 fps) — by default there is no re-encoding step, the file is ready
  when you stop
- **CPU Re-encode after stop** (optional, needs [ffmpeg](https://ffmpeg.org)):
  shrinks the recording for a much faster Youtube upload. Pick the resolution
  (original / 1080p / 720p, never upscaled), video codec (x265 / x264), CRF
  (28 smaller / 23 better / 18 best quality), audio codec (Opus / AAC) and audio bitrate
  (16k / 32k / 192k). The result is saved next to the original as
  `… (compressed).mp4`; the percentage shows in the menu bar while it runs and
  the popover has a Cancel button. The original is kept unless you tick
  "Move the original to the Trash afterwards". Recording is blocked while
  encoding so x265 can't make the next capture drop frames
- **System audio and microphone** can be muxed into the video, both optional

![](settings.jpg)

- **5 s countdown** (optional): the capture warms up while it counts, and the
  file starts at zero. Cancel from the countdown box, the menu bar icon or the
  shortcut
- **Focus an app** when recording starts: the app you were just using (default),
  a chosen running app, or leave focus alone, so its own keys (such as Space to
  play) work straight away
- **Return repeats your last choice**: the last-clicked Area, Screen or Webcam
  button is highlighted
- **Remember last area** (optional): Area reuses your previous rectangle —
  confirm it, or hit Reselect to drag a new one
- **On silence: Pause or Stop** (optional): after 5, 10 or 15 seconds
  (your choice, default 5) without system audio it pauses (press Continue to
  resume) or stops, so a long unattended capture can finish and re-encode by
  itself. When it stops and CPU Re-encode is on, the silent tail is trimmed
  during the re-encode so only 2 seconds of silence remain (3 s cut for 5 s,
  8 s for 10 s, 13 s for 15 s). The original file is never modified, and
  manual stops are not trimmed
- Example routine: open FoxCapture2, press Enter (Area), press Enter (starts recording), 
 wait for the red timer in the menu bar, then press Space (to start playback).
- **Hide the volume pop-up while recording** (optional): the volume keys keep
  working, but FoxCapture2 changes the volume itself during a recording so
  macOS's overlay never appears in the video. Even if one turns volume all the way off
  it still records same volume level. Needs the Accessibility
  permission (System Settings → Privacy & Security → Accessibility); outputs
  without software volume (some HDMI/DisplayPort monitors) fall back to the
  normal overlay. Option+Shift gives fine volume steps
- **Menu bar control**: elapsed time in the bar; click the icon to stop
- **History**: recent recordings in the popover with play / reveal / delete;
  files are plain timestamped mp4s in `~/Movies/FoxCapture` (configurable)
- During screen recording it will automatically stop if only 15GB of freespace.  This is a MacOS built in protection so best to always have 50GB or more of free disk space.

## Build

```sh
./build.sh
open build/FoxCapture.app
```

Requires macOS 15+ and Xcode command line tools. CPU Re-encode additionally
needs ffmpeg with libx265, libx264 and libopus (`brew install ffmpeg`); it is
looked for in the app bundle, Homebrew, MacPorts and your PATH.

## Permissions

- **Screen Recording** (System Settings → Privacy & Security → Screen &
  System Audio Recording) — prompted on first recording
- **Microphone** — only if you enable mic narration
- **Accessibility** — only if you enable "Hide the volume pop-up while recording"

The app is signed with a stable identity, so permission grants survive
rebuilds.

## License

MIT
