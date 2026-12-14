import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:get/get.dart';
import 'package:shared_protocol/shared_protocol.dart';

import '../controller/client_controller.dart';
import '../controller/camera_stream_controller.dart';
import '../controller/mic_controller.dart';
import 'camera_screen.dart';
import 'mic_test_screen.dart';
import 'qr_scanner_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _studioOpen = false.obs;
  Worker? _videoWorker;
  Worker? _sessionWorker;
  bool _viewingStudio = false;

  Future<void> _openStudio() async {
    if (_viewingStudio) return;
    _viewingStudio = true;
    if (!_studioOpen.value) {
      final mic = Get.isRegistered<MicController>()
          ? Get.find<MicController>()
          : Get.put(MicController(), permanent: true);
      final camera = Get.put(CameraStreamController(), permanent: true);
      _videoWorker = ever(camera.isStreaming, mic.setVideoActive);
      _sessionWorker = everAll([
        camera.isStreaming, camera.resumePending,
        camera.client.isReconnecting,
      ], (_) => _releaseIdleStudio());
      _studioOpen.value = true;
    }
    try {
      await Get.to(() => const CameraScreen(combined: true));
    } finally {
      _viewingStudio = false;
      _releaseIdleStudio();
    }
  }

  void _releaseIdleStudio() {
    if (_viewingStudio || !_studioOpen.value) return;
    final camera = Get.find<CameraStreamController>();
    if (camera.isStreaming.value ||
        camera.resumePending.value ||
        camera.client.isReconnecting.value) {
      return;
    }
    _videoWorker?.dispose();
    _sessionWorker?.dispose();
    Get.find<MicController>().setVideoActive(false);
    Get.delete<CameraStreamController>(force: true);
    _studioOpen.value = false;
  }

  Future<void> _stopStudio() async {
    Get.find<CameraStreamController>().stopStreaming();
    await Get.find<MicController>().stopStreaming();
    _releaseIdleStudio();
  }

  final _ipCtrl = TextEditingController();
  final _portCtrl =
  TextEditingController(text: AirCastConstants.defaultPort.toString());
  final _pinCtrl = TextEditingController();

  @override
  void dispose() {
    _videoWorker?.dispose();
    _sessionWorker?.dispose();
    _ipCtrl.dispose();
    _portCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Get.put(ClientController(), permanent: true);

    return WithForegroundTask(
      child: Scaffold(
        backgroundColor: const Color(0xFF0E0E10),
        appBar: AppBar(
          backgroundColor: const Color(0xFF16161A),
          title: const Text('VoxCam'),
        ),
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: Obx(() {
            final connected = c.isConnected.value;
            final reconnecting = c.isReconnecting.value;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Connection Status Card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF16161A),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: reconnecting
                          ? Colors.amberAccent.withValues(alpha: 0.6)
                          : Colors.white12,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              connected
                                  ? 'Connected to ${c.serverName.value}'
                                  : (reconnecting
                                  ? 'Reconnecting (attempt #${c.reconnectAttempt.value})...'
                                  : 'Not Connected'),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (c.lastPingMs.value != null)
                              Text(
                                'Wi-Fi Latency: ${c.lastPingMs.value} ms',
                                style:
                                const TextStyle(color: Colors.greenAccent),
                              ),
                          ],
                        ),
                      ),
                      Icon(
                        connected
                            ? Icons.wifi
                            : (reconnecting
                            ? Icons.sync
                            : Icons.wifi_off),
                        color: connected
                            ? Colors.greenAccent
                            : (reconnecting
                            ? Colors.amberAccent
                            : Colors.white38),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                if (!connected) ...[
                  if (reconnecting) ...[
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.redAccent,
                      ),
                      onPressed: c.disconnect,
                      icon: const Icon(Icons.close),
                      label: const Text('Cancel Auto-Reconnect'),
                    ),
                    const SizedBox(height: 12),
                  ] else if (c.hasSavedServer) ...[
                    FilledButton.tonalIcon(
                      onPressed: c.isConnecting.value ? null : c.reconnectLast,
                      icon: const Icon(Icons.refresh),
                      label: Text('Reconnect to ${c.lastHost.value}'),
                    ),
                    const SizedBox(height: 10),
                  ],
                  FilledButton.icon(
                    onPressed: c.isConnecting.value
                        ? null
                        : () async {
                      final result = await Get.to<PairingPayload?>(
                            () => const QrScannerScreen(),
                      );
                      if (result != null) {
                        _ipCtrl.text = result.host;
                        _portCtrl.text = result.port.toString();
                        _pinCtrl.text = result.token;
                        c.connect(
                          host: result.host,
                          port: result.port,
                          token: result.token,
                        );
                      }
                    },
                    icon: const Icon(Icons.qr_code_scanner),
                    label: const Text('Scan Desktop QR Code'),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Or Connect Manually:',
                    style: TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _ipCtrl,
                    decoration: const InputDecoration(
                      labelText: 'PC IP Address (e.g. 192.168.1.5)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _portCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Port',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _pinCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: '6-Digit PIN',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: c.isConnecting.value
                        ? null
                        : () => c.connect(
                      host: _ipCtrl.text.trim(),
                      port: int.tryParse(_portCtrl.text.trim()) ??
                          AirCastConstants.defaultPort,
                      token: _pinCtrl.text.trim(),
                    ),
                    child: Text(
                      c.isConnecting.value
                          ? 'Connecting...'
                          : 'Connect Manually',
                    ),
                  ),
                ] else ...[
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => c.sendPing(manual: true),
                          icon: const Icon(Icons.speed),
                          label: const Text('Test Ping'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.redAccent,
                          ),
                          onPressed: c.disconnect,
                          icon: const Icon(Icons.link_off),
                          label: const Text('Disconnect'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (_studioOpen.value) ...[
                    FilledButton.icon(
                      onPressed: _openStudio,
                      icon: const Icon(Icons.videocam),
                      label: const Text('Return to Mic + Camera'),
                    ),
                    TextButton(onPressed: _stopStudio, child: const Text('Stop all')),
                  ] else ...[
                    const Text(
                      'Select Stream Mode',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        FilledButton.icon(
                          onPressed: () => Get.to(() => const MicTestScreen()),
                          icon: const Icon(Icons.mic),
                          label: const Text('Mic Only'),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: () => Get.to(() => const CameraScreen()),
                          icon: const Icon(Icons.videocam),
                          label: const Text('Cam Only'),
                        ),
                        OutlinedButton(
                          onPressed: _openStudio,
                          child: const Text('Both'),
                        ),
                      ],
                    ),
                  ],
                ],

                const SizedBox(height: 16),
                const Text(
                  'Logs',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF16161A),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: ListView.builder(
                      itemCount: c.logs.length,
                      itemBuilder: (_, i) => Text(
                        c.logs[i],
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          color: Colors.white70,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          }),
        ),
      ),
    );
  }
}
