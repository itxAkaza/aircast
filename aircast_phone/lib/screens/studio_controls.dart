import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controller/camera_stream_controller.dart';
import '../controller/mic_controller.dart';

class StudioControls extends StatelessWidget {
  const StudioControls({super.key, required this.camera});

  final CameraStreamController camera;

  @override
  Widget build(BuildContext context) {
    final mic = Get.find<MicController>();
    return Obx(() {
      final connected = camera.client.isConnected.value;
      final audio = mic.isStreaming.value;
      final video = camera.isStreaming.value || camera.resumePending.value;
      final active = audio || video;
      final busy = mic.isBusy.value;
      final muted = mic.isMuted.value;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(muted ? Icons.mic_off : Icons.mic),
              const SizedBox(width: 8),
              Expanded(
                child: Obx(
                  () => LinearProgressIndicator(
                    value: mic.meterLevel.value,
                    color: mic.isClipping.value
                        ? Colors.redAccent
                        : Colors.greenAccent,
                    minHeight: 8,
                    semanticsLabel: 'Microphone level',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                muted ? 'Muted' : '${mic.packetsSentPerSec.value} packets/s',
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(mic.statusText.value),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: active
                ? () {
                    camera.stopStreaming();
                    mic.stopStreaming();
                  }
                : !connected || busy
                ? null
                : () {
                    if (camera.isCameraReady.value) camera.startStreaming();
                    mic.startStreaming();
                  },
            icon: Icon(active ? Icons.stop : Icons.play_arrow),
            label: Text(
              active
                  ? 'Stop all'
                  : camera.isCameraReady.value
                  ? 'Start both'
                  : 'Start mic only',
            ),
          ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              TextButton.icon(
                onPressed: busy || (!connected && !audio)
                    ? null
                    : () => audio ? mic.stopStreaming() : mic.startStreaming(),
                icon: Icon(audio ? Icons.stop : Icons.mic),
                label: Text(audio ? 'Stop mic' : 'Start mic'),
              ),
              TextButton.icon(
                onPressed: audio ? mic.toggleMute : null,
                icon: Icon(muted ? Icons.mic_off : Icons.mic),
                label: Text(muted ? 'Unmute' : 'Mute'),
              ),
            ],
          ),
          ExpansionTile(
            title: const Text('Microphone settings'),
            tilePadding: EdgeInsets.zero,
            children: [
              Text('Gain ${mic.gain.value.toStringAsFixed(1)}×'),
              Slider(
                value: mic.gain.value,
                max: 2,
                divisions: 20,
                onChanged: mic.updateGain,
                onChangeEnd: (_) => mic.commitGain(),
              ),
              SwitchListTile(
                title: const Text('Noise suppression'),
                value: mic.noiseSuppression.value,
                onChanged: busy ? null : mic.toggleNoiseSuppression,
              ),
              SwitchListTile(
                title: const Text('Echo cancellation'),
                value: mic.echoCancellation.value,
                onChanged: busy ? null : mic.toggleEchoCancellation,
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
      );
    });
  }
}
