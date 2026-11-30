import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/camera_api.dart';
import '../../domain/recording_file.dart';
import '../../../../app/theme/tokens.dart';
import '../bodycam_controller.dart';
import '../widgets/cam_kit.dart';

class RecordingsScreen extends ConsumerStatefulWidget {
  const RecordingsScreen({super.key, required this.deviceId});
  final String deviceId;

  @override
  ConsumerState<RecordingsScreen> createState() => _RecordingsScreenState();
}

class _RecordingsScreenState extends ConsumerState<RecordingsScreen> {
  List<RecordingFile>? _files;
  String? _error;
  final Map<String, double> _progress = {};

  CameraApi? get _api => ref.read(bodyCamControllerProvider(widget.deviceId)).api;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = _api;
    if (api == null) {
      // Still connecting: keep the skeleton; the listener in build() loads once connected.
      // Otherwise never leave the skeleton up forever with nothing to ask.
      final link = ref.read(bodyCamControllerProvider(widget.deviceId)).link;
      if (link == BodyCamLink.unreachable || link == BodyCamLink.unauthorized) {
        setState(() => _error = 'The camera is not connected. Go back, reconnect, then try again.');
      }
      return;
    }
    if (_error != null) setState(() => _error = null);
    try {
      final f = await api.files();
      if (!mounted) return;
      setState(() {
        _files = f;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _download(RecordingFile f) async {
    final api = _api;
    if (api == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final dir = await getApplicationDocumentsDirectory();
    final dest = File('${dir.path}/${f.id}');
    setState(() => _progress[f.id] = 0);
    try {
      await api.download(f.id, dest, f.size, onProgress: (p) => mounted ? setState(() => _progress[f.id] = p) : null);
      if (!mounted) return;
      setState(() => _progress.remove(f.id));
      messenger.showSnackBar(
        SnackBar(
          content: Text('Saved ${f.id}'),
          action: SnackBarAction(
            label: 'Share',
            onPressed: () => SharePlus.instance.share(ShareParams(files: [XFile(dest.path)])),
          ),
        ),
      );
    } catch (e) {
      if (await dest.exists()) await dest.delete();
      if (!mounted) return;
      setState(() => _progress.remove(f.id));
      messenger.showSnackBar(SnackBar(content: Text('Download failed: $e')));
    }
  }

  Future<void> _delete(RecordingFile f) async {
    final api = _api;
    if (api == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${f.id}?'),
        content: const Text('This permanently removes the recording from the camera\'s MicroSD card.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await api.deleteFile(f.id);
      await _load();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Delete failed: $e')));
    }
  }

  String _date(DateTime? d) {
    if (d == null) return 'time not set';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    // Keeps the camera controller (and its connection) alive while this screen is open, and loads
    // the list as soon as it connects.
    ref.watch(bodyCamControllerProvider(widget.deviceId));
    ref.listen(bodyCamControllerProvider(widget.deviceId), (_, c) {
      if (c.link == BodyCamLink.connected && c.api != null && _files == null) {
        _load();
      } else if ((c.link == BodyCamLink.unreachable || c.link == BodyCamLink.unauthorized) && _files == null && _error == null) {
        setState(() => _error = 'The camera is not connected. Go back, reconnect, then try again.');
      }
    });
    final files = _files;
    final total = files?.fold<int>(0, (a, f) => a + f.size) ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Recordings'),
        actions: [IconButton(tooltip: 'Refresh', icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      body: CamScope(
        child: _error != null
            ? Center(
                child: CamMessage(
                  icon: Icons.cloud_off_outlined,
                  color: Theme.of(context).colorScheme.error,
                  title: 'Could not load recordings',
                  body: _error,
                  actions: [OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Try again'))],
                ),
              )
            : files == null
            ? ListView(
                padding: const EdgeInsets.all(DaSpace.gutter),
                children: [for (var i = 0; i < 5; i++) const Padding(padding: EdgeInsets.only(bottom: 8), child: CamSkeleton(height: 72))],
              )
            : files.isEmpty
            ? const Center(
                child: CamMessage(
                  icon: Icons.video_library_outlined,
                  title: 'No recordings yet',
                  body: 'Recordings appear here once the camera has saved them to its MicroSD card.',
                ),
              )
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(DaSpace.gutter, DaSpace.sm, DaSpace.gutter, DaSpace.xxl),
                  itemCount: files.length + 1,
                  separatorBuilder: (_, _) => const SizedBox(height: DaSpace.sm),
                  itemBuilder: (_, i) {
                    if (i == 0) {
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
                        child: Text('${files.length} ON MICROSD · ${_mb(total)}', style: Theme.of(context).textTheme.labelSmall),
                      );
                    }
                    final f = files[i - 1];
                    final p = _progress[f.id];
                    final red = recRed(context);
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(DaSpace.md, DaSpace.sm, DaSpace.xs, DaSpace.sm),
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: (f.recording ? red : camAmber).withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(DaRadius.sm),
                              ),
                              child: Icon(
                                f.recording ? Icons.fiber_manual_record : Icons.movie_outlined,
                                color: f.recording ? red : camAmber,
                              ),
                            ),
                            const SizedBox(width: DaSpace.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(f.id, style: Theme.of(context).textTheme.titleSmall, overflow: TextOverflow.ellipsis),
                                  const SizedBox(height: 4),
                                  if (p != null)
                                    Row(
                                      children: [
                                        Expanded(
                                          child: LinearProgressIndicator(value: p, borderRadius: BorderRadius.circular(4)),
                                        ),
                                        const SizedBox(width: 8),
                                        Text('${(p * 100).round()}%', style: const TextStyle(fontSize: 12, fontFeatures: DaFonts.tabular)),
                                      ],
                                    )
                                  else
                                    Text(
                                      '${f.sizeLabel} · ${f.recording ? 'recording now' : _date(f.modified)}',
                                      style: TextStyle(
                                        color: f.recording ? red : Theme.of(context).colorScheme.onSurfaceVariant,
                                        fontSize: 12.5,
                                        fontFeatures: DaFonts.tabular,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (!f.recording && p == null) ...[
                              IconButton(tooltip: 'Download', icon: const Icon(Icons.download_outlined), onPressed: () => _download(f)),
                              IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: () => _delete(f)),
                            ] else
                              const SizedBox(width: DaSpace.md),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
      ),
    );
  }

  static String _mb(int bytes) =>
      bytes >= 1 << 30 ? '${(bytes / (1 << 30)).toStringAsFixed(1)} GB' : '${(bytes / (1 << 20)).toStringAsFixed(0)} MB';
}
