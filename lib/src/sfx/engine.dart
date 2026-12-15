import '../core/instruments.dart';
import '../core/runtime.dart';
import '../core/sample_bank.dart';

/// One-shot SFX player — play any shipped [AudioSample] directly.
///
/// Assumes [SampleBank] was warmed via [TenetAudio.init]; never loads on play.
final class SfxEngine {
  SfxEngine(this._bank);

  final SampleBank _bank;
  final Stopwatch _clock = Stopwatch()..start();
  final Map<AudioSample, int> _lastPlayedMs = {};

  double _volume = 1.0;
  bool enabled = true;

  static const defaultGain = 0.4;
  static const defaultHold = Duration(milliseconds: 180);
  static const defaultThrottle = Duration(milliseconds: 80);

  double get volume => _volume;

  set volume(double value) {
    _volume = value.clamp(0.0, 1.0);
    if (AudioRuntime.instance.isReady) {
      AudioRuntime.instance.setSfxGain(_volume * BusGain.sfx);
    }
  }

  /// Returns `true` when a voice was started; `false` if muted / not ready / throttled.
  bool play(
    AudioSample sample, {
    double gain = defaultGain,
    Duration hold = defaultHold,
    Duration throttle = defaultThrottle,
  }) {
    if (!enabled) return false;
    final runtime = AudioRuntime.instance;
    if (!runtime.isReady || !_bank.isInstrumentReady(sample.instrument)) {
      return false;
    }

    final nowMs = _clock.elapsedMilliseconds;
    final lastMs = _lastPlayedMs[sample];
    if (lastMs != null && nowMs - lastMs < throttle.inMilliseconds) {
      return false;
    }
    _lastPlayedMs[sample] = nowMs;

    _bank.playNow(
      bus: runtime.sfxBus,
      instrument: sample.instrument,
      note: sample.note,
      volume: InstrumentGain.forInstrument(sample.instrument) * gain,
      hold: hold,
    );
    return true;
  }
}
