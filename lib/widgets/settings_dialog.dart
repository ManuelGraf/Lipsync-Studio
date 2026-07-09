import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../app_state.dart';

/// A simple dialog to configure the four external tool paths + whisper model.
class SettingsDialog extends StatefulWidget {
  const SettingsDialog({super.key, required this.state});

  final AppState state;

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  late final TextEditingController _ffmpeg;
  late final TextEditingController _ffprobe;
  late final TextEditingController _rhubarb;
  late final TextEditingController _whisper;
  late final TextEditingController _model;
  late final TextEditingController _modelDir;

  @override
  void initState() {
    super.initState();
    final s = widget.state.settings;
    _ffmpeg = TextEditingController(text: s.ffmpegPath ?? '');
    _ffprobe = TextEditingController(text: s.ffprobePath ?? '');
    _rhubarb = TextEditingController(text: s.rhubarbPath ?? '');
    _whisper = TextEditingController(text: s.whisperPath ?? '');
    _model = TextEditingController(text: s.whisperModel);
    _modelDir = TextEditingController(text: s.whisperModelDir ?? '');
  }

  @override
  void dispose() {
    _ffmpeg.dispose();
    _ffprobe.dispose();
    _rhubarb.dispose();
    _whisper.dispose();
    _model.dispose();
    _modelDir.dispose();
    super.dispose();
  }

  Future<void> _pickExe(TextEditingController c) async {
    final res = await FilePicker.platform.pickFiles();
    if (res != null && res.files.single.path != null) {
      setState(() => c.text = res.files.single.path!);
    }
  }

  Future<void> _pickDir(TextEditingController c) async {
    final dir = await FilePicker.platform.getDirectoryPath();
    if (dir != null) setState(() => c.text = dir);
  }

  @override
  Widget build(BuildContext context) {
    final resolved = _resolvedHints();
    return AlertDialog(
      title: const Text('Settings — External Tools'),
      content: SizedBox(
        width: 640,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Leave a tool path blank to auto-detect it on your PATH. '
                'A configured path overrides PATH.',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 16),
              _field('ffmpeg', _ffmpeg, resolved['ffmpeg']),
              _field('ffprobe', _ffprobe, resolved['ffprobe']),
              _field('rhubarb', _rhubarb, resolved['rhubarb']),
              _field('Faster-Whisper binary (whisper-faster.exe)', _whisper,
                  resolved['whisper']),
              _plainField('Whisper model name (e.g. small.en, medium, large-v3)',
                  _model),
              _dirField('Whisper model folder (optional — where models cache)',
                  _modelDir),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () async {
            await widget.state.updateToolPaths(
              ffmpeg: _ffmpeg.text,
              ffprobe: _ffprobe.text,
              rhubarb: _rhubarb.text,
              whisper: _whisper.text,
              whisperModel: _model.text,
              whisperModelDir: _modelDir.text,
            );
            if (context.mounted) Navigator.of(context).pop();
          },
          child: const Text('Save'),
        ),
      ],
    );
  }

  Map<String, String?> _resolvedHints() => {
        'ffmpeg': widget.state.ffmpegExe,
        'ffprobe': widget.state.ffprobeExe,
        'rhubarb': widget.state.rhubarbExe,
        'whisper': widget.state.whisperExe,
      };

  Widget _field(String label, TextEditingController c, String? resolved) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: c,
                  decoration: InputDecoration(
                    labelText: label,
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Browse…',
                icon: const Icon(Icons.folder_open),
                onPressed: () => _pickExe(c),
              ),
            ],
          ),
          if (c.text.isEmpty && resolved != null)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 4),
              child: Text('Auto-detected: $resolved',
                  style:
                      const TextStyle(fontSize: 11, color: Colors.green)),
            ),
          if (c.text.isEmpty && resolved == null)
            const Padding(
              padding: EdgeInsets.only(top: 4, left: 4),
              child: Text('Not found on PATH',
                  style: TextStyle(fontSize: 11, color: Colors.orange)),
            ),
        ],
      ),
    );
  }

  /// A plain text field with no browse button (e.g. the model name).
  Widget _plainField(String label, TextEditingController c) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextField(
          controller: c,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
            isDense: true,
          ),
        ),
      );

  /// A text field whose browse button picks a directory.
  Widget _dirField(String label, TextEditingController c) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: c,
                decoration: InputDecoration(
                  labelText: label,
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'Browse folder…',
              icon: const Icon(Icons.folder_open),
              onPressed: () => _pickDir(c),
            ),
          ],
        ),
      );
}
