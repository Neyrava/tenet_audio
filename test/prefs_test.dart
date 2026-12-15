import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tenet_audio/tenet_audio.dart';

BgmScore _score(String id, {double bpm = 120}) => BgmScore(
      id: id,
      title: id,
      bpm: bpm,
      loopBars: 2,
      notes: [N.melody('0:0:0', 'C5', '4n')],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await TenetAudio.instance.shutdown();
  });

  test('AudioPrefs defaults enable music and sfx', () {
    const prefs = AudioPrefs();
    expect(prefs.musicOn, isTrue);
    expect(prefs.sfxOn, isTrue);
    expect(prefs.musicVol, 0.5);
    expect(prefs.sfxVol, 1.0);
  });

  test('AudioPrefs round-trips through JSON and clamps out-of-range values', () {
    const original = AudioPrefs(
      musicOn: false,
      sfxOn: true,
      musicVol: 0.25,
      sfxVol: 0.8,
    );
    expect(AudioPrefs.fromJson(original.toJson()), original);

    final clamped = AudioPrefs.fromJson({
      'musicVol': 3.5,
      'sfxVol': -0.4,
    });
    expect(clamped.musicVol, 1.0);
    expect(clamped.sfxVol, 0.0);
  });

  test('setters clamp volume, notify listeners, and persist', () async {
    var notifications = 0;
    void listener() => notifications++;

    final audio = TenetAudio.instance..addListener(listener);
    addTearDown(() => audio.removeListener(listener));

    audio
      ..setMusicOn(false)
      ..setSfxOn(false)
      ..setMusicVol(2)
      ..setSfxVol(-1);

    expect(notifications, 4);
    expect(audio.prefs.musicOn, isFalse);
    expect(audio.prefs.sfxOn, isFalse);
    expect(audio.prefs.musicVol, 1.0);
    expect(audio.prefs.sfxVol, 0.0);

    await Future<void>.delayed(const Duration(milliseconds: 350));
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString('tenet_audio.prefs_v1');
    expect(raw, isNotNull);

    final saved = AudioPrefs.fromJson(
      Map<String, Object?>.from(jsonDecode(raw!) as Map),
    );
    expect(saved.musicOn, isFalse);
    expect(saved.sfxOn, isFalse);
    expect(saved.musicVol, 1.0);
    expect(saved.sfxVol, 0.0);
  });

  test('setClickSample switches click sample and notifies listeners', () {
    final audio = TenetAudio.instance;
    var notified = false;
    void listener() => notified = true;
    audio.addListener(listener);
    addTearDown(() => audio.removeListener(listener));

    audio.setClickSample(AudioSample.chimeG5);
    expect(audio.clickSample, AudioSample.chimeG5);
    expect(notified, isTrue);
  });

  test('playlist switching updates currentBgm and index', () {
    final audio = TenetAudio.instance..setMusicOn(false);
    final s1 = _score('theme');
    final s2 = _score('battle');
    final s3 = _score('boss');

    audio.setBgmList([s1, s2, s3], initialIndex: 1, autoPlay: false);
    expect(audio.bgmList.length, 3);
    expect(audio.currentBgmIndex, 1);
    expect(audio.currentBgm?.id, 'battle');

    audio.nextBgm();
    expect(audio.currentBgmIndex, 2);
    expect(audio.currentBgm?.id, 'boss');

    audio.nextBgm();
    expect(audio.currentBgmIndex, 0);
    expect(audio.currentBgm?.id, 'theme');

    audio.prevBgm();
    expect(audio.currentBgmIndex, 2);
    expect(audio.currentBgm?.id, 'boss');

    expect(audio.switchBgmById('battle'), isTrue);
    expect(audio.currentBgmIndex, 1);
    expect(audio.switchBgmById('unknown'), isFalse);

    final custom = _score('custom');
    audio.playBgm(custom);
    expect(audio.currentBgmIndex, -1);
    expect(audio.currentBgm?.id, 'custom');
  });
}
