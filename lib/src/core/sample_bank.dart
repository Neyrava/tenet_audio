import 'package:flutter_soloud/flutter_soloud.dart';

import 'instruments.dart';
import 'pitch.dart';
import 'runtime.dart';

/// FluidR3 sample cache with pre-indexed nearest-key pitch shifting via [scale].
final class SampleBank {
  SampleBank();

  static const _defaultRelease = Duration(milliseconds: 90);
  static const _sfxFadeOut = Duration(milliseconds: 15);

  static final Map<Instrument, SampleIndex> _indices = {
    for (final entry in InstrumentSamples.keys.entries)
      entry.key: SampleIndex(entry.value),
  };

  final Map<(Instrument, String), AudioSource> _sources = {};
  final Map<(Instrument, String), ({AudioSource source, double scale})>
      _resolvedCache = {};
  final Map<Instrument, Future<void>> _instrumentWarm = {};
  bool _ready = false;
  Future<void>? _warmFuture;

  bool get isReady => _ready;

  bool isInstrumentReady(Instrument instrument) {
    final keys = InstrumentSamples.keys[instrument];
    if (keys == null || keys.isEmpty) return false;
    for (final key in keys) {
      if (!_sources.containsKey((instrument, key))) return false;
    }
    return true;
  }

  /// Load one instrument (SFX can warm wood without waiting on full BGM bank).
  Future<void> ensureInstrument(Instrument instrument) {
    if (_ready || isInstrumentReady(instrument)) return Future.value();
    return _instrumentWarm[instrument] ??= _loadInstrument(instrument);
  }

  /// Load only the requested [instruments] in parallel.
  Future<void> ensureInstruments(Iterable<Instrument> instruments) {
    final pending = <Future<void>>[
      for (final instrument in instruments.toSet())
        if (!isInstrumentReady(instrument)) ensureInstrument(instrument),
    ];
    if (pending.isEmpty) return Future.value();
    return Future.wait(pending);
  }

  Future<void> warmUp() {
    if (_ready) return Future.value();
    return _warmFuture ??= _doWarmUp();
  }

  Future<void> _loadInstrument(Instrument instrument) async {
    try {
      await AudioRuntime.instance.ensureInit();
      final soloud = SoLoud.instance;
      final keys = InstrumentSamples.keys[instrument]!;
      final pending = [
        for (final key in keys)
          if (!_sources.containsKey((instrument, key))) key,
      ];
      await Future.wait(
        pending.map((key) async {
          final source = await soloud.loadAsset(
            InstrumentSamples.assetPath(instrument, key),
          );
          _sources[(instrument, key)] = source;
        }),
      );
      if (InstrumentSamples.keys.keys.every(isInstrumentReady)) {
        _ready = true;
      }
    } catch (_) {
      _instrumentWarm.remove(instrument);
      rethrow;
    }
  }

  Future<void> _doWarmUp() async {
    try {
      await Future.wait(
        InstrumentSamples.keys.keys.map(ensureInstrument),
      );
      _ready = true;
    } catch (_) {
      _warmFuture = null;
      rethrow;
    }
  }

  /// Immediate one-shot (SFX).
  SoundHandle playNow({
    required Bus bus,
    required Instrument instrument,
    required String note,
    required double volume,
    Duration? hold,
  }) {
    final resolved = _resolve(instrument, note);
    final handle = bus.play(
      resolved.source,
      volume: volume.clamp(0.0, 1.0),
      scale: resolved.scale,
    );
    if (hold != null && hold > Duration.zero) {
      final fade = hold < _sfxFadeOut ? hold : _sfxFadeOut;
      SoLoud.instance.scheduleStop(handle, hold, fadeOut: fade);
    }
    return handle;
  }

  /// Sample-accurate schedule (BGM).
  ///
  /// Soft-releases before stop so guzheng/pipa plucks are not hard-cut.
  /// Voices are protected so SoLoud will not steal them when the same sample
  /// is scheduled again (nearest-key mapping reuses one [AudioSource]).
  SoundHandle playAt({
    required Bus bus,
    required Instrument instrument,
    required String note,
    required double volume,
    required Duration atTime,
    Duration? hold,
    Duration release = _defaultRelease,
    bool protect = true,
  }) {
    final peak = volume.clamp(0.0, 1.0);
    final soloud = SoLoud.instance;
    final resolved = _resolve(instrument, note);
    late final SoundHandle handle;
    if (hold == null || hold <= Duration.zero) {
      handle = bus.playScheduled(
        resolved.source,
        atTime,
        volume: peak,
        scale: resolved.scale,
      );
    } else if (release <= Duration.zero) {
      // Caller owns envelope (e.g. bass fade-in/out).
      handle = bus.playScheduled(
        resolved.source,
        atTime,
        duration: hold,
        volume: peak,
        scale: resolved.scale,
      );
    } else {
      final fade = release > hold ? hold : release;
      handle = bus.playScheduled(
        resolved.source,
        atTime,
        duration: hold,
        fadeOut: fade,
        volume: peak,
        scale: resolved.scale,
      );
    }
    if (protect) soloud.setProtectVoice(handle, true);
    return handle;
  }

  Future<void> dispose() async {
    _warmFuture = null;
    _instrumentWarm.clear();
    _resolvedCache.clear();
    for (final source in _sources.values) {
      if (SoLoud.instance.isInitialized) {
        await SoLoud.instance.disposeSource(source);
      }
    }
    _sources.clear();
    _ready = false;
  }

  ({AudioSource source, double scale}) _resolve(
    Instrument instrument,
    String note,
  ) {
    final cacheKey = (instrument, note);
    final cached = _resolvedCache[cacheKey];
    if (cached != null) return cached;

    final index = _indices[instrument]!;
    final match = index.resolve(note);
    final source = _sources[(instrument, match.sampleKey)];
    if (source == null) {
      throw StateError(
        'Sample not loaded: ${instrument.name}/${match.sampleKey}',
      );
    }
    final result = (source: source, scale: match.scale);
    _resolvedCache[cacheKey] = result;
    return result;
  }
}
