# AirCast simultaneous microphone and camera checks

Use these checks before releasing Both on Android and Windows. The automated
tests use simulated capture and loopback sockets. They cannot measure what an
external application records.

## Repeatable checks

Run each command in its own app directory with that project's FVM SDK.

| Directory | Command |
| --- | --- |
| `aircast_phone` | `fvm flutter test test/combined_session_test.dart` |
| `aircast_desktop` | `fvm flutter test test/combined_session_test.dart` |
| `aircast_phone` | `fvm flutter build apk --debug` |
| `aircast_desktop` | `fvm flutter build windows --debug` |

## Measure the recorded output

1. Pair the phone with Windows. Use headphones as the default Windows playback
   device and open **A/V Test**. Start with **Reset delay**.
2. On Android, choose **Both** and **Start both**. Check the picture, mic level,
   incoming packet rate, decoded frame rate and audio underrun count. Enable
   **Listen on headphones** for a quick check. Disable it before recording.
3. In OBS, capture **AirCast Camera** and **CABLE Output** once each. Disable
   desktop audio and any duplicate microphone sources. Set OBS sync offsets to
   zero. Record the two sources together at 30 fps.
4. Clap three times in view of the camera near the phone. In an editor, compare
   the first frame of hand contact with the corresponding audio waveform peak.
   Record the median difference. One frame at 30 fps is about 33 ms.
5. If sound comes first, delay audio. If hand contact appears first, delay
   video. Apply the measured correction once in **A/V Test** and record again.
   The adjustment affects outgoing media and resets on a new pairing. Recheck
   after reconnecting. The preview and headphone path have their own latency.
6. Repeat at 480p, 720p and 1080p. Run a continuous 45-minute session and
   repeat the claps at the beginning, middle and end. Log device models, build,
   Wi-Fi conditions, resolution, frame rate, delay, underruns and measured
   offsets. A suggested target is within one output frame after calibration.
   Investigate drift or repeated dropouts before release. A fixed delay cannot
   correct drift.

## Regression and recovery

- Start Mic Only and Cam Only independently from a fresh launch. Verify each
  works with the other permission denied.
- In Both, deny one permission at a time. Verify the available source works
  and the UI explains the missing one. Cancel during a permission prompt and
  confirm no canceled source starts later.
- Mute and unmute on each device. Stop and restart each stream independently.
  Confirm the other stream continues. Change gain, filters, lens and resolution.
- Enable privacy cut, then reconnect. Check the OBS recording for any old
  frames after the cut. Check that no previous audio replays after unmuting.
- Go back while streaming, return to Both, then test picture-in-picture and
  foreground recovery. Verify controls reflect actual capture.
- Interrupt Wi-Fi, restore it and verify one copy of each stream resumes.
  Repeat with Stop all during reconnect and verify neither restarts.
- End the session, exit capture, and confirm Android releases the camera and
  microphone. Disconnect and pair a different phone. Verify the old phone can
  no longer send media.
