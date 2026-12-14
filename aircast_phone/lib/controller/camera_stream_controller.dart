import 'dart:async';
import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:jni/jni.dart';
import 'package:shared_protocol/shared_protocol.dart';
import '../native/camera_bridge.g.dart';
import 'client_controller.dart';

class CameraStreamController extends GetxController with WidgetsBindingObserver {
  final ClientController client = Get.find<ClientController>();

  final RxInt textureId = (-1).obs;
  final RxInt previewRotation = 90.obs;
  final RxInt actualWidth = 1280.obs;
  final RxInt actualHeight = 720.obs;
  final RxBool isCameraReady = false.obs;
  final RxBool isStreaming = false.obs;
  final RxBool isBlackoutMode = false.obs;
  final RxBool isInPipMode = false.obs;

  final Rx<VideoPreset> preset = VideoPreset.balanced.obs;
  final RxInt jpegQuality = 75.obs;
  final RxInt effectiveQuality = 75.obs;
  final RxBool mirrorHorizontal = false.obs;
  final RxBool lowLightBoost = false.obs;
  final RxInt exposureIndex = 0.obs;
  final RxInt minExposure = 0.obs;
  final RxInt maxExposure = 0.obs;
  final RxBool torchEnabled = false.obs;
  final RxBool hasTorch = false.obs;
  final RxDouble zoomRatio = 1.0.obs;
  final RxDouble minZoom = 1.0.obs;
  final RxDouble maxZoom = 4.0.obs;

  final RxList<String> lensLabels = <String>[].obs;
  final RxInt activeLensIndex = 0.obs;

  // Live Telemetry & Stage Timings
  final RxInt captureFps = 0.obs;
  final RxInt sentFps = 0.obs;
  final RxInt droppedFrames = 0.obs;
  final RxDouble mbps = 0.0.obs;
  final RxDouble convMs = 0.0.obs;
  final RxDouble jpegMs = 0.0.obs;
  final RxDouble sendMs = 0.0.obs;
  final RxString statusText = 'Starting native CameraX preview...'.obs;

