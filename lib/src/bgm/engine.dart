import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_soloud/flutter_soloud.dart';

import '../core/instruments.dart';
import '../core/pitch.dart';
import '../core/runtime.dart';
import '../core/sample_bank.dart';
import 'model.dart';

/// Schedules a [BgmScore] loop with sample-accurate timing + Tone-like phrasing.
final class BgmEngine {
  BgmEngine(this._bank);

  final SampleBank _bank;
  final _rng = math.Random();

  /// Placeholder until the host / game calls [play] with a real score.
  static final BgmScore unsetScore = BgmScore(
    id: '',
    title: '',
    bpm: 60,
    loopBars: 1,
    notes: const [],
  );

  BgmScore _score = unsetScore;
  double _volume = 0.5;
  bool enabled = true;
  bool _playing = false;
  bool _paused = false;
  int _generation = 0;
  int _fadeGeneration = 0;
  Timer? _loopTimer;
  Timer? _fadeTimer;
  final List<SoundHandle> _active = [];

  /// Default fade when muting / stopping from prefs.
  static const defaultFadeOut = Duration(milliseconds: 900);

  bool get isPlaying => _playing && !_paused;
  bool get isPaused => _paused;
  bool get isFadingOut => _fadeTimer?.isActive ?? false;
  BgmScore get score => _score;
  String get scoreKey => _score.id;
  bool get hasScore => _score.id.isNotEmpty;

  double get volume => _volume;

  set volume(double value) {
    _volume = value.clamp(0.0, 1.0);
    // Don't snap bus gain while a mute fade is in progress.
    if (!isFadingOut && AudioRuntime.instance.isReady) {
      AudioRuntime.instance.setMusicGain(_volume * BusGain.music);
    }
  }

  /// Cancel an in-flight mute fade and keep / resume the loop.
  void abortFadeOut() {
    if (!isFadingOut) return;
    _cancelFadeOut();
    if (AudioRuntime.instance.isReady) {
      AudioRuntime.instance.setMusicGain(_volume * BusGain.music);
    }
    if (_playing && !_paused && enabled) {
      _generation++;
      _cancelTimer();
      unawaited(_scheduleLoop(_generation));
    }
  }

  /// Switch track and (re)start if enabled. No-op restart if same id already playing.
  ///
  /// When [startPaused] is `true`, stages [score] in paused state without
  /// scheduling voices until [resume] is called.
  void play(
    BgmScore score, {
    bool forceRestart = false,
    bool startPaused = false,
  }) {
    final same =
        _score.id == score.id && _playing && !_paused && !isFadingOut;
    _score = score;
    if (!enabled) return;
    if (startPaused) {
      _cancelFadeOut();
      _playing = true;
      _paused = true;
      _generation++;
      _cancelTimer();
      _killVoices();
      return;
    }
    if (same && !forceRestart) return;
    _restart();
  }

  void start() {
    if ((_playing && !_paused && !isFadingOut) || !enabled || !hasScore) {
      return;
    }
    _restart();
  }

  /// Stop BGM. When [fadeOut] > 0, music bus fades to silence then voices stop.
  void stop({Duration fadeOut = Duration.zero}) {
    if ((!_playing && !isFadingOut) || fadeOut <= Duration.zero) {
      _hardStop(restoreGain: true);
      return;
    }
    // Stop scheduling new notes; keep voices while bus fades.
    _paused = false;
    _generation++;
    _cancelTimer();
    _fadeGeneration++;
    final gen = _fadeGeneration;
    AudioRuntime.instance.fadeMusicGain(0, fadeOut);
    _fadeTimer?.cancel();
    _fadeTimer = Timer(fadeOut, () {
      if (gen != _fadeGeneration) return;
      _hardStop(restoreGain: true);
    });
  }

  void pause() {
    if (!_playing || _paused) return;
    if (isFadingOut) {
      // Complete pending mute fade immediately so gain/state stay consistent.
      _hardStop(restoreGain: true);
      return;
    }
    _paused = true;
    _generation++;
    _cancelTimer();
    _killVoices();
  }

  void resume() {
    if (!_paused || !enabled || !hasScore) return;
    _paused = false;
    _playing = true;
    _cancelFadeOut();
    if (AudioRuntime.instance.isReady) {
      AudioRuntime.instance.setMusicGain(_volume * BusGain.music);
    }
    _generation++;
    unawaited(_scheduleLoop(_generation));
  }

  void dispose() {
    _hardStop(restoreGain: false);
  }

  void _cancelFadeOut() {
    _fadeGeneration++;
    _fadeTimer?.cancel();
    _fadeTimer = null;
  }

