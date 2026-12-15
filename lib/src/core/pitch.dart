import 'dart:math' as math;

const _noteNames = [
  'C',
  'C#',
  'D',
  'D#',
  'E',
  'F',
  'F#',
  'G',
  'G#',
  'A',
  'A#',
  'B',
];

final _notePattern = RegExp(r'^([A-G])([#b]?)(-?\d+)$');
final _durPrefixPattern = RegExp(r'^\d+');

/// Parse scientific pitch (`C4`, `F#5`, `Bb3`) → MIDI number.
///
/// Throws [FormatException] if [note] is not a valid scientific pitch.
int noteToMidi(String note) {
  final match = _notePattern.firstMatch(note.trim());
  if (match == null) {
    throw FormatException('Invalid scientific pitch: "$note"');
  }
  const semis = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11};
  final letter = match.group(1)!;
  final accidental = match.group(2)!;
  final octave = int.parse(match.group(3)!);
  var semi = semis[letter]!;
  if (accidental == '#') semi += 1;
  if (accidental == 'b') semi -= 1;
  return (octave + 1) * 12 + semi;
}

/// MIDI number → scientific pitch (`C4`, `C#4`, …).
String midiToNote(int midi) {
  final octave = (midi / 12).floor() - 1;
  return '${_noteNames[midi % 12]}$octave';
}

/// Pre-indexed sample range for fast nearest-key lookup without repeated regex parsing.
final class SampleIndex {
  factory SampleIndex(List<String> keys) => SampleIndex._(_buildEntries(keys));

  SampleIndex._(this.entries);

  final List<({String key, int midi})> entries;
  int get minMidi => entries.first.midi;
  int get maxMidi => entries.last.midi;

  static List<({String key, int midi})> _buildEntries(List<String> keys) {
    if (keys.isEmpty) {
      throw ArgumentError.value(keys, 'keys', 'Sample key list cannot be empty');
    }
    final list = [
      for (final k in keys) (key: k, midi: noteToMidi(k)),
    ]..sort((a, b) => a.midi.compareTo(b.midi));
    return List.unmodifiable(list);
  }

  /// Fit [note] by octaves into `[minMidi, maxMidi]` and return nearest sample + rate.
  ({String sampleKey, double scale}) resolve(String note) {
    var target = noteToMidi(note);
    while (target < minMidi) {
      target += 12;
    }
    while (target > maxMidi) {
      target -= 12;
    }
    target = target.clamp(minMidi, maxMidi);

    var best = entries.first;
    var bestDist = (best.midi - target).abs();
    for (final entry in entries.skip(1)) {
      final dist = (entry.midi - target).abs();
      if (dist < bestDist) {
        best = entry;
        bestDist = dist;
      }
      if (dist == 0) break;
    }

    final delta = target - best.midi;
    final scale = math.pow(2, delta / 12).toDouble().clamp(0.5, 2.0);
    return (sampleKey: best.key, scale: scale);
  }
}

/// Octave-shift [note] into the MIDI span of [available] sample keys.
String fitNoteToSampleRange(String note, List<String> available) {
  if (available.isEmpty) return note;
  var minM = noteToMidi(available.first);
  var maxM = minM;
  for (final n in available.skip(1)) {
    final m = noteToMidi(n);
    if (m < minM) minM = m;
    if (m > maxM) maxM = m;
  }
  var m = noteToMidi(note);
  while (m < minM) {
    m += 12;
  }
  while (m > maxM) {
    m -= 12;
  }
  m = m.clamp(minM, maxM);
  return midiToNote(m);
}

/// Playback-rate multiplier that pitch-shifts [fromNote] toward [toNote].
double pitchRate(String fromNote, String toNote) {
  final delta = noteToMidi(toNote) - noteToMidi(fromNote);
  return math.pow(2, delta / 12).toDouble();
}

/// Scientific pitch → Hz (A4 = 440).
double noteToFreq(String note) {
  return 440.0 * math.pow(2, (noteToMidi(note) - 69) / 12).toDouble();
}

/// dB → linear amplitude.
double dbToGain(double db) => math.pow(10, db / 20).toDouble();

/// Pick the nearest sample key for [target] from [available] note names.
String nearestSample(String target, List<String> available) {
  final t = noteToMidi(target);
  var best = available.first;
  var bestDist = (noteToMidi(best) - t).abs();
  for (final n in available.skip(1)) {
    final d = (noteToMidi(n) - t).abs();
    if (d < bestDist) {
      best = n;
      bestDist = d;
    }
  }
  return best;
}

/// Tone.js duration token → beat count (`4n` = 1 beat, `2n.` = 3, …).
double noteBeats(String dur) {
  final value = int.tryParse(_durPrefixPattern.stringMatch(dur) ?? '');
  if (value == null || value <= 0) return 1;
  return (4 / value) * (dur.endsWith('.') ? 1.5 : 1);
}

/// Transport time `bars:beats:sixteenths` → absolute beats from loop start.
double transportBeats(String time) {
  final parts = time.split(':');
  final bars = int.tryParse(parts.elementAtOrNull(0) ?? '0') ?? 0;
  final beats = int.tryParse(parts.elementAtOrNull(1) ?? '0') ?? 0;
  final sixteenths = int.tryParse(parts.elementAtOrNull(2) ?? '0') ?? 0;
  return bars * 4 + beats + sixteenths / 4.0;
}