  Timer? _statsTimer;
  Worker? _connWorker;
  Worker? _retryWorker;
  int _lastCaptured = 0;
  int _lastSent = 0;
  int _lastBytes = 0;
  final resumePending = false.obs;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);

    _connWorker = ever(client.isConnected, (bool connected) {
      if (!connected && isStreaming.value) {
        final retry = client.isReconnecting.value;
        stopStreaming(reason: retry ? 'Waiting to reconnect…' : 'Disconnected');
        resumePending.value = retry;
      } else if (connected && resumePending.value) {
        resumePending.value = false;
        startStreaming();
      }
    });
    _retryWorker = ever(client.isReconnecting, (bool retrying) {
      if (!retrying && !client.isConnected.value) {
        resumePending.value = false;
        statusText.value = 'Disconnected';
      }
    });

    _statsTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!Platform.isAndroid || !isCameraReady.value) return;

      final cap = AirCastCameraBridge.readCapturedTotal();
      final sent = AirCastCameraBridge.readSentTotal();
      final bytes = AirCastCameraBridge.readBytesSentTotal();
      final packedSize = AirCastCameraBridge.readFrameSize();

      if (packedSize > 0) {
        actualWidth.value = (packedSize >> 16) & 0xFFFF;
        actualHeight.value = packedSize & 0xFFFF;
      }

      captureFps.value = cap >= _lastCaptured ? (cap - _lastCaptured) : 0;
      sentFps.value = sent >= _lastSent ? (sent - _lastSent) : 0;
      mbps.value = bytes >= _lastBytes ? ((bytes - _lastBytes) * 8.0) / 1000000.0 : 0.0;
      droppedFrames.value = AirCastCameraBridge.readDroppedTotal();
      effectiveQuality.value = AirCastCameraBridge.readEffectiveQuality();
      previewRotation.value = AirCastCameraBridge.readPreviewRotation();
      _syncPipStateFromNative();
      convMs.value = AirCastCameraBridge.readConvUs() / 1000.0;
      jpegMs.value = AirCastCameraBridge.readJpegUs() / 1000.0;
      sendMs.value = AirCastCameraBridge.readSendUs() / 1000.0;

      _lastCaptured = cap;
      _lastSent = sent;
      _lastBytes = bytes;

      // Refresh lens list & torch/exposure capabilities once CameraX finishes binding
      if (lensLabels.isEmpty) {
        _refreshCameraCapabilities();
      }

      final errStr = _readAndReleaseString(AirCastCameraBridge.readLastError());
      if (errStr.isNotEmpty) {
        statusText.value = errStr;
      } else if (isStreaming.value) {
        statusText.value = sentFps.value > 0
            ? 'Sending video to ${client.serverName.value}'
            : 'Waiting for video frames…';
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && Platform.isAndroid &&
        !isCameraReady.value && AirCastCameraBridge.hasCameraPermission()) {
      initPreview();
    }
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    if (Platform.isAndroid) {
      _syncPipStateFromNative();
    }
  }

  void _syncPipStateFromNative() {
    final pip = AirCastCameraBridge.readIsInPipMode();
    if (isInPipMode.value != pip) {
      isInPipMode.value = pip;
      if (pip) {
        isBlackoutMode.value = false;
      }
    }
  }

  @override
  void onReady() {
    super.onReady();
    initPreview();
  }

  Future<void> initPreview() async {
    if (!Platform.isAndroid) return;

    if (!AirCastCameraBridge.hasCameraPermission()) {
      AirCastCameraBridge.requestCameraPermission();
      statusText.value = 'Grant Camera permission, then tap Retry Preview.';
      return;
    }

    final p = preset.value;
    actualWidth.value = p.width;
    actualHeight.value = p.height;

    final id = AirCastCameraBridge.startCamera(
      p.width,
      p.height,
      p.fps,
      jpegQuality.value,
      activeLensIndex.value,
    );

    if (id < 0) {
      final err = _readAndReleaseString(AirCastCameraBridge.readLastError());
      statusText.value = err.isEmpty ? 'Failed to start CameraX' : err;
      return;
    }

    textureId.value = id;
    isCameraReady.value = true;
    statusText.value = 'Preview ready (${p.label}) — tap Start Camera to stream';

    // Give CameraX a brief moment to bind lenses asynchronously
    await Future.delayed(const Duration(milliseconds: 500));
    if (isClosed) return;
    _refreshCameraCapabilities();
  }

  void _refreshCameraCapabilities() {
    final count = AirCastCameraBridge.readLensCount();
    if (count > 0) {
      final labels = <String>[];
      for (var i = 0; i < count; i++) {
        labels.add(_readAndReleaseString(AirCastCameraBridge.readLensLabel(i)));
      }
      lensLabels.assignAll(labels);
      activeLensIndex.value = AirCastCameraBridge.readActiveLensIndex();
    }
    previewRotation.value = AirCastCameraBridge.readPreviewRotation();
    hasTorch.value = AirCastCameraBridge.hasTorch();
    minZoom.value = AirCastCameraBridge.readMinZoom();
    maxZoom.value = AirCastCameraBridge.readMaxZoom().clamp(1.0, 8.0);
    zoomRatio.value = zoomRatio.value.clamp(minZoom.value, maxZoom.value);

    final minExp = AirCastCameraBridge.readMinExposure();
    final maxExp = AirCastCameraBridge.readMaxExposure();
    minExposure.value = minExp;
    maxExposure.value = maxExp;
    exposureIndex.value = exposureIndex.value.clamp(minExp, maxExp);
  }

  void startStreaming() {
    if (isClosed || isStreaming.value || !isCameraReady.value) return;
    if (!client.isConnected.value || client.sessionToken.value.isEmpty) {
      statusText.value = 'Connect to PC first (missing session token)';
      return;
    }

    final hostJ = client.lastHost.value.toJString();
    final tokenJ = client.sessionToken.value.toJString();
    try {
      final ok = AirCastCameraBridge.startStreaming(
        hostJ,
        client.videoPort.value,
        tokenJ,
      );
      isStreaming.value = ok;
      if (ok) {
        _lastCaptured = 0;
        _lastSent = 0;
        _lastBytes = 0;
        convMs.value = 0.0;
        jpegMs.value = 0.0;
        sendMs.value = 0.0;
        statusText.value = 'Connecting video to ${client.serverName.value}…';
        client.log('Camera streaming started on port ${client.videoPort.value}');
      } else {
        final err = _readAndReleaseString(AirCastCameraBridge.readLastError());
        statusText.value = err.isEmpty ? 'Failed to start video stream' : err;
      }
    } catch (error) {
      isStreaming.value = false;
      statusText.value = 'Camera start failed: $error';
    } finally {
      hostJ.release();
      tokenJ.release();
    }
  }

  void stopStreaming({String reason = 'Camera stopped'}) {
    resumePending.value = false;
    if (isStreaming.value) AirCastCameraBridge.stopStreaming();
    isStreaming.value = false;
    captureFps.value = 0;
    sentFps.value = 0;
    mbps.value = 0.0;
    convMs.value = 0.0;
    jpegMs.value = 0.0;
    sendMs.value = 0.0;
    statusText.value = reason;
  }

  void enterPipMode() {
    if (!Platform.isAndroid) return;
    final ok = AirCastCameraBridge.enterPipMode();
    if (ok) {
      isBlackoutMode.value = false;
    } else {
      statusText.value = 'Picture-in-Picture not supported on this device';
    }
  }

  Future<void> selectLens(int index) async {
    if (index < 0 || index >= lensLabels.length) return;
    activeLensIndex.value = index;
    AirCastCameraBridge.switchLens(index);
    final isFront = lensLabels[index].toLowerCase().contains('front');
    mirrorHorizontal.value = isFront;
    if (isFront) torchEnabled.value = false;
    zoomRatio.value = 1.0;
    exposureIndex.value = 0;

    await Future.delayed(const Duration(milliseconds: 350));
    if (isClosed) return;
    _refreshCameraCapabilities();
  }

  void selectPreset(VideoPreset next) {
    preset.value = next;
    actualWidth.value = next.width;
    actualHeight.value = next.height;
    jpegQuality.value = next.quality;
    effectiveQuality.value = next.quality;
    AirCastCameraBridge.applyPreset(next.width, next.height, next.fps, next.quality);
    if (isStreaming.value) {
      statusText.value = 'Streaming ${next.label} to ${client.serverName.value}';
    }
  }

  void updateQuality(int q) {
    jpegQuality.value = q;
    effectiveQuality.value = q;
    AirCastCameraBridge.applyJpegQuality(q);
  }

  void toggleMirror() {
    mirrorHorizontal.value = !mirrorHorizontal.value;
    AirCastCameraBridge.applyMirror(mirrorHorizontal.value);
  }

  void toggleLowLight() {
    lowLightBoost.value = !lowLightBoost.value;
    AirCastCameraBridge.applyLowLight(lowLightBoost.value);
  }

  void updateExposure(int index) {
    if (maxExposure.value <= minExposure.value) return;
    final clamped = index.clamp(minExposure.value, maxExposure.value);
    exposureIndex.value = clamped;
    AirCastCameraBridge.applyExposure(clamped);
  }

  void toggleTorch() {
    if (!hasTorch.value) return;
    final next = !torchEnabled.value;
    if (AirCastCameraBridge.applyTorch(next)) {
      torchEnabled.value = next;
    }
  }

  void updateZoom(double value) {
    zoomRatio.value = value.clamp(minZoom.value, maxZoom.value);
    AirCastCameraBridge.applyZoomRatio(zoomRatio.value);
  }

  void tapToFocus(double normX, double normY) {
    AirCastCameraBridge.focusAt(normX, normY);
  }

  void setBlackoutMode(bool enabled) {
    isBlackoutMode.value = enabled;
  }

  String _readAndReleaseString(JString? jStr) {
    if (jStr == null) return '';
    try {
      return jStr.toDartString();
    } finally {
      jStr.release();
    }
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    _statsTimer?.cancel();
    _connWorker?.dispose();
    _retryWorker?.dispose();
    if (Platform.isAndroid) {
      AirCastCameraBridge.stopCamera();
    }
    super.onClose();
  }
}
