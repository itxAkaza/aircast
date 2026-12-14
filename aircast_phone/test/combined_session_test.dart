import 'dart:async';
import 'dart:typed_data';

import 'package:aircast_phone/controller/camera_stream_controller.dart';
import 'package:aircast_phone/controller/client_controller.dart';
import 'package:aircast_phone/controller/mic_controller.dart';
import 'package:aircast_phone/screens/home_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'package:shared_protocol/shared_protocol.dart';

class _Client extends ClientController {
  final frames = <Uint8List>[];

  // The fake must never load pairing credentials from the platform.
  @override
  // ignore: must_call_super
  void onInit() {
    isConnected.value = true;
    sessionToken.value = 'test-session';
  }

  @override
  bool sendControl(Map<String, dynamic> json) => true;

  @override
  bool sendAudioFrame(Uint8List pcmBytes) {
    frames.add(pcmBytes);
    return true;
  }
}

class _Recorder extends Fake implements AudioRecorder {
  final chunks = StreamController<Uint8List>.broadcast();
  bool running = false;
  Completer<bool>? permission;

  @override
  Future<bool> hasPermission({bool request = true}) async =>
      permission?.future ?? Future.value(true);

  @override
  Future<Stream<Uint8List>> startStream(RecordConfig config) async {
    running = true;
    return chunks.stream;
  }

  @override
  Future<bool> isRecording() async => running;

  @override
  Future<String?> stop() async {
    running = false;
    return null;
  }

  @override
  Future<void> dispose() => chunks.close();
}

class _Camera extends CameraStreamController {
  @override
  Future<void> initPreview() async {
    isCameraReady.value = true;
  }

  @override
  void startStreaming() => isStreaming.value = true;

  @override
  void stopStreaming({String reason = 'Stopped'}) {
    isStreaming.value = false;
    resumePending.value = false;
  }
}

void main() {
  testWidgets(
    'Both coordinates the existing camera and mic across navigation',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final client = _Client();
      Get.put<ClientController>(client, permanent: true);
      final recorder = _Recorder();
      final mic = Get.put(MicController(recorder: recorder), permanent: true);
      final camera = Get.put<CameraStreamController>(
        _Camera(),
        permanent: true,
      );
      await tester.pumpWidget(const GetMaterialApp(home: HomeScreen()));
      await tester.tap(find.text('Both'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start both'));
      await tester.pumpAndSettle();
      expect(camera.isStreaming.value, isTrue);
      expect(recorder.running, isTrue);
      expect(mic.currentConfig.mode, StreamMode.both);
      client.isReconnecting.value = true;
      client.isConnected.value = false;
      await tester.pump();
      expect(camera.resumePending.value, isTrue);
      expect(recorder.running, isTrue);
      client.sessionToken.value = 'replacement-session';
      client.isConnected.value = true;
      client.isReconnecting.value = false;
      await tester.pump();
      expect(camera.isStreaming.value, isTrue);
      expect(mic.currentConfig.mode, StreamMode.both);
      recorder.chunks.add(Uint8List(800));
      recorder.chunks.add(Uint8List(1120));
      await tester.pump();
      expect(client.frames.single.length, AudioConfig.frameBytes20ms);
      await tester.tap(find.text('Mute'));
      recorder.chunks.add(Uint8List.fromList(List.filled(1920, 10)));
      await tester.pumpAndSettle();
      expect(client.frames.last.every((byte) => byte == 0), isTrue);
      expect(camera.isStreaming.value, isTrue);
      await tester.ensureVisible(find.text('Stop Camera'));
      await tester.tap(find.text('Stop Camera'));
      await tester.pumpAndSettle();
      expect(mic.currentConfig.mode, StreamMode.mic);
      expect(recorder.running, isTrue);
      await tester.tap(find.text('Start Camera'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(camera.isStreaming.value, isTrue);
      await tester.tap(find.text('Return to Mic + Camera'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Stop all'));
      // StreamSubscription.cancel can complete on the real event loop.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(camera.isStreaming.value, isFalse);
      expect(mic.isStreaming.value, isFalse);
      expect(mic.isBusy.value, isFalse);
      expect(recorder.running, isFalse);
      recorder.permission = Completer<bool>();
      await tester.tap(find.text('Start both'));
      await tester.pump();
      await tester.tap(find.text('Stop all'));
      recorder.permission!.complete(true);
      await tester.pumpAndSettle();
      expect(recorder.running, isFalse);
      expect(camera.isStreaming.value, isFalse);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Mic Only'), findsOneWidget);
      expect(find.text('Cam Only'), findsOneWidget);
      await Get.deleteAll(force: true);
      await tester.pump();
    },
  );
}
