import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models/mouth_shape.dart';

/// Drop zone + thumbnails for the mouth-shape PNGs, with per-shape letter
/// assignment. Highlights letters the current cues need but lack.
class MouthShapesPanel extends StatefulWidget {
  const MouthShapesPanel({super.key, required this.state});

  final AppState state;

  @override
  State<MouthShapesPanel> createState() => _MouthShapesPanelState();
}

class _MouthShapesPanelState extends State<MouthShapesPanel> {
  bool _hovering = false;

  Future<void> _pick() async {
    final res = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: ['png'],
    );
    if (res != null) {
      widget.state.addMouthShapes(
          res.files.where((f) => f.path != null).map((f) => f.path!).toList());
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final shapes = state.settings.mouthShapes;
    final missing = state.missingShapeLetters;

    return DropTarget(
      onDragEntered: (_) => setState(() => _hovering = true),
      onDragExited: (_) => setState(() => _hovering = false),
      onDragDone: (detail) {
        setState(() => _hovering = false);
        state.addMouthShapes(detail.files.map((f) => f.path).toList());
      },
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border.all(
            color: _hovering
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).dividerColor,
            width: _hovering ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(10),
          color: _hovering
              ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.05)
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.face_retouching_natural, size: 18),
                const SizedBox(width: 6),
                const Text('Mouth shapes',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(width: 8),
                Text('(drop PNGs, or ',
                    style: Theme.of(context).textTheme.bodySmall),
                InkWell(
                  onTap: _pick,
                  child: Text('browse',
                      style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.primary,
                          decoration: TextDecoration.underline)),
                ),
                Text(')', style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
            if (missing.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Cues need shapes for: ${missing.join(", ")} — assign PNGs to enable the timeline export.',
                  style: const TextStyle(color: Colors.orange, fontSize: 12),
                ),
              ),
            const SizedBox(height: 10),
            if (shapes.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: Text('No mouth shapes yet. Drop mouth-A.png … mouth-X.png here.',
                      style: TextStyle(color: Colors.grey)),
                ),
              )
            else
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final shape in shapes) _thumbnail(context, shape),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _thumbnail(BuildContext context, MouthShape shape) {
    final file = File(shape.path);
    final exists = file.existsSync();
    return Container(
      width: 96,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 56,
            child: exists
                ? Image.file(file, fit: BoxFit.contain)
                : const Icon(Icons.broken_image, color: Colors.red),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              DropdownButton<String>(
                value: shape.letter,
                isDense: true,
                underline: const SizedBox.shrink(),
                items: [
                  for (final l in kMouthLetters)
                    DropdownMenuItem(value: l, child: Text(l)),
                ],
                onChanged: (v) {
                  if (v != null) widget.state.setMouthLetter(shape, v);
                },
              ),
              InkWell(
                onTap: () => widget.state.removeMouthShape(shape),
                child: const Icon(Icons.close, size: 16, color: Colors.grey),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
