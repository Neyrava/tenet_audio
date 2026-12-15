import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'bgm/engine.dart';
import 'bgm/model.dart';
import 'core/instruments.dart';
import 'core/runtime.dart';
import 'core/sample_bank.dart';
import 'prefs.dart';
import 'sfx/engine.dart';

part 'widgets/tenet_audio_host.dart';

/// App 音频入口：初始化、Bgm 列表切换、点击音效切换、开关与音量控制。
///
/// 实现 [ChangeNotifier]，设置页可直接监听开关、音量、当前曲目与点击音效变化。
final class TenetAudio extends ChangeNotifier {
  TenetAudio._() {
    _bank = SampleBank();
    _sfx = SfxEngine(_bank);
    _bgm = BgmEngine(_bank);
  }

  static final TenetAudio instance = TenetAudio._();

  static const _prefsKey = 'tenet_audio.prefs_v1';

  late final SampleBank _bank;
  late final SfxEngine _sfx;
  late final BgmEngine _bgm;

  AudioPrefs _prefs = const AudioPrefs();
  AudioSample _clickSample = AudioSample.woodC5;
  List<BgmScore> _bgmList = const [];
  int _bgmIndex = -1;
  BgmScore? _activeScore;

  Future<void>? _initFuture;
  Timer? _persistTimer;
  bool _autoStartOnInit = true;
  bool _initialized = false;
  bool _explicitlyStopped = false;
  bool _inBackground = false;
  bool _musicOnDirty = false;
  bool _sfxOnDirty = false;
  bool _musicVolDirty = false;
  bool _sfxVolDirty = false;
  bool _bgmIdDirty = false;
  bool _clickSampleDirty = false;
  bool _suppressNextTapClick = false;

  /// 当前开关与音量（来自本地保存，或 [init] 的默认四参数）。
  AudioPrefs get prefs => _prefs;

  /// 当前全局点击音效枚举。
  AudioSample get clickSample => _clickSample;

  /// 已配置的 BGM 播放列表。
  List<BgmScore> get bgmList => _bgmList;

  /// 当前 BGM 在 [bgmList] 中的索引；未在列表中或列表为空时为 `-1`。
  int get currentBgmIndex => _bgmIndex;

  /// 当前选中的 BGM 曲谱（可能处于暂停或静音状态）。
  BgmScore? get currentBgm => _activeScore;

  bool get isInitialized => _initialized && AudioRuntime.instance.isReady;

  /// 启动初始化：加载偏好 → 预热采样 → 按偏好播放 BGM。
  ///
  /// - [bgmList]：可选 BGM 列表，配合 [initialBgmIndex] 指定默认曲目。
  /// - [clickSample]：全局点击音效（[AudioSample] 包含项目全部音频）。
  /// - [musicOn] / [sfxOn] / [musicVol] / [sfxVol]：仅在**没有**本地存档时生效。
  Future<void> init({
    List<BgmScore> bgmList = const [],
    int initialBgmIndex = 0,
    AudioSample clickSample = AudioSample.woodC5,
    bool musicOn = true,
    bool sfxOn = true,
    double musicVol = 0.5,
    double sfxVol = 1.0,
  }) {
    return _initFuture ??= _doInit(
      bgmList: bgmList,
      initialBgmIndex: initialBgmIndex,
      clickSample: clickSample,
      initPrefs: AudioPrefs(
        musicOn: musicOn,
        sfxOn: sfxOn,
        musicVol: musicVol,
        sfxVol: sfxVol,
      ).clamped(),
    );
  }

