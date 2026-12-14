import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aircast_desktop/controller/mic_monitor_controller.dart';
import 'package:aircast_desktop/controller/server_controller.dart';
import 'package:aircast_desktop/controller/video_server_controller.dart';
import 'package:aircast_desktop/screens/av_test_screen.dart';
import 'package:aircast_desktop/services/av_delay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_protocol/shared_protocol.dart';

class LocalServer extends ServerController {
  // Skip automatic network discovery and binding the production port.
  @override
  // ignore: must_call_super
  void onInit() {
    pairingToken.value = '123456';
    port.value = 0;
  }
}

Future<void> until(bool Function() ready) async {
  final watch = Stopwatch()..start();
  while (!ready()) {
    if (watch.elapsed > const Duration(seconds: 3)) fail('Receiver timed out');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

Uint8List videoPacket(int type, List<int> payload) => VideoFramePacket(
  type: type,
  sequence: 1,
  timestampMs: 1000,
  width: 1280,
  height: 720,
  rotation: 90,
  flags: 0,
  payload: Uint8List.fromList(payload),
).encode();

class _TestCamera extends VideoServerController {
  @override
  void onReady() {}
}

class _TestMic extends MicMonitorController {
  @override
  void onReady() {}
}

void main() {
  testWidgets('A/V Test shows independent arrivals and privacy status', (
    tester,
  ) async {
    Get.put<ServerController>(LocalServer());
    final camera = Get.put<VideoServerController>(_TestCamera());
    final mic = Get.put<MicMonitorController>(_TestMic());
    await tester.pumpWidget(const GetMaterialApp(home: AvTestScreen()));
    expect(find.text('Waiting for audio'), findsOneWidget);
    camera.isReceivingVideo.value = true;
    mic.isReceivingAudio.value = true;
    await tester.pump();
    expect(find.text('Video arriving'), findsOneWidget);
    expect(find.text('Audio arriving'), findsOneWidget);
    expect(tester.widget<Slider>(find.byType(Slider)).onChanged, isNotNull);
    camera.togglePrivacyCut();
    await tester.pump();
    expect(find.text('Resume video'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await Get.deleteAll(force: true);
  });

  test(
    'pair, stream PCM and video together, replace session and reject old media',
    () async {
      final server = Get.put<ServerController>(LocalServer());
      final video = VideoServerController();
      final sockets = <Socket>[];
      Future<Socket> connect(int port) async {
        final socket = await Socket.connect(InternetAddress.loopbackIPv4, port);
        sockets.add(socket);
        socket.listen((_) {}, onError: (Object _) {});
        return socket;
      }

      addTearDown(() {
        for (final socket in sockets) {
          socket.destroy();
        }
        video.onClose();
        Get.delete<ServerController>(force: true);
      });
      await server.startServer();
      final videoPort = (await video.startVideoServer(port: 0))!;
      final pcm = PacketFramer.encode(
        PacketType.audio,
        Uint8List(AudioConfig.frameBytes20ms),
      );
      var count = 0;
      server.onAudioPacket = (_) => count++;
      final handshake = PacketFramer.encodeControl({
        'cmd': 'handshake',
        'token': '123456',
      });
      final control = await connect(server.port.value);
      control.add(handshake);
      await until(() => server.isClientConnected.value);
      final token = server.activeSessionToken.value;
      final camera = await connect(videoPort);
      final auth = videoPacket(VideoFramePacket.typeAuth, utf8.encode(token));
      final frame = videoPacket(VideoFramePacket.typeJpegFrame, [
        255,
        216,
        255,
        217,
      ]);
      camera.add(auth.sublist(0, 8));
      await camera.flush();
      camera.add([...auth.sublist(8), ...frame]);
      control.add([
        ...PacketFramer.encodeControl({
          'cmd': 'audio_config',
          'config': {'mode': 'both'},
        }),
        ...PacketFramer.encodeControl({
          'cmd': 'audio_state',
          'streaming': true,
        }),
        ...pcm,
      ]);
      await until(() => video.isReceivingVideo.value && count == 1);
      expect(server.remoteAudioConfig.value.mode, StreamMode.both);
      final stranger = await connect(server.port.value);
      stranger.add(pcm);
      final badCamera = await connect(videoPort);
      badCamera.add(frame);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(count, 1);
      expect(video.isReceivingVideo.value, isTrue);
      expect(server.activeSessionToken.value, token);
      camera.destroy();
      await until(() => !video.isReceivingVideo.value);
      control.add(pcm);
      await until(() => count == 2);
      final nextCamera = await connect(videoPort);
      nextCamera.add([...auth, ...frame]);
      await until(() => video.isReceivingVideo.value);
      final next = await connect(server.port.value);
      next.add(handshake);
      await until(() => server.activeSessionToken.value != token);
      expect(server.isClientConnected.value, isTrue);
      expect(video.isVideoClientConnected.value, isFalse);
      expect(server.remoteAudioStreaming.value, isFalse);
      next.add(pcm);
      await until(() => count == 3);
      expect(server.isClientConnected.value, isTrue);
    },
  );

  testWidgets('delay is bounded and cancelling prevents stale delivery', (
    tester,
  ) async {
    final delay = AvDelay();
    final received = <int>[];
    for (var i = 0; i < 20; i++) {
      delay.submit(80, () => received.add(i));
    }
    await tester.pump(const Duration(milliseconds: 79));
    expect(received, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    expect(received, List.generate(16, (index) => index + 4));
    delay.submit(60, () => received.add(21));
    delay.clear();
    delay.submit(0, () => received.add(22));
    await tester.pump(const Duration(milliseconds: 100));
    expect(received.last, 22);
    expect(received, isNot(contains(21)));
  });

  test('oversized control lengths are rejected before buffering the body', () {
    final decoder = PacketDecoder();
    expect(
      () => decoder.addChunk(Uint8List.fromList([1, 255, 255, 255, 255])),
      throwsFormatException,
    );
    expect(
      decoder
          .addChunk(PacketFramer.encodeControl({'cmd': 'ping'}))
          .single
          .toJson()['cmd'],
      'ping',
    );
  });
}
