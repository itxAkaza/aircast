import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shared_protocol/shared_protocol.dart';
import '../controller/camera_stream_controller.dart';
import '../controller/client_controller.dart';
import 'studio_controls.dart';

class CameraScreen extends StatelessWidget {
  const CameraScreen({super.key, this.combined = false});
  final bool combined;

  @override
  Widget build(BuildContext context) {
    final client = Get.find<ClientController>();
    final cam = combined
        ? Get.find<CameraStreamController>()
        : Get.put(CameraStreamController());

    return Obx(() {
      final streaming = cam.isStreaming.value;
      final texId = cam.textureId.value;
      final rot = cam.previewRotation.value;
      final isPortraitSensor = rot == 90 || rot == 270;

      // Floating Picture-in-Picture Window Layout
      if (cam.isInPipMode.value) {
        return Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            fit: StackFit.expand,
            children: [
              if (texId >= 0)
                Center(
                  child: AspectRatio(
                    aspectRatio: isPortraitSensor ? 9 / 16 : 16 / 9,
                    child: Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.diagonal3Values(
                        cam.mirrorHorizontal.value ? -1.0 : 1.0,
                        1.0,
                        1.0,
                      ),
                      child: RotatedBox(
                        quarterTurns: rot ~/ 90,
                        child: Texture(textureId: texId),
                      ),
                    ),
                  ),
                ),
              Positioned(
                top: 6,
                left: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.circle,
                        size: 7,
                        color: streaming ? Colors.greenAccent : Colors.white54,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        streaming ? '${cam.sentFps.value} FPS' : 'PREVIEW',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 9,
                          fontWeight: FontWeight.w600,
                          color: streaming ? Colors.greenAccent : Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      }

      // 1-Tap OLED Blackout Mode (keeps camera alive while screen looks off)
      if (cam.isBlackoutMode.value) {
        return GestureDetector(
          onDoubleTap: () => cam.setBlackoutMode(false),
          child: Scaffold(
            backgroundColor: Colors.black,
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.nightlight_round, color: Colors.white12, size: 36),
                  const SizedBox(height: 10),
                  Text(
                    streaming
                        ? 'VoxCam Streaming (${cam.sentFps.value} FPS)'
                        : 'OLED Blackout Active',
                    style: const TextStyle(color: Colors.white24, fontSize: 13),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Double-tap anywhere to wake screen',
                    style: TextStyle(color: Colors.white12, fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
        );
      }

      final connected = client.isConnected.value;
      final hasExposure = cam.maxExposure.value > cam.minExposure.value;

      return Scaffold(
        backgroundColor: const Color(0xFF0E0E10),
        appBar: AppBar(
          backgroundColor: const Color(0xFF16161A),
          title: Text(combined ? 'Mic + Camera' : 'VoxCam Camera'),
          actions: [
            IconButton(
              tooltip: 'Picture-in-Picture',
              icon: const Icon(Icons.picture_in_picture_alt_rounded),
              onPressed: cam.isCameraReady.value ? cam.enterPipMode : null,
            ),
            IconButton(
              tooltip: 'OLED Blackout Mode',
              icon: const Icon(Icons.brightness_2_outlined),
              onPressed: () => cam.setBlackoutMode(true),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Zero-Copy Native GPU Viewfinder (Rotated upright + Tap-to-Focus)
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: isPortraitSensor ? 360 : 240,
                ),
                child: AspectRatio(
                  aspectRatio: isPortraitSensor ? 9 / 16 : 16 / 9,
                  child: LayoutBuilder(
                    builder: (ctx, constraints) {
                      return GestureDetector(
                        onTapDown: (details) {
                          final nx = (details.localPosition.dx / constraints.maxWidth).clamp(0.0, 1.0);
                          final ny = (details.localPosition.dy / constraints.maxHeight).clamp(0.0, 1.0);
                          cam.tapToFocus(nx, ny);
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.black,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: streaming
                                  ? Colors.greenAccent.withValues(alpha: 0.6)
                                  : Colors.white12,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (texId >= 0)
                                Transform(
                                  alignment: Alignment.center,
                                  transform: Matrix4.diagonal3Values(
                                    cam.mirrorHorizontal.value ? -1.0 : 1.0,
                                    1.0,
                                    1.0,
                                  ),
                                  child: RotatedBox(
                                    quarterTurns: rot ~/ 90,
                                    child: Texture(textureId: texId),
                                  ),
                                )
                              else
                                Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        cam.statusText.value,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(color: Colors.white60, fontSize: 13),
                                      ),
                                      const SizedBox(height: 10),
                                      FilledButton.tonal(
                                        onPressed: cam.initPreview,
                                        child: const Text('Retry Preview'),
                                      ),
                                    ],
                                  ),
                                ),

                              // Live Telemetry + Actual Resolution + Stage Timing Overlay Badge
                              Positioned(
                                top: 10,
                                left: 10,
                                right: 10,
                                child: Align(
                                  alignment: Alignment.topLeft,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.68),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      streaming
                                          ? '${cam.sentFps.value > 0 ? "SENDING" : "WAITING"} • ${cam.actualWidth.value}x${cam.actualHeight.value} • ${cam.sentFps.value} FPS • ${cam.mbps.value.toStringAsFixed(1)} Mbps • Q${cam.effectiveQuality.value}\n'
                                          'conv ${cam.convMs.value.toStringAsFixed(1)}ms • jpeg ${cam.jpegMs.value.toStringAsFixed(1)}ms • send ${cam.sendMs.value.toStringAsFixed(1)}ms'
                                          : 'PREVIEW • ${cam.preset.value.label}',
                                      style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 11,
                                        color: streaming ? Colors.greenAccent : Colors.white70,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),

            const SizedBox(height: 10),
            Text(
              cam.statusText.value,
              style: TextStyle(
                fontSize: 12,
                color: streaming ? Colors.greenAccent : Colors.white60,
              ),
            ),

            const SizedBox(height: 14),

            if (combined) StudioControls(camera: cam),

            // Start / Stop + Quick Action Buttons
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      backgroundColor: streaming ? Colors.redAccent : Colors.deepOrangeAccent,
                    ),
                    onPressed: (!connected && !streaming && !cam.resumePending.value) || !cam.isCameraReady.value
                        ? null
                        : () => streaming || cam.resumePending.value ? cam.stopStreaming() : cam.startStreaming(),
                    icon: Icon(streaming ? Icons.stop : Icons.videocam),
                    label: Text(streaming || cam.resumePending.value ? 'Stop Camera' : 'Start Camera'),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: 'Low-Light Boost',
                  onPressed: cam.toggleLowLight,
                  icon: Icon(
                    cam.lowLightBoost.value ? Icons.wb_sunny : Icons.wb_sunny_outlined,
                    color: cam.lowLightBoost.value ? Colors.amberAccent : null,
                  ),
                ),
                const SizedBox(width: 4),
                IconButton.filledTonal(
                  tooltip: 'Toggle Torch',
                  onPressed: cam.hasTorch.value ? cam.toggleTorch : null,
                  icon: Icon(
                    cam.torchEnabled.value ? Icons.flash_on : Icons.flash_off,
                    color: cam.torchEnabled.value ? Colors.amberAccent : null,
                  ),
                ),
                const SizedBox(width: 4),
                IconButton.filledTonal(
                  tooltip: 'Mirror Horizontal',
                  onPressed: cam.toggleMirror,
                  icon: Icon(
                    Icons.flip,
                    color: cam.mirrorHorizontal.value ? Colors.deepOrangeAccent : null,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Multi-Lens Selector (Back Main / Ultrawide / Front)
            if (cam.lensLabels.isNotEmpty) ...[
              const Text('Camera Lens', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: List.generate(cam.lensLabels.length, (i) {
                  final selected = cam.activeLensIndex.value == i;
                  return ChoiceChip(
                    label: Text(cam.lensLabels[i]),
                    selected: selected,
                    onSelected: (_) => cam.selectLens(i),
                  );
                }),
              ),
              const SizedBox(height: 16),
            ],

            // Resolution & FPS Presets
            const Text('Stream Preset', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            SegmentedButton<VideoPreset>(
              segments: const [
                ButtonSegment(value: VideoPreset.batterySaver, label: Text('480p 24')),
                ButtonSegment(value: VideoPreset.balanced, label: Text('720p 30')),
                ButtonSegment(value: VideoPreset.highQuality, label: Text('1080p 30')),
              ],
              selected: {cam.preset.value},
              onSelectionChanged: (s) => cam.selectPreset(s.first),
            ),

            const SizedBox(height: 16),

            // Zoom, Exposure & JPEG Quality Sliders
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF16161A),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Zoom', style: TextStyle(fontWeight: FontWeight.w600)),
                      Text(
                        '${cam.zoomRatio.value.toStringAsFixed(1)}x',
                        style: const TextStyle(fontFamily: 'monospace', color: Colors.white70),
                      ),
                    ],
                  ),
                  Slider(
                    value: cam.zoomRatio.value.clamp(cam.minZoom.value, cam.maxZoom.value),
                    min: cam.minZoom.value,
                    max: cam.maxZoom.value > cam.minZoom.value ? cam.maxZoom.value : cam.minZoom.value + 1.0,
                    onChanged: cam.updateZoom,
                  ),
                  if (hasExposure) ...[
                    const Divider(color: Colors.white12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Exposure (Brightness)', style: TextStyle(fontWeight: FontWeight.w600)),
                        Text(
                          '${cam.exposureIndex.value > 0 ? '+' : ''}${cam.exposureIndex.value} EV',
                          style: const TextStyle(fontFamily: 'monospace', color: Colors.amberAccent),
                        ),
                      ],
                    ),
                    Slider(
                      value: cam.exposureIndex.value
                          .clamp(cam.minExposure.value, cam.maxExposure.value)
                          .toDouble(),
                      min: cam.minExposure.value.toDouble(),
                      max: cam.maxExposure.value.toDouble(),
                      divisions: (cam.maxExposure.value - cam.minExposure.value).clamp(1, 48),
                      onChanged: (v) => cam.updateExposure(v.round()),
                    ),
                  ],
                  const Divider(color: Colors.white12),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'JPEG Quality (Auto-Backoff)',
                          style: TextStyle(fontWeight: FontWeight.w600),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Target ${cam.jpegQuality.value}% (Live ${cam.effectiveQuality.value}%)',
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: Colors.greenAccent),
                      ),
                    ],
                  ),
                  Slider(
                    value: cam.jpegQuality.value.toDouble(),
                    min: 45,
                    max: 95,
                    divisions: 10,
                    onChanged: (v) => cam.updateQuality(v.round()),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    });
  }
}
