---
name: aircast-studio
description: Implement or review AirCast phone and Windows Studio flows, LAN pairing, combined mic and camera, or virtual-device integration.
---

Read the relevant Flutter screens and controllers before changing the UI. Use the supplied design when available. Preserve the existing camera and mic controls and keep capture and routing alive across navigation.

- Phone uses CameraX through generated JNI for JPEG and the Dart recorder for PCM. Windows uses the C++ DirectShow virtual camera and VB-CABLE audio routing. Keep media on the LAN.
- Control and PCM use TCP 4820 by default. JPEG video uses TCP 4821 and the active pairing token. Check both Dart and Kotlin when changing video framing.
- Report pairing, media arrival, and Windows output readiness independently. Preserve Mic Only and Camera Only when orchestrating both. A failure in one stream should leave the other usable.
- Phone capture presets are 480p24, 720p30, and 1080p30. The existing DirectShow output is 720p30.
- Verify routing at a Windows consumer and distinguish source review from physical-device results. For combined mode, cover reconnect, navigation, missing permissions, and one-stream failure.

- On this laptop, use the FVM-pinned Flutter SDK for both packages. Run from the package directory and use the local .fvm/flutter_sdk/bin/flutter.bat if the fvm command is unavailable. Check the package .fvmrc for the pinned version.
