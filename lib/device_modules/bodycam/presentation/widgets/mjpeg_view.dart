import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../data/camera_api.dart';

/// Renders the camera's MJPEG preview stream. Disconnects when disposed.
class MjpegView extends StatefulWidget {
  final CameraApi api;
  final BoxFit fit;
  const MjpegView({super.key, required this.api, this.fit = BoxFit.contain});

  @override
  State<MjpegView> createState() => _MjpegViewState();
}

class _MjpegViewState extends State<MjpegView> {
  StreamSubscription<Uint8List>? _sub;
  Uint8List? _frame;
  String? _error;
  int _frames = 0;
  DateTime _since = DateTime.now();
  double _fps = 0;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  void _connect() {
    _sub?.cancel();
    setState(() => _error = null);
    _sub = widget.api.preview().listen(
      (f) {
        _frames++;
        final el = DateTime.now().difference(_since).inMilliseconds;
        if (el > 1000) {
          _fps = _frames * 1000 / el;
          _frames = 0;
          _since = DateTime.now();
        }
        setState(() => _frame = f);
      },
      onError: (Object e) => setState(() => _error = e.toString()),
      onDone: () => mounted ? setState(() => _error ??= 'Preview ended') : null,
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Container(color: Colors.black),
        if (_frame != null) Image.memory(_frame!, gaplessPlayback: true, fit: widget.fit),
        if (_frame == null && _error == null) const Center(child: CircularProgressIndicator()),
        if (_error != null)
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_error!, style: const TextStyle(color: Colors.white70)),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: _connect, child: const Text('Retry')),
              ],
            ),
          ),
        if (_frame != null)
          Positioned(
            right: 8,
            bottom: 8,
            child: Text('${_fps.toStringAsFixed(1)} fps', style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ),
      ],
    );
  }
}
