import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'app_state.dart';
import 'widgets/character_preview.dart';
import 'widgets/mouth_shapes_panel.dart';
import 'widgets/settings_dialog.dart';
import 'widgets/single_asset_drop_panel.dart';
import 'widgets/timeline_player.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState();
  await state.init();
  runApp(LipsyncStudioApp(state: state));
}

class LipsyncStudioApp extends StatelessWidget {
  const LipsyncStudioApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lipsync Studio',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: HomeScreen(state: state),
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Lipsync Studio'),
            actions: [
              IconButton(
                tooltip: 'Settings',
                icon: const Icon(Icons.settings),
                onPressed: () => showDialog(
                  context: context,
                  builder: (_) => SettingsDialog(state: state),
                ),
              ),
            ],
          ),
          body: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _mainColumn(context)),
              const VerticalDivider(width: 1),
              SizedBox(width: 260, child: _sidebar(context)),
            ],
          ),
        );
      },
    );
  }

  Widget _mainColumn(BuildContext context) {
    final warning = state.assetSizeWarning;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top: live character preview (left) + input & pipeline status (right).
          SizedBox(
            height: 300,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 5, child: CharacterPreview(state: state)),
                const SizedBox(width: 16),
                Expanded(
                  flex: 6,
                  child: SingleChildScrollView(child: _inputAndStatus(context)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // Transport + scrubbable waveform timeline.
          TimelinePlayer(state: state),
          const SizedBox(height: 16),
          if (warning != null) ...[
            _sizeWarningBanner(context, warning),
            const SizedBox(height: 12),
          ],
          // Asset drop areas.
          MouthShapesPanel(state: state),
          const SizedBox(height: 12),
          SingleAssetDropPanel(
            title: 'Eye blink',
            icon: Icons.remove_red_eye,
            hint: 'Transparent PNG for the closed-eye (blink) state.',
            path: state.settings.eyeBlinkPath,
            onPick: state.setEyeBlink,
            onClear: state.clearEyeBlink,
          ),
          const SizedBox(height: 12),
          SingleAssetDropPanel(
            title: 'Body shape',
            icon: Icons.accessibility_new,
            hint: 'Base body layer shown for the whole clip.',
            path: state.settings.bodyShapePath,
            onPick: state.setBodyShape,
            onClear: state.clearBodyShape,
          ),
        ],
      ),
    );
  }

  Widget _inputAndStatus(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MainDropZone(state: state),
        if (state.inputPath != null) ...[
          const SizedBox(height: 16),
          _StageRow(label: 'Extract audio', stage: state.extract),
          _StageRow(label: 'Rhubarb cues', stage: state.rhubarb),
          _StageRow(label: 'Whisper transcript', stage: state.whisper),
          if (state.audioInfo != null) ...[
            const SizedBox(height: 12),
            _audioAttributes(context),
          ],
        ],
      ],
    );
  }

  Widget _sizeWarningBanner(BuildContext context, String message) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.12),
        border: Border.all(color: Colors.orange),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber, color: Colors.orange, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message,
                style: const TextStyle(color: Colors.orange, fontSize: 12)),
          ),
        ],
      ),
    );
  }

  Widget _audioAttributes(BuildContext context) {
    final a = state.audioInfo!;
    Widget chip(String label, String value) => Chip(
          label: Text('$label: $value'),
          visualDensity: VisualDensity.compact,
        );
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        chip('Duration', a.durationLabel),
        chip('Sample rate', '${a.sampleRate} Hz'),
        chip('Channels', '${a.channels}'),
        chip('Codec', a.codec),
        chip('Bitrate', a.bitRateLabel),
      ],
    );
  }

  Widget _sidebar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Exports',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          _fpsField(context),
          const SizedBox(height: 10),
          _blinkField(context),
          const SizedBox(height: 16),
          _ExportButton(
            icon: Icons.data_object,
            label: 'Save lipsync JSON',
            enabled: state.canSaveJson,
            onPressed: () => _saveJson(context),
          ),
          const SizedBox(height: 10),
          _ExportButton(
            icon: Icons.movie_filter,
            label: 'Save DaVinci timeline',
            enabled: state.canSaveTimeline,
            onPressed: () => _saveTimeline(context),
          ),
          const SizedBox(height: 10),
          _ExportButton(
            icon: Icons.subtitles,
            label: 'Export word SRT',
            enabled: state.canSaveSrt,
            onPressed: () => _saveSrt(context),
          ),
          const Spacer(),
          _toolStatus(context),
        ],
      ),
    );
  }

  Widget _fpsField(BuildContext context) {
    return Row(
      children: [
        const Text('FPS:'),
        const SizedBox(width: 8),
        SizedBox(
          width: 80,
          child: TextFormField(
            initialValue: state.settings.fps.toString(),
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              isDense: true,
              border: OutlineInputBorder(),
            ),
            onChanged: (v) {
              final n = int.tryParse(v);
              if (n != null && n > 0) state.setFps(n);
            },
          ),
        ),
        const SizedBox(width: 6),
        const Tooltip(
          message: 'Must match your DaVinci Resolve project frame rate.',
          child: Icon(Icons.info_outline, size: 16),
        ),
      ],
    );
  }

  Widget _blinkField(BuildContext context) {
    return Row(
      children: [
        const Text('Blink every:'),
        const SizedBox(width: 8),
        SizedBox(
          width: 70,
          child: TextFormField(
            initialValue: (state.settings.blinkIntervalMs / 1000).toString(),
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              isDense: true,
              border: OutlineInputBorder(),
              suffixText: 's',
            ),
            onChanged: (v) {
              final secs = double.tryParse(v);
              if (secs != null && secs > 0) {
                state.setBlinkInterval((secs * 1000).round());
              }
            },
          ),
        ),
        const SizedBox(width: 6),
        const Tooltip(
          message: 'How often the eye-blink PNG appears (auto-generated).',
          child: Icon(Icons.info_outline, size: 16),
        ),
      ],
    );
  }

  Widget _toolStatus(BuildContext context) {
    Widget row(String name, bool ok) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              Icon(ok ? Icons.check_circle : Icons.cancel,
                  size: 14, color: ok ? Colors.green : Colors.orange),
              const SizedBox(width: 6),
              Text(name, style: const TextStyle(fontSize: 12)),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(),
        const Text('Tools', style: TextStyle(fontWeight: FontWeight.bold)),
        row('ffmpeg / ffprobe', state.ffmpegReady),
        row('rhubarb', state.rhubarbReady),
        row('faster-whisper', state.whisperReady),
      ],
    );
  }

  // ---- Save handlers ----
  Future<void> _saveJson(BuildContext context) async {
    await _saveText(
      context,
      content: state.rhubarbRawJson,
      defaultName: state.defaultExportName('_lipsync.json'),
      extension: 'json',
      successLabel: 'Lipsync JSON saved',
    );
  }

  Future<void> _saveTimeline(BuildContext context) async {
    String xml;
    try {
      xml = state.buildFcpxml();
    } catch (e) {
      _snack(context, 'Timeline error: $e', error: true);
      return;
    }
    await _saveText(
      context,
      content: xml,
      defaultName: state.defaultExportName('.fcpxml'),
      extension: 'fcpxml',
      successLabel: 'DaVinci timeline saved',
    );
  }

  Future<void> _saveSrt(BuildContext context) async {
    await _saveText(
      context,
      content: state.buildSrt(),
      defaultName: state.defaultExportName('.srt'),
      extension: 'srt',
      successLabel: 'Word SRT saved',
    );
  }

  Future<void> _saveText(
    BuildContext context, {
    required String content,
    required String defaultName,
    required String extension,
    required String successLabel,
  }) async {
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Save $extension',
      fileName: defaultName,
      type: FileType.custom,
      allowedExtensions: [extension],
    );
    if (path == null) return;
    try {
      File(path).writeAsStringSync(content);
      if (context.mounted) _snack(context, '$successLabel → $path');
    } catch (e) {
      if (context.mounted) _snack(context, 'Save failed: $e', error: true);
    }
  }

  void _snack(BuildContext context, String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? Colors.red.shade700 : null,
    ));
  }
}