  Future<void> _doInit({
    required List<BgmScore> bgmList,
    required int initialBgmIndex,
    required AudioSample clickSample,
    required AudioPrefs initPrefs,
  }) async {
    try {
      _clickSample = clickSample;
      _autoStartOnInit = true;
      _explicitlyStopped = false;
      _setPlaylistState(bgmList, initialBgmIndex);

      await _loadPrefs(fallback: initPrefs);
      if (!_clickSampleDirty && _prefs.clickSampleName != null) {
        final savedSample = _findSample(_prefs.clickSampleName!);
        if (savedSample != null) {
          _clickSample = savedSample;
        }
      }
      if (!_bgmIdDirty && _prefs.bgmId != null && _bgmList.isNotEmpty) {
        final savedIdx = _bgmList.indexWhere((s) => s.id == _prefs.bgmId);
        if (savedIdx >= 0) {
          _bgmIndex = savedIdx;
          _activeScore = _bgmList[savedIdx];
        }
      }
      await AudioRuntime.instance.ensureInit();
      AudioRuntime.instance
        ..setMusicGain(_prefs.musicVol * BusGain.music)
        ..setSfxGain(_prefs.sfxVol * BusGain.sfx);

      // 仅预热当前点击音效与初始 BGM 实际用到的乐器，其余采样按需加载。
      final initial = _activeScore;
      final needed = <Instrument>{
        _clickSample.instrument,
        ...?initial?.usedInstruments,
      };
      await _bank.ensureInstruments(needed);
      _initialized = true;

      _bgm
        ..enabled = _prefs.musicOn
        ..volume = _prefs.musicVol;
      if (_autoStartOnInit && !_explicitlyStopped && initial != null) {
        _bgm.play(initial, startPaused: _inBackground);
      }
      notifyListeners();
    } catch (_) {
      _initialized = false;
      _initFuture = null;
      rethrow;
    }
  }

  /// 替换 BGM 列表；默认从 [initialIndex] 开始（[autoPlay] 为 true 时自动播放）。
  void setBgmList(
    List<BgmScore> bgmList, {
    int initialIndex = 0,
    bool autoPlay = true,
  }) {
    _autoStartOnInit = autoPlay;
    _setPlaylistState(bgmList, initialIndex);
    final target = _activeScore;
    if (target == null) {
      _explicitlyStopped = true;
      _bgm.stop();
    } else if (autoPlay) {
      _explicitlyStopped = false;
      _bgm
        ..enabled = _prefs.musicOn
        ..volume = _prefs.musicVol
        ..play(target, startPaused: _inBackground);
    } else {
      _explicitlyStopped = true;
    }
    notifyListeners();
  }

  /// 按索引切换到 [bgmList] 中的某首 BGM。
  void switchBgm(int index, {bool forceRestart = false}) {
    if (_bgmList.isEmpty) {
      throw StateError('bgmList is empty');
    }
    RangeError.checkValidIndex(index, _bgmList, 'index');
    _autoStartOnInit = true;
    _explicitlyStopped = false;
    _bgmIndex = index;
    final target = _bgmList[index];
    _activeScore = target;
    _bgmIdDirty = true;
    _prefs = _prefs.copyWith(bgmId: target.id);
    _schedulePersist(_prefs);
    _bgm
      ..enabled = _prefs.musicOn
      ..volume = _prefs.musicVol
      ..play(target, forceRestart: forceRestart, startPaused: _inBackground);
    notifyListeners();
  }

  /// 按曲谱 `id` 切换 [bgmList] 中的 BGM；未找到返回 `false`。
  bool switchBgmById(String id, {bool forceRestart = false}) {
    final index = _bgmList.indexWhere((s) => s.id == id);
    if (index < 0) return false;
    switchBgm(index, forceRestart: forceRestart);
    return true;
  }

  /// 切换到下一首 BGM（循环列表）。
  void nextBgm() {
    if (_bgmList.isEmpty) return;
    final next = _bgmIndex < 0 ? 0 : (_bgmIndex + 1) % _bgmList.length;
    switchBgm(next);
  }

  /// 切换到上一首 BGM（循环列表）。
  void prevBgm() {
    if (_bgmList.isEmpty) return;
    final prev = _bgmIndex < 0
        ? 0
        : (_bgmIndex - 1 + _bgmList.length) % _bgmList.length;
    switchBgm(prev);
  }

  /// 直接播放一首自定义 [BgmScore]（不要求在 [bgmList] 中）。
  void playBgm(BgmScore score, {bool forceRestart = false}) {
    _autoStartOnInit = true;
    _explicitlyStopped = false;
    _bgmIndex = _bgmList.indexWhere((s) => s.id == score.id);
    _activeScore = score;
    _bgmIdDirty = true;
    _prefs = _prefs.copyWith(bgmId: score.id);
    _schedulePersist(_prefs);
    _bgm
      ..enabled = _prefs.musicOn
      ..volume = _prefs.musicVol
      ..play(score, forceRestart: forceRestart, startPaused: _inBackground);
    notifyListeners();
  }

