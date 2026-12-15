import '../core/instruments.dart';
import '../core/pitch.dart';

/// Phrase articulation marks (Tone Part shaping).
enum PhraseMark { lyr, stc, rise, fall }

/// Layer → humanize / instrument routing in [BgmEngine].
enum ScoreLayer { intro, melody, pipa, drum, chime, drone }

/// Default [ScoreLayer] → [Instrument] map (zheng / pipa / drum / chime).
abstract final class ScoreLayerInstruments {
  static const Map<ScoreLayer, Instrument> defaults = {
    ScoreLayer.intro: Instrument.zheng,
    ScoreLayer.melody: Instrument.zheng,
    ScoreLayer.pipa: Instrument.pipa,
    ScoreLayer.drum: Instrument.drum,
    ScoreLayer.chime: Instrument.chime,
    ScoreLayer.drone: Instrument.zheng,
  };
}

/// One timed event in a [BgmScore].
final class ScoreNote {
  const ScoreNote({
    required this.beats,
    required this.note,
    required this.dur,
    required this.layer,
    this.mark,
    this.velocity,
    this.prob = 1.0,
  });

  /// Absolute beats from loop start (`bars:beats:sixteenths` → [transportBeats]).
  final double beats;
  final String note;

  /// Tone duration token (`2n`, `4n.`, …).
  final String dur;
  final ScoreLayer layer;
  final PhraseMark? mark;
  final double? velocity;
  final double prob;
}

/// A loopable BGM arrangement (notes + tempo).
final class BgmScore {
  BgmScore({
    required this.id,
    required this.title,
    required this.bpm,
    required this.loopBars,
    required List<ScoreNote> notes,
    Map<ScoreLayer, Instrument>? instruments,
  })  : instruments = Map.unmodifiable({
          ...ScoreLayerInstruments.defaults,
          ...?instruments,
        }),
        notes = List.unmodifiable(
          [...notes]..sort((a, b) => a.beats.compareTo(b.beats)),
        ) {
    if (bpm <= 0 || !bpm.isFinite) {
      throw ArgumentError.value(bpm, 'bpm', 'BPM must be > 0');
    }
    if (loopBars <= 0 || !loopBars.isFinite) {
      throw ArgumentError.value(loopBars, 'loopBars', 'loopBars must be > 0');
    }
  }

  /// Stable key chosen by the game (`'qingXia'`, `'nightCircuit'`, …).
  final String id;
  final String title;
  final double bpm;

  /// Loop length in 4/4 bars.
  final double loopBars;

  final List<ScoreNote> notes;

  /// Per-layer instrument overrides merged onto [ScoreLayerInstruments.defaults].
  final Map<ScoreLayer, Instrument> instruments;

  Instrument instrumentFor(ScoreLayer layer) =>
      instruments[layer] ?? ScoreLayerInstruments.defaults[layer]!;

  /// Distinct instruments referenced by notes in this score.
  Set<Instrument> get usedInstruments => {
        for (final note in notes) instrumentFor(note.layer),
      };

  double get loopEndBeats => loopBars * 4;
  double get beatSec => 60.0 / bpm;

  Duration durationForBeats(double beats) =>
      Duration(microseconds: (beats * beatSec * 1e6).round());
}

/// Tone-style duration rewrite for phrase marks.
String applyPhraseDur(String dur, PhraseMark? mark) {
  if (mark == PhraseMark.lyr) {
    if (dur == '2n') return '2n.';
    if (dur == '1n') return '1n.';
    return dur;
  }
  if (mark == PhraseMark.stc) {
    if (dur == '2n') return '4n';
    if (dur == '4n') return '8n';
    if (dur == '1n') return '2n';
    return dur;
  }
  return dur;
}

/// Helpers for writing scores with Tone transport times.
abstract final class N {
  static ScoreNote at(
    String time,
    String note,
    String dur,
    ScoreLayer layer, {
    PhraseMark? mark,
    double? velocity,
    double prob = 1.0,
  }) =>
      ScoreNote(
        beats: transportBeats(time),
        note: note,
        dur: dur,
        layer: layer,
        mark: mark,
        velocity: velocity,
        prob: prob,
      );

  static ScoreNote melody(
    String time,
    String note,
    String dur, [
    PhraseMark? mark,
  ]) =>
      at(time, note, dur, ScoreLayer.melody, mark: mark);

  static ScoreNote intro(String time, String note, String dur) =>
      at(time, note, dur, ScoreLayer.intro);

  static ScoreNote pipa(String time, String note, String dur) =>
      at(time, note, dur, ScoreLayer.pipa);

  static ScoreNote drum(String time, String note, double vel) =>
      at(time, note, '2n', ScoreLayer.drum, velocity: vel);

  static ScoreNote drone(String time, String note, double vel) =>
      at(time, note, '2n', ScoreLayer.drone, velocity: vel);

  static ScoreNote chime(
    String time, {
    String note = 'C6',
    double prob = 0.45,
  }) =>
      at(time, note, '4n', ScoreLayer.chime, velocity: 0.16, prob: prob);
}
