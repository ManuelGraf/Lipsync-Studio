import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Wraps an [AudioPlayer] and exposes a smooth playhead for the transport and
/// the character preview.
///
/// audioplayers reports position only a few times per second — too coarse for
/// lip-sync. We interpolate between reports with a high-frequency ticker driven
/// by a [Stopwatch], and correct against each real report to prevent drift.
class PlaybackController extends ChangeNotifier {
  PlaybackController() {
    _posSub = _player.onPositionChanged.listen(_onReportedPosition);
    _completeSub = _player.onPlayerComplete.listen((_) => _onComplete());
  }

  final AudioPlayer _player = AudioPlayer();
  late final StreamSubscription<Duration> _posSub;
  late final StreamSubscription<void> _completeSub;

  Timer? _ticker;
  final Stopwatch _stopwatch = Stopwatch();
  double _baseSec = 0; // position at the moment playback (re)started
  double _positionSec = 0;
  double _durationSec = 0;
  bool _isPlaying = false;
  bool _hasSource = false;

  /// Total timeline length in seconds (from ffprobe, not the audio backend).
  double get duration => _durationSec;
  double get position => _positionSec.clamp(0.0, _durationSec);
  bool get isPlaying => _isPlaying;
  bool get hasSource => _hasSource;

  /// Playhead as a 0..1 fraction of the timeline.
  double get fraction =>
      _durationSec <= 0 ? 0 : (position / _durationSec).clamp(0.0, 1.0);

  /// Points the player at [wavPath] and resets the playhead. [durationSec] is
  /// the authoritative timeline length (from [AudioInfo]).
  Future<void> setSource(String wavPath, double durationSec) async {
    await _stopTicker();
    _isPlaying = false;
    _positionSec = 0;
    _baseSec = 0;
    _durationSec = durationSec;
    _hasSource = true;
    notifyListeners();
    try {
      await _player.setReleaseMode(ReleaseMode.stop);
      await _player.setSource(DeviceFileSource(wavPath));
    } catch (_) {
      // A source failure shouldn't crash the UI; the transport just won't play.
    }
  }

  Future<void> toggle() => _isPlaying ? pause() : play();

  Future<void> play() async {
    if (!_hasSource) return;
    // Restart from the beginning if we're parked at the very end.
    if (_durationSec > 0 && _positionSec >= _durationSec - 0.01) {
      await seek(0);
    }
    _isPlaying = true;
    _baseSec = _positionSec;
    _stopwatch
      ..reset()
      ..start();
    _startTicker();
    notifyListeners();
    try {
      await _player.resume();
    } catch (_) {}
  }

  Future<void> pause() async {
    _isPlaying = false;
    await _stopTicker();
    notifyListeners();
    try {
      await _player.pause();
    } catch (_) {}
  }

  /// Seeks to [sec] (clamped to the timeline).
  Future<void> seek(double sec) async {
    final target = sec.clamp(0.0, _durationSec);
    _positionSec = target;
    _baseSec = target;
    _stopwatch
      ..reset()
      ..start();
    notifyListeners();
    try {
      await _player.seek(Duration(milliseconds: (target * 1000).round()));
    } catch (_) {}
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 16), (_) {
      _positionSec = _baseSec + _stopwatch.elapsedMilliseconds / 1000.0;
      if (_durationSec > 0 && _positionSec >= _durationSec) {
        _positionSec = _durationSec;
      }
      notifyListeners();
    });
  }

  Future<void> _stopTicker() async {
    _ticker?.cancel();
    _ticker = null;
    _stopwatch.stop();
  }

  void _onReportedPosition(Duration d) {
    if (!_isPlaying) return;
    // Re-anchor the interpolation clock to the backend's real position.
    _baseSec = d.inMilliseconds / 1000.0;
    _stopwatch
      ..reset()
      ..start();
  }

  void _onComplete() {
    _isPlaying = false;
    _stopTicker();
    _positionSec = _durationSec;
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _posSub.cancel();
    _completeSub.cancel();
    _player.dispose();
    super.dispose();
  }
}