  /// 停止当前 BGM。
  void stopBgm({Duration fadeOut = Duration.zero}) {
    _autoStartOnInit = false;
    _explicitlyStopped = true;
    _bgm.stop(fadeOut: fadeOut);
  }

  /// 随时切换全局点击音效（[preview] 为 true 时立即试听一次）。
  void setClickSample(AudioSample sample, {bool preview = false}) {
    final changed = _clickSample != sample;
    if (!changed && !preview) return;
    _clickSample = sample;
    if (changed) {
      _clickSampleDirty = true;
      _prefs = _prefs.copyWith(clickSampleName: sample.name);
      _schedulePersist(_prefs);
    }
    notifyListeners();
    if (preview) {
      playSfx(sample, throttle: Duration.zero);
    } else if (isInitialized && !_bank.isInstrumentReady(sample.instrument)) {
      unawaited(_bank.ensureInstrument(sample.instrument));
    }
  }

  /// 随时播放任意 [AudioSample] 音效（可用于开发期试听或游戏内特定音效）。
  bool playSfx(
    AudioSample sample, {
    double gain = SfxEngine.defaultGain,
    Duration hold = SfxEngine.defaultHold,
    Duration throttle = SfxEngine.defaultThrottle,
  }) {
    if (!_prefs.sfxOn) return false;
    if (isInitialized && !_bank.isInstrumentReady(sample.instrument)) {
      unawaited(
        _playSfxAfterLoad(sample, gain: gain, hold: hold, throttle: throttle),
      );
      return false;
    }
    return _sfx.play(sample, gain: gain, hold: hold, throttle: throttle);
  }

  Future<void> _playSfxAfterLoad(
    AudioSample sample, {
    required double gain,
    required Duration hold,
    required Duration throttle,
  }) async {
    await _bank.ensureInstrument(sample.instrument);
    if (!isInitialized || !_prefs.sfxOn) return;
    _sfx.play(sample, gain: gain, hold: hold, throttle: throttle);
  }

  /// 抑制紧接着的一次全局点击音（例如弹窗内试听其它音效时避免叠音）。
  void suppressNextTapClick() {
    _suppressNextTapClick = true;
  }

  /// 手动触发一次当前全局点击音效。
  bool playClick() {
    if (_suppressNextTapClick) {
      _suppressNextTapClick = false;
      return false;
    }
    return playSfx(_clickSample);
  }

  /// 音乐开关（立刻生效并保存）。
  void setMusicOn(bool on) {
    _musicOnDirty = true;
    _applyPrefs(_prefs.copyWith(musicOn: on));
  }

  /// 音效开关（立刻生效并保存）。
  void setSfxOn(bool on) {
    _sfxOnDirty = true;
    _applyPrefs(_prefs.copyWith(sfxOn: on));
  }

  /// 音乐音量 0~1（立刻生效并保存）。
  void setMusicVol(double volume) {
    _musicVolDirty = true;
    _applyPrefs(_prefs.copyWith(musicVol: volume));
  }

  /// 音效音量 0~1（立刻生效并保存）。
  void setSfxVol(double volume) {
    _sfxVolDirty = true;
    _applyPrefs(_prefs.copyWith(sfxVol: volume));
  }

  /// 释放音频资源与定时器（可用于退出或测试重置）。
  Future<void> shutdown() async {
    _persistTimer?.cancel();
    _persistTimer = null;
    _initFuture = null;
    _initialized = false;
    _autoStartOnInit = true;
    _explicitlyStopped = false;
    _inBackground = false;
    _musicOnDirty = false;
    _sfxOnDirty = false;
    _musicVolDirty = false;
    _sfxVolDirty = false;
    _bgmIdDirty = false;
    _clickSampleDirty = false;
    _suppressNextTapClick = false;
    _bgmList = const [];
    _bgmIndex = -1;
    _activeScore = null;
    _bgm.dispose();
    await _bank.dispose();
    await AudioRuntime.instance.dispose();
  }

