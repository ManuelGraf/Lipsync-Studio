import 'dart:io';

/// Locates external CLI executables: a user-configured path wins, otherwise
/// search PATH via `where`/`which`.
class ToolLocator {
  /// Returns a usable executable path for [candidates], or null if none found.
  ///
  /// [configuredPath] (from Settings) is checked first. Then each name in
  /// [candidates] is resolved against PATH.
  static Future<String?> resolve(
    List<String> candidates, {
    String? configuredPath,
  }) async {
    if (configuredPath != null && configuredPath.trim().isNotEmpty) {
      if (File(configuredPath).existsSync()) return configuredPath;
    }
    for (final name in candidates) {
      final onPath = await _which(name);
      if (onPath != null) return onPath;
    }
    return null;
  }

  static Future<String?> _which(String name) async {
    final cmd = Platform.isWindows ? 'where' : 'which';
    try {
      final result = await Process.run(cmd, [name]);
      if (result.exitCode == 0) {
        final out = (result.stdout as String).trim();
        if (out.isEmpty) return null;
        // `where` can return multiple lines; take the first.
        return out.split(RegExp(r'[\r\n]+')).first.trim();
      }
    } on ProcessException {
      // where/which not available or errored.
    }
    return null;
  }
}
