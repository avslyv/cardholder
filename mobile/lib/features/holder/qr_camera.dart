import 'package:flutter/widgets.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class QrCamera extends StatefulWidget {
  const QrCamera({super.key, required this.onCode, required this.errorBuilder});

  final ValueChanged<String> onCode;
  final Widget Function(bool denied) errorBuilder;

  @override
  State<QrCamera> createState() => _QrCameraState();
}

class _QrCameraState extends State<QrCamera> with WidgetsBindingObserver {
  final _controller = MobileScannerController(
    autoStart: false,
    formats: const [BarcodeFormat.qrCode],
  );
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    if (!mounted || _hidden || _controller.value.isStarting) return;
    await _controller.start();
    if (mounted && _hidden) await _controller.stop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Permission prompts can make the app inactive without hiding it.
    if (state == AppLifecycleState.inactive) return;
    _hidden = state != AppLifecycleState.resumed;
    if (_hidden) {
      _controller.stop();
    } else if (_controller.value.hasCameraPermission) {
      _start();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MobileScanner(
    controller: _controller,
    onDetect: (capture) {
      if (!mounted || _hidden) return;
      for (final code in capture.barcodes) {
        if (code.format == BarcodeFormat.qrCode && code.rawValue != null) {
          widget.onCode(code.rawValue!);
          return;
        }
      }
    },
    errorBuilder: (_, error) => widget.errorBuilder(
      error.errorCode == MobileScannerErrorCode.permissionDenied,
    ),
  );
}
