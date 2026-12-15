import 'pitch.dart';

/// Sample directories under `assets/audio/`.
enum Instrument { zheng, pipa, wood, drum, chime, piano }

/// Every shipped mp3 under `assets/audio/` — pick one in [TenetAudio.init].
///
/// ```dart
/// await TenetAudio.instance.init(
///   bgm: myScore,
///   clickSample: AudioSample.woodC5,
///   musicOn: true,
///   sfxOn: true,
///   musicVol: 0.5,
///   sfxVol: 1.0,
/// );
/// ```
enum AudioSample {
  // wood
  woodC5(Instrument.wood, 'C5'),
  woodF5(Instrument.wood, 'F5'),

  // drum
  drumC2(Instrument.drum, 'C2'),
  drumG2(Instrument.drum, 'G2'),
  drumC3(Instrument.drum, 'C3'),

  // chime
  chimeC5(Instrument.chime, 'C5'),
  chimeG5(Instrument.chime, 'G5'),
  chimeC6(Instrument.chime, 'C6'),

  // pipa
  pipaC4(Instrument.pipa, 'C4'),
  pipaD4(Instrument.pipa, 'D4'),
  pipaE4(Instrument.pipa, 'E4'),
  pipaF4(Instrument.pipa, 'F4'),
  pipaG4(Instrument.pipa, 'G4'),
  pipaA4(Instrument.pipa, 'A4'),
  pipaB4(Instrument.pipa, 'B4'),
  pipaC5(Instrument.pipa, 'C5'),
  pipaD5(Instrument.pipa, 'D5'),
  pipaE5(Instrument.pipa, 'E5'),
  pipaF5(Instrument.pipa, 'F5'),
  pipaG5(Instrument.pipa, 'G5'),
  pipaA5(Instrument.pipa, 'A5'),
  pipaB5(Instrument.pipa, 'B5'),
  pipaC6(Instrument.pipa, 'C6'),

  // zheng
  zhengC3(Instrument.zheng, 'C3'),
  zhengD3(Instrument.zheng, 'D3'),
  zhengE3(Instrument.zheng, 'E3'),
  zhengF3(Instrument.zheng, 'F3'),
  zhengG3(Instrument.zheng, 'G3'),
  zhengA3(Instrument.zheng, 'A3'),
  zhengB3(Instrument.zheng, 'B3'),
  zhengC4(Instrument.zheng, 'C4'),
  zhengD4(Instrument.zheng, 'D4'),
  zhengE4(Instrument.zheng, 'E4'),
  zhengF4(Instrument.zheng, 'F4'),
  zhengG4(Instrument.zheng, 'G4'),
  zhengA4(Instrument.zheng, 'A4'),
  zhengB4(Instrument.zheng, 'B4'),
  zhengC5(Instrument.zheng, 'C5'),
  zhengD5(Instrument.zheng, 'D5'),
  zhengE5(Instrument.zheng, 'E5'),
  zhengF5(Instrument.zheng, 'F5'),
  zhengG5(Instrument.zheng, 'G5'),
  zhengA5(Instrument.zheng, 'A5'),
  zhengB5(Instrument.zheng, 'B5'),
  zhengC6(Instrument.zheng, 'C6'),

  // piano
  pianoC3(Instrument.piano, 'C3'),
  pianoD3(Instrument.piano, 'D3'),
  pianoE3(Instrument.piano, 'E3'),
  pianoF3(Instrument.piano, 'F3'),
  pianoG3(Instrument.piano, 'G3'),
  pianoA3(Instrument.piano, 'A3'),
  pianoB3(Instrument.piano, 'B3'),
  pianoC4(Instrument.piano, 'C4'),
  pianoD4(Instrument.piano, 'D4'),
  pianoE4(Instrument.piano, 'E4'),
  pianoF4(Instrument.piano, 'F4'),
  pianoG4(Instrument.piano, 'G4'),
  pianoA4(Instrument.piano, 'A4'),
  pianoB4(Instrument.piano, 'B4'),
  pianoC5(Instrument.piano, 'C5'),
  pianoD5(Instrument.piano, 'D5'),
  pianoE5(Instrument.piano, 'E5'),
  pianoF5(Instrument.piano, 'F5'),
  pianoG5(Instrument.piano, 'G5'),
  pianoA5(Instrument.piano, 'A5'),
  pianoB5(Instrument.piano, 'B5'),
  pianoC6(Instrument.piano, 'C6');

  const AudioSample(this.instrument, this.note);

  final Instrument instrument;
  final String note;

  String get assetPath => InstrumentSamples.assetPath(instrument, note);

  /// Samples shipped for one instrument (order matches asset folders).
  static List<AudioSample> forInstrument(Instrument instrument) =>
      values.where((s) => s.instrument == instrument).toList(growable: false);
}

/// Sample keys shipped per instrument — derived from [AudioSample].
abstract final class InstrumentSamples {
  static final Map<Instrument, List<String>> keys = {
    for (final instrument in Instrument.values)
      instrument: [
        for (final sample in AudioSample.forInstrument(instrument)) sample.note,
      ],
  };

  static String assetPath(Instrument instrument, String sampleKey) =>
      'packages/tenet_audio/assets/audio/${instrument.name}/$sampleKey.mp3';
}

/// Tone.js Sampler / Synth volumes (dB → linear).
abstract final class InstrumentGain {
  static final zheng = dbToGain(-2);
  static final pipa = dbToGain(-8);
  static final wood = dbToGain(-10);
  static final drum = dbToGain(-16);
  static final chime = dbToGain(-12);
  static final piano = dbToGain(-6);
  static final bass = dbToGain(-22);

  static double forInstrument(Instrument instrument) => switch (instrument) {
    Instrument.zheng => zheng,
    Instrument.pipa => pipa,
    Instrument.wood => wood,
    Instrument.drum => drum,
    Instrument.chime => chime,
    Instrument.piano => piano,
  };
}

/// Bus master multipliers matching Tone `musicBus` / `sfxBus`.
abstract final class BusGain {
  static const music = 0.9;
  static const sfx = 0.8;
}