  void _hardStop({required bool restoreGain}) {
    _cancelFadeOut();
    _playing = false;
    _paused = false;
    _generation++;
    _cancelTimer();
    _killVoices();
    if (restoreGain && AudioRuntime.instance.isReady) {
      // Ready for next start at full prefs volume (bus was faded to 0).
      AudioRuntime.instance.setMusicGain(_volume * BusGain.music);
    }
  }

  void _restart() {
    _cancelFadeOut();
    _playing = true;
    _paused = false;
    if (AudioRuntime.instance.isReady) {
      AudioRuntime.instance.setMusicGain(_volume * BusGain.music);
    }
    _generation++;
    _cancelTimer();
    _killVoices();
    unawaited(_scheduleLoop(_generation));
  }

  Future<void> _scheduleLoop(int gen, {Duration? scheduledOrigin}) async {
    if (!isPlaying || gen != _generation) return;
    await _bank.ensureInstruments(_score.usedInstruments);
    if (!isPlaying || gen != _generation) return;

    final score = _score;
    final bus = AudioRuntime.instance.musicBus;
    final soloud = SoLoud.instance;

    // Small lead so the first note isn't late after scheduling work.
    const lead = Duration(milliseconds: 80);
    const pollWindow = Duration(milliseconds: 120);

    final now = soloud.getEngineTime();
    final minOrigin = now + lead;
    final origin = scheduledOrigin != null && scheduledOrigin > minOrigin
        ? scheduledOrigin
        : minOrigin;
    final rawLoopLen = score.durationForBeats(score.loopEndBeats);
    final loopLen = rawLoopLen < const Duration(milliseconds: 40)
        ? const Duration(milliseconds: 40)
        : rawLoopLen;
    final wakeLead = loopLen > const Duration(milliseconds: 180)
        ? const Duration(milliseconds: 90)
        : Duration(microseconds: loopLen.inMicroseconds ~/ 2);
    final nextOrigin = origin + loopLen;

    final melodyHuman = 0.025 + _rng.nextDouble() * 0.015;
    final pipaHuman = 0.02 + _rng.nextDouble() * 0.015;

    for (final note in score.notes) {
      if (!isPlaying || gen != _generation) return;
      if (note.prob < 1.0 && _rng.nextDouble() >= note.prob) continue;

      final at =
          origin +
          score.durationForBeats(note.beats) +
          _humanize(note.layer, melodyHuman, pipaHuman);

      final instrument = score.instrumentFor(note.layer);
      switch (note.layer) {
        case ScoreLayer.intro:
          _playMelodic(
            bus,
            soloud,
            score,
            note,
            at,
            instrument: instrument,
            velocity: 0.5 + _rng.nextDouble() * 0.2,
          );
        case ScoreLayer.melody:
          final shaped = _shapeMelody(note);
          _playMelodic(
            bus,
            soloud,
            score,
            note,
            at,
            instrument: instrument,
            velocity: shaped.velocity,
            dur: shaped.dur,
            mark: note.mark,
          );
        case ScoreLayer.pipa:
          _track(
            _bank.playAt(
              bus: bus,
              instrument: instrument,
              note: note.note,
              volume:
                  InstrumentGain.forInstrument(instrument) *
                  (0.55 + _rng.nextDouble() * 0.2),
              atTime: at,
              hold: score.durationForBeats(noteBeats(note.dur)),
            ),
          );
        case ScoreLayer.drum:
          _track(
            _bank.playAt(
              bus: bus,
              instrument: instrument,
              note: note.note,
              volume:
                  InstrumentGain.forInstrument(instrument) *
                  (note.velocity ?? 0.4),
              atTime: at,
              hold: score.durationForBeats(noteBeats(note.dur)),
              release: const Duration(milliseconds: 40),
            ),
          );
        case ScoreLayer.chime:
          _track(
            _bank.playAt(
              bus: bus,
              instrument: instrument,
              note: note.note,
              volume:
                  InstrumentGain.forInstrument(instrument) *
                  (0.12 + _rng.nextDouble() * 0.08),
              atTime: at,
              hold: score.durationForBeats(noteBeats(note.dur)),
            ),
          );
        case ScoreLayer.drone:
          _playBass(
            bus,
            soloud,
            score,
            note.note,
            note.dur,
            note.velocity ?? 0.24,
            at,
            instrument: instrument,
          );
      }
    }

    // Sleep until close to [nextOrigin - wakeLead], then align tightly.
    void armNext() {
      if (!isPlaying || gen != _generation) return;
      final remaining = nextOrigin - wakeLead - soloud.getEngineTime();
      if (remaining <= Duration.zero) {
        _active.removeWhere((h) => !soloud.getIsValidVoiceHandle(h));
        unawaited(_scheduleLoop(gen, scheduledOrigin: nextOrigin));
        return;
      }
      final slice = remaining > pollWindow ? remaining - pollWindow : remaining;
      _cancelTimer();
      _loopTimer = Timer(slice, armNext);
    }

    armNext();
  }

