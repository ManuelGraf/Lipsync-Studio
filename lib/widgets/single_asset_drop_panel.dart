import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

/// A persistent drop area for a single PNG layer (eye-blink or body). Shows a
/// thumbnail with a clear button once assigned. Only accepts `.png`.
class SingleAssetDropPanel extends StatefulWidget {
  const SingleAssetDropPanel({
    super.key,
    required this.title,
    required this.icon,
    required this.path,
    required this.onPick,
    required this.onClear,
    this.hint,
  });

  final String title;
  final IconData icon;

  /// Current assigned PNG path, or null.
  final String? path;

  /// Called with the chosen PNG path.
  final ValueChanged<String> onPick;
  final VoidCallback onClear;

  /// Optional helper line under the title.
  final String? hint;

  @override
  State<SingleAssetDropPanel> createState() => _SingleAssetDropPanelState();
}

class _SingleAssetDropPanelState extends State<SingleAssetDropPanel> {
  bool _hovering = false;

  Future<void> _pick() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['png'],
    );
    final path = res?.files.single.path;
    if (path != null) widget.onPick(path);
  }

  void _accept(List<String> paths) {
    final png = paths.firstWhere(
      (f) => p.extension(f).toLowerCase() == '.png',
      orElse: () => '',
    );
    if (png.isNotEmpty) widget.onPick(png);
  }

  @override
  Widget build(BuildContext context) {
    final path = widget.path;
    return DropTarget(
      onDragEntered: (_) => setState(() => _hovering = true),
      onDragExited: (_) => setState(() => _hovering = false),
      onDragDone: (detail) {
        setState(() => _hovering = false);
        _accept(detail.files.map((f) => f.path).toList());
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
                Icon(widget.icon, size: 18),
                const SizedBox(width: 6),
                Text(widget.title,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(width: 8),
                Text('(drop PNG, or ',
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
            if (widget.hint != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(widget.hint!,
                    style: Theme.of(context).textTheme.bodySmall),
              ),
            const SizedBox(height: 10),
            if (path == null || path.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('None yet.', style: TextStyle(color: Colors.grey)),
              )
            else
              _thumbnail(context, path),
          ],
        ),
      ),
    );
  }

  Widget _thumbnail(BuildContext context, String path) {
    final file = File(path);
    final exists = file.existsSync();
    return Row(
      children: [
        Container(
          width: 96,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            border: Border.all(color: Theme.of(context).dividerColor),
            borderRadius: BorderRadius.circular(8),
          ),
          child: SizedBox(
            height: 56,
            child: exists
                ? Image.file(file, fit: BoxFit.contain)
                : const Icon(Icons.broken_image, color: Colors.red),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(p.basename(path),
              style: const TextStyle(fontSize: 12),
              overflow: TextOverflow.ellipsis),
        ),
        IconButton(
          tooltip: 'Remove',
          icon: const Icon(Icons.close, size: 18, color: Colors.grey),
          onPressed: widget.onClear,
        ),
      ],
    );
  }
}
