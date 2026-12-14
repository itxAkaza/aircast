import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controller/mic_monitor_controller.dart';
import '../controller/server_controller.dart';
import '../controller/video_server_controller.dart';
import '../services/native_audio_service.dart';

class AvTestScreen extends StatefulWidget {
  const AvTestScreen({super.key});

  @override
  State<AvTestScreen> createState() => _AvTestScreenState();
}

class _AvTestScreenState extends State<AvTestScreen> {
  final server = Get.find<ServerController>();
  final mic = Get.find<MicMonitorController>();
  final camera = Get.find<VideoServerController>();
  bool _startedListening = false;
  int? _dragOffset;

  @override
  void dispose() {
    if (_startedListening) mic.toggleLoopback(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mic + Camera • A/V Test')),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 860;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Flex(
              direction: wide ? Axis.horizontal : Axis.vertical,
              crossAxisAlignment: wide
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.stretch,
              children: [
                if (wide) Expanded(child: _monitor()) else _monitor(),
                const SizedBox(width: 24, height: 20),
                SizedBox(width: wide ? 340 : null, child: _controls()),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _monitor() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: ColoredBox(
            color: Colors.black,
            child: Obx(() {
              if (camera.privacyCut.value) {
                return const Center(child: Text('Privacy cut'));
              }
              if (!camera.previewEnabled.value) {
                return Center(
                  child: TextButton(
                    onPressed: camera.togglePreviewEnabled,
                    child: const Text('Show preview'),
                  ),
                );
              }
              final image = camera.previewImage.value;
              if (!camera.isReceivingVideo.value || image == null) {
                return Center(
                  child: Text(
                    camera.isTestPatternRunning.value
                        ? 'Test bars active • waiting for phone'
                        : 'Waiting for phone video',
                  ),
                );
              }
              return RawImage(image: image, fit: BoxFit.contain);
            }),
          ),
        ),
        const SizedBox(height: 16),
        Obx(
          () => Text(
            camera.isReceivingVideo.value
                ? 'Source ${camera.resolutionLabel.value} • ${camera.receivedFps.value} fps received • ${camera.decodedFps.value} fps decoded'
                : 'Camera idle',
          ),
        ),
        const SizedBox(height: 12),
        Obx(
          () => LinearProgressIndicator(
            semanticsLabel: 'Incoming microphone level',
            minHeight: 12,
            value: mic.meterLevel.value,
            color: mic.isClipping.value ? Colors.red : Colors.greenAccent,
          ),
        ),
        const SizedBox(height: 8),
        Obx(
          () => Text(
            'Mic • ${mic.packetsPerSec.value} packets/s • ${mic.bufferLatencyMs.value} ms buffered • ${mic.underrunCount.value} underruns',
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Clap once in view of the camera while wearing headphones. '
          'Compare the sound with the moment your hands touch. '
          'For a final check, record the virtual camera and CABLE Output together in OBS.',
        ),
      ],
    );
  }

  Widget _controls() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Obx(
          () => Text(
            server.isClientConnected.value
                ? server.connectedDevice.value
                : 'Pair a phone to begin',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: 12),
        Obx(
          () => Text(
            camera.isReceivingVideo.value
                ? 'Video arriving'
                : 'Waiting for video',
          ),
        ),
        Obx(
          () => Text(
            mic.isReceivingAudio.value
                ? server.remoteAudioConfig.value.isMuted
                      ? 'Phone mic muted'
                      : 'Audio arriving'
                : 'Waiting for audio',
          ),
        ),
        const Divider(height: 28),
        Obx(
          () => Text(
            camera.isVcamRegistered.value
                ? 'Virtual camera registered • 720p30'
                : camera.statusMessage.value,
          ),
        ),
        Obx(
          () => Text(
            mic.audioRouterError.value.isNotEmpty
                ? mic.audioRouterError.value
                : mic.vbCableStatus.value == VbCableStatus.outputDisabled
                ? 'CABLE Output disabled'
                : mic.isCableRouted.value
                ? 'VB-CABLE routed'
                : 'VB-CABLE unavailable',
          ),
        ),
        Obx(
          () => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Listen on headphones'),
            subtitle: Text(
              mic.isLoopbackEnabled.value && !mic.isLoopbackActive.value
                  ? 'Playback unavailable'
                  : 'Uses the default playback device',
            ),
            value: mic.isLoopbackEnabled.value,
            onChanged: mic.nativeAudio.isLoaded
                ? (value) {
                    _startedListening = value;
                    mic.toggleLoopback(value);
                  }
                : null,
          ),
        ),
        Obx(
          () => Wrap(
            spacing: 8,
            children: [
              OutlinedButton(
                onPressed: mic.toggleDesktopMute,
                child: Text(mic.isDesktopMuted.value ? 'Unmute' : 'Mute'),
              ),
              OutlinedButton(
                onPressed: camera.togglePrivacyCut,
                child: Text(
                  camera.privacyCut.value ? 'Resume video' : 'Privacy cut',
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 28),
        const Text('Lip-sync adjustment'),
        const SizedBox(height: 8),
        const Text(
          'If you hear the clap first, delay audio. If you see it first, delay video.',
        ),
        Obx(() {
          final offset = _dragOffset ?? server.syncOffsetMs.value;
          final active =
              camera.isReceivingVideo.value && mic.isReceivingAudio.value;
          final label = offset == 0
              ? 'No added delay'
              : 'Delay ${offset > 0 ? "audio" : "video"} by ${offset.abs()} ms';
          return Column(
            children: [
              Slider(
                value: offset.toDouble(),
                min: -250,
                max: 250,
                divisions: 50,
                label: label,
                onChanged: active
                    ? (value) => setState(() => _dragOffset = value.round())
                    : null,
                onChangeEnd: (value) {
                  server.setSyncOffset(value.round());
                  setState(() => _dragOffset = null);
                },
              ),
              Text(label),
              TextButton(
                onPressed: () => server.setSyncOffset(0),
                child: const Text('Reset delay'),
              ),
            ],
          );
        }),
      ],
    );
  }
}
