import 'package:material_ui/material_ui.dart';

import '../../data/camera_api.dart';
import '../widgets/mjpeg_view.dart';

class PreviewScreen extends StatelessWidget {
  final CameraApi api;
  const PreviewScreen({super.key, required this.api});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: const Text('Live preview')),
      body: SafeArea(child: MjpegView(api: api)),
    );
  }
}
