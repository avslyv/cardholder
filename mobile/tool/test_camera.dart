import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Camera stand-in shared by widget tests and documentation screenshots.
class TestCamera extends MobileScannerPlatform {
  TestCamera() {
    final original = MobileScannerPlatform.instance;
    MobileScannerPlatform.instance = this;
    addTearDown(() async {
      MobileScannerPlatform.instance = original;
      await _frames.close();
    });
  }

  final _frames = StreamController<BarcodeCapture>.broadcast();
  Widget preview = const SizedBox.expand();
  bool denied = false;
  bool running = false;

  void show(String raw) => _frames.add(
    BarcodeCapture(
      barcodes: [Barcode(format: BarcodeFormat.qrCode, rawValue: raw)],
    ),
  );

  @override
  Stream<BarcodeCapture> get barcodesStream => _frames.stream;
  @override
  Stream<TorchState> get torchStateStream => const Stream.empty();
  @override
  Stream<double> get zoomScaleStateStream => const Stream.empty();

  @override
  Future<MobileScannerViewAttributes> start(StartOptions startOptions) async {
    if (denied) {
      throw const MobileScannerException(
        errorCode: MobileScannerErrorCode.permissionDenied,
      );
    }
    running = true;
    return const MobileScannerViewAttributes(
      cameraDirection: CameraFacing.back,
      currentTorchMode: TorchState.off,
      size: Size.square(720),
    );
  }

  @override
  Widget buildCameraView() => preview;

  @override
  Future<void> stop() async => running = false;

  @override
  Future<void> dispose() => stop();
}
