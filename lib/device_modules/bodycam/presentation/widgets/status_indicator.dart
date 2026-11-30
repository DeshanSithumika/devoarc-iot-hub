import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/app_theme.dart';
import '../bodycam_controller.dart';
import 'cam_kit.dart';

/// Camera state as a pill: link state first, then recording / error / storage from /api/status.
class StatusIndicator extends StatelessWidget {
  final BodyCamController device;
  const StatusIndicator({super.key, required this.device});

  @override
  Widget build(BuildContext context) {
    final (label, color, pulse) = describe(context, device);
    return CamPill(label, color, pulse: pulse);
  }

  static (String, Color, bool) describe(BuildContext context, BodyCamController device) {
    final st = context.status;
    switch (device.link) {
      case BodyCamLink.notConfigured:
        return ('Not set up', st.muted, false);
      case BodyCamLink.connecting:
        return ('Connecting', st.info, true);
      case BodyCamLink.unreachable:
        return ('Offline', st.muted, false);
      case BodyCamLink.unauthorized:
        return ('Wrong token', st.warn, false);
      case BodyCamLink.connected:
        final s = device.status!;
        if (s.recording) return ('Recording', recRed(context), true);
        if (s.isError) return (_title(s.state), st.warn, false);
        if (s.storageLow) return ('Storage low', st.warn, false);
        return ('Ready', st.ok, false);
    }
  }

  static String _title(String state) {
    final t = state.replaceAll('_', ' ').toLowerCase();
    return t.isEmpty ? 'Error' : t[0].toUpperCase() + t.substring(1);
  }
}