class _MainDropZone extends StatefulWidget {
  const _MainDropZone({required this.state});
  final AppState state;

  @override
  State<_MainDropZone> createState() => _MainDropZoneState();
}

class _MainDropZoneState extends State<_MainDropZone> {
  bool _hovering = false;

  Future<void> _pick() async {
    final res = await FilePicker.platform.pickFiles();
    if (res != null && res.files.single.path != null) {
      widget.state.loadFile(res.files.single.path!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final input = widget.state.inputPath;
    return DropTarget(
      onDragEntered: (_) => setState(() => _hovering = true),
      onDragExited: (_) => setState(() => _hovering = false),
      onDragDone: (detail) {
        setState(() => _hovering = false);
        if (detail.files.isNotEmpty) {
          widget.state.loadFile(detail.files.first.path);
        }
      },
      child: InkWell(
        onTap: _pick,
        child: Container(
          height: 140,
          decoration: BoxDecoration(
            border: Border.all(
              color: _hovering
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).dividerColor,
              width: _hovering ? 3 : 1.5,
            ),
            borderRadius: BorderRadius.circular(12),
            color: _hovering
                ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.06)
                : null,
          ),
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.upload_file,
                    size: 40, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: 8),
                Text(
                  input ?? 'Drop a video or audio file here, or click to browse',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 14),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StageRow extends StatelessWidget {
  const _StageRow({required this.label, required this.stage});
  final String label;
  final StageState stage;

  @override
  Widget build(BuildContext context) {
    Widget indicator;
    Color color;
    switch (stage.status) {
      case StageStatus.idle:
        indicator = const Icon(Icons.circle_outlined, size: 16);
        color = Colors.grey;
        break;
      case StageStatus.running:
        indicator = const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2));
        color = Colors.blue;
        break;
      case StageStatus.done:
        indicator =
            const Icon(Icons.check_circle, size: 16, color: Colors.green);
        color = Colors.green;
        break;
      case StageStatus.error:
        indicator = const Icon(Icons.error, size: 16, color: Colors.red);
        color = Colors.red;
        break;
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 20, child: Center(child: indicator)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(color: color)),
                if (stage.error != null)
                  Text(stage.error!,
                      style:
                          const TextStyle(fontSize: 11, color: Colors.red)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExportButton extends StatelessWidget {
  const _ExportButton({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: enabled ? onPressed : null,
      icon: Icon(icon),
      label: Text(label, textAlign: TextAlign.center),
      style: FilledButton.styleFrom(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      ),
    );
  }
}