  Duration _humanize(ScoreLayer layer, double melodyH, double pipaH) {
    final sec = switch (layer) {
      ScoreLayer.intro => (_rng.nextDouble() * 2 - 1) * 0.04,
      ScoreLayer.melody => (_rng.nextDouble() * 2 - 1) * melodyH,
      ScoreLayer.pipa => (_rng.nextDouble() * 2 - 1) * pipaH,
      ScoreLayer.drone => (_rng.nextDouble() * 2 - 1) * 0.02,
      ScoreLayer.chime => (_rng.nextDouble() * 2 - 1) * 0.04,
      ScoreLayer.drum => 0.0,
    };
    return Duration(microseconds: (sec * 1e6).round());
  }

  ({String dur, double velocity}) _shapeMelody(ScoreNote note) {
    final mark = note.mark;
    final dur = applyPhraseDur(note.dur, mark);
    final velocity = switch (mark) {
      PhraseMark.lyr => 0.78 + _rng.nextDouble() * 0.15,
      PhraseMark.stc => 0.42 + _rng.nextDouble() * 0.12,
      PhraseMark.rise => 0.72 + _rng.nextDouble() * 0.1,
      PhraseMark.fall => 0.5 + _rng.nextDouble() * 0.1,
      null => 0.6 + _rng.nextDouble() * 0.15,
    };
    return (dur: dur, velocity: velocity);
  }

  void _playMelodic(
    Bus bus,
    SoLoud soloud,
    BgmScore score,
    ScoreNote note,
    Duration at, {
    required Instrument instrument,
    required double velocity,
    String? dur,
    PhraseMark? mark,
  }) {
    final hold = score.durationForBeats(noteBeats(dur ?? note.dur));
    final peak = InstrumentGain.forInstrument(instrument) * velocity;
    final handle = _bank.playAt(
      bus: bus,
      instrument: instrument,
      note: note.note,
      volume: peak,
      atTime: at,
      hold: hold,
      release: mark == PhraseMark.stc
          ? const Duration(milliseconds: 50)
          : const Duration(milliseconds: 120),
    );
    _track(handle);

    // Gentle swell during the note (not after stop).
    if (mark == PhraseMark.lyr && hold > const Duration(milliseconds: 400)) {
      final mid = at + Duration(microseconds: hold.inMicroseconds ~/ 3);
      soloud.fadeScheduled(
        handle,
        mid,
        peak * 0.92,
        const Duration(milliseconds: 180),
      );
      soloud.fadeScheduled(
        handle,
        mid + const Duration(milliseconds: 180),
        peak,
        const Duration(milliseconds: 280),
      );
    }
  }

  /// Soft low pad via pitched sample — avoids SoLoud sine (constant buzz).
  void _playBass(
    Bus bus,
    SoLoud soloud,
    BgmScore score,
    String noteName,
    String dur,
    double vel,
    Duration at, {
    required Instrument instrument,
  }) {
    const fadeIn = Duration(milliseconds: 220);
    const fadeOut = Duration(milliseconds: 400);
    final hold = score.durationForBeats(noteBeats(dur));
    final peak = (InstrumentGain.bass * vel).clamp(0.0, 1.0);
    final releaseAt = at + (hold > fadeOut ? hold - fadeOut : fadeIn);
    final handle = _bank.playAt(
      bus: bus,
      instrument: instrument,
      note: noteName,
      volume: 0,
      atTime: at,
      hold: hold + fadeOut,
      release: Duration.zero, // we own the envelope below
    );
    _track(handle);
    soloud.fadeScheduled(handle, at, peak, fadeIn);
    soloud.fadeScheduled(handle, releaseAt, 0, fadeOut, thenStop: true);
  }

  void _track(SoundHandle handle) => _active.add(handle);

  void _cancelTimer() {
    _loopTimer?.cancel();
    _loopTimer = null;
  }

  void _killVoices() {
    final soloud = SoLoud.instance;
    for (final h in _active) {
      if (soloud.getIsValidVoiceHandle(h)) soloud.stop(h);
    }
    _active.clear();
  }
}