  void _setPlaylistState(List<BgmScore> bgmList, int initialIndex) {
    _bgmList = List.unmodifiable(bgmList);
    if (_bgmList.isEmpty) {
      _bgmIndex = -1;
      _activeScore = null;
    } else {
      _bgmIndex = initialIndex.clamp(0, _bgmList.length - 1);
      _activeScore = _bgmList[_bgmIndex];
    }
  }

  Future<void> _loadPrefs({required AudioPrefs fallback}) async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_prefsKey);
    var loaded = fallback;
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          loaded = AudioPrefs.fromJson(
            Map<String, Object?>.from(decoded),
            fallback: fallback,
          );
        }
      } catch (_) {
        loaded = fallback;
      }
    }
    final anyDirty = _musicOnDirty ||
        _sfxOnDirty ||
        _musicVolDirty ||
        _sfxVolDirty ||
        _bgmIdDirty ||
        _clickSampleDirty;
    final merged = AudioPrefs(
      musicOn: _musicOnDirty ? _prefs.musicOn : loaded.musicOn,
      sfxOn: _sfxOnDirty ? _prefs.sfxOn : loaded.sfxOn,
      musicVol: _musicVolDirty ? _prefs.musicVol : loaded.musicVol,
      sfxVol: _sfxVolDirty ? _prefs.sfxVol : loaded.sfxVol,
      bgmId: _bgmIdDirty ? _prefs.bgmId : loaded.bgmId,
      clickSampleName:
          _clickSampleDirty ? _prefs.clickSampleName : loaded.clickSampleName,
    );
    _applyPrefs(merged, persist: anyDirty);
  }

  static AudioSample? _findSample(String name) {
    for (final s in AudioSample.values) {
      if (s.name == name) return s;
    }
    return null;
  }

  void _applyPrefs(AudioPrefs prefs, {bool persist = true}) {
    final wasMusicOn = _prefs.musicOn;
    _prefs = prefs.clamped();
    _sfx
      ..enabled = _prefs.sfxOn
      ..volume = _prefs.sfxVol;
    _bgm
      ..enabled = _prefs.musicOn
      ..volume = _prefs.musicVol;

    if (AudioRuntime.instance.isReady) {
      if (!_bgm.isFadingOut) {
        AudioRuntime.instance.setMusicGain(_prefs.musicVol * BusGain.music);
      }
      AudioRuntime.instance.setSfxGain(
        _prefs.sfxOn ? _prefs.sfxVol * BusGain.sfx : 0,
      );
    }

    if (_prefs.musicOn) {
      if (!wasMusicOn && _bgm.isFadingOut) {
        if (_inBackground) {
          _bgm.pause();
        } else {
          _bgm.abortFadeOut();
        }
      } else if (!_explicitlyStopped &&
          !_inBackground &&
          !_bgm.isPlaying &&
          !_bgm.isPaused &&
          !_bgm.isFadingOut &&
          _bgm.hasScore &&
          isInitialized) {
        _bgm
          ..enabled = true
          ..volume = _prefs.musicVol
          ..play(_bgm.score);
      }
    } else if (_bgm.isPlaying || _bgm.isPaused || _bgm.isFadingOut) {
      _bgm.stop();
    }

    notifyListeners();
    if (persist) _schedulePersist(_prefs);
  }

  void _pauseBgm() {
    _inBackground = true;
    _bgm.pause();
  }

  void _resumeBgm() {
    _inBackground = false;
    if (!_prefs.musicOn || _explicitlyStopped || !isInitialized) return;
    if (_bgm.isPaused) {
      _bgm.resume();
    } else if (!_bgm.isPlaying && !_bgm.isFadingOut && _bgm.hasScore) {
      _bgm
        ..enabled = true
        ..volume = _prefs.musicVol
        ..play(_bgm.score);
    }
  }

  void _schedulePersist(AudioPrefs prefs) {
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(milliseconds: 280), () {
      unawaited(_persistPrefs(prefs));
    });
  }

  Future<void> _persistPrefs(AudioPrefs prefs) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_prefsKey, jsonEncode(prefs.toJson()));
  }
}
