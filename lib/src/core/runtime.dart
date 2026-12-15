import 'package:flutter_soloud/flutter_soloud.dart';

import 'instruments.dart';
import 'pitch.dart';

/// SoLoud bootstrap: music / sfx buses + Tone-like FX chain.
///
/// Music ≈ short hall reverb + mild EQ3. SFX ≈ room reverb.
final class AudioRuntime {
  AudioRuntime._();

  static final AudioRuntime instance = AudioRuntime._();

  Bus? _musicBus;
  Bus? _sfxBus;
  bool _ready = false;
  Future<void>? _initFuture;

  bool get isReady => _ready;

  Bus get musicBus => _require(_musicBus, 'musicBus');
  Bus get sfxBus => _require(_sfxBus, 'sfxBus');

  /// Single-flight init — concurrent callers share one future.
  Future<void> ensureInit() {
    if (_ready) return Future.value();
    return _initFuture ??= _doInit();
  }

  Future<void> _doInit() async {
    try {
      final soloud = SoLoud.instance;
      // flutter_soloud already tears down a leftover native player on hot restart.
      if (!soloud.isInitialized) {
        final deviceRate = await soloud.getPlaybackDeviceSampleRate();
        await soloud.init(
          sampleRate: deviceRate == 48000 ? 48000 : 44100,
        );
      }

      // BGM pre-schedules a full loop of voices; 16/72 is easy to exhaust and
      // SoLoud then steals the oldest instance of the *same* sample mid-note.
      soloud.setMaxActiveVoiceCount(256);

      await _musicBus?.dispose();
      await _sfxBus?.dispose();

      _musicBus = soloud.createMixingBus(name: 'tenet_music')
        ..playOnEngine(volume: BusGain.music);
      _sfxBus = soloud.createMixingBus(name: 'tenet_sfx')
        ..playOnEngine(volume: BusGain.sfx);

      _applyMusicFx(_musicBus!);
      _applySfxFx(_sfxBus!);
      _ready = true;
    } catch (_) {
      _initFuture = null;
      rethrow;
    }
  }

  void setMusicGain(double gain) => _setBusGain(_musicBus, gain);
  void setSfxGain(double gain) => _setBusGain(_sfxBus, gain);

  /// Fade music bus volume to [to] over [time] (SoLoud `fadeVolume`).
  void fadeMusicGain(double to, Duration time) {
    final handle = _musicBus?.soundHandle;
    if (handle == null) return;
    final target = to.clamp(0.0, 1.0);
    if (time <= Duration.zero) {
      SoLoud.instance.setVolume(handle, target);
      return;
    }
    SoLoud.instance.fadeVolume(handle, target, time);
  }

  Future<void> dispose() async {
    _ready = false;
    _initFuture = null;
    await _musicBus?.dispose();
    await _sfxBus?.dispose();
    _musicBus = null;
    _sfxBus = null;
    if (SoLoud.instance.isInitialized) {
      SoLoud.instance.deinit();
    }
  }

  void _applyMusicFx(Bus bus) {
    final verb = bus.filters.freeverbFilter;
    verb.activate(index: 0);
    verb.roomSize().value = 0.48;
    verb.damp().value = 0.55;
    verb.width().value = 1.0;
    verb.wet().value = 0.1;

    final eq = bus.filters.parametricEqFilter;
    eq.activate(index: 1);
    eq.numBands().value = 3;
    eq.bandFreq(0).value = 120;
    eq.bandQ(0).value = 0.9;
    eq.bandGain(0).value = dbToGain(-3);
    eq.bandFreq(1).value = 900;
    eq.bandQ(1).value = 1.0;
    eq.bandGain(1).value = dbToGain(1.5);
    eq.bandFreq(2).value = 4500;
    eq.bandQ(2).value = 1.0;
    eq.bandGain(2).value = dbToGain(1);
  }

  void _applySfxFx(Bus bus) {
    final verb = bus.filters.freeverbFilter;
    verb.activate(index: 0);
    verb.roomSize().value = 0.34;
    verb.damp().value = 0.55;
    verb.width().value = 1.0;
    verb.wet().value = 0.12;
  }

  void _setBusGain(Bus? bus, double gain) {
    final handle = bus?.soundHandle;
    if (handle == null) return;
    final safe = gain.isFinite ? gain.clamp(0.0, 1.0) : 0.0;
    SoLoud.instance.setVolume(handle, safe);
  }

  T _require<T>(T? value, String name) {
    if (value == null) {
      throw StateError('AudioRuntime not initialized ($name)');
    }
    return value;
  }
}
