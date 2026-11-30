import 'package:material_ui/material_ui.dart';
import 'package:devoarc_iot_hub/device_modules/orbitdrive/services/media_service.dart';

class MediaControls extends StatelessWidget {
  final MediaService media;
  const MediaControls({super.key, required this.media});
  @override
  Widget build(BuildContext context) {
    final m = media.current;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(iconSize: 32, onPressed: media.previous, icon: const Icon(Icons.skip_previous)),
        IconButton.filled(iconSize: 40, onPressed: media.playPause, icon: Icon(m.playing ? Icons.pause : Icons.play_arrow)),
        IconButton(iconSize: 32, onPressed: media.next, icon: const Icon(Icons.skip_next)),
      ],
    );
  }
}
