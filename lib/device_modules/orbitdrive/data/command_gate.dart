import '../../../core/device/command_spec.dart';

/// Validates every outgoing OrbitDrive command against the command definitions in the module
/// manifest before it is sent over Bluetooth or Wi-Fi. Commands the manifest does not declare,
/// or values out of range, are rejected in the app and never reach the device.
class CommandGate {
  CommandGate(this._manifestCommands);

  /// Returns the manifest's `commands` list, or null while the manifest is not available.
  final List<Map<String, Object?>>? Function() _manifestCommands;

  List<Map<String, Object?>>? _cachedRaw;
  CommandValidator? _validator;

  /// Last rejection reason, for user feedback.
  String? lastRejection;

  /// Null when [command] with optional [value] (sent as `val`) may be sent.
  String? check(String command, {int? value}) {
    final raw = _manifestCommands();
    if (raw == null) return lastRejection = 'OrbitDrive module configuration is not loaded';
    if (!identical(raw, _cachedRaw)) {
      _cachedRaw = raw;
      _validator = CommandValidator(raw.map(CommandSpec.fromJson));
    }
    final err = _validator!.validate(command, {'val': ?value});
    lastRejection = err;
    return err;
  }
}
