import 'package:flutter_test/flutter_test.dart';
import 'package:tenet_audio/src/core/pitch.dart';
import 'package:tenet_audio/tenet_audio.dart';

void main() {
  group('pitch helpers', () {
    test('noteToMidi / midiToNote round-trip naturals, accidentals, and negatives', () {
      expect(noteToMidi('C4'), 60);
      expect(midiToNote(60), 'C4');
      expect(noteToMidi('A4'), 69);
      expect(noteToMidi('F#5'), 78);
      expect(noteToMidi('Bb3'), 58);
      expect(midiToNote(-1), 'B-2');
      expect(noteToMidi('B-2'), -1);
    });

    test('noteToMidi throws FormatException on invalid pitch', () {
      expect(() => noteToMidi(''), throwsFormatException);
      expect(() => noteToMidi('c4'), throwsFormatException);
      expect(() => noteToMidi('H4'), throwsFormatException);
    });

    test('SampleIndex resolves nearest sample and octave-shifts range', () {
      final index = SampleIndex(const ['C3', 'D3', 'E3', 'F3', 'G3', 'A3', 'B3', 'C4']);
      expect(index.resolve('A2').sampleKey, 'A3');
      expect(index.resolve('A2').scale, closeTo(1.0, 1e-6));
      expect(index.resolve('C7').sampleKey, 'C4');
      expect(index.resolve('E3').sampleKey, 'E3');
      expect(index.resolve('C#3').scale, greaterThan(1.0));
    });

    test('fitNoteToSampleRange octave-shifts into bank', () {
      const keys = ['C3', 'D3', 'E3', 'F3', 'G3', 'A3', 'B3', 'C4'];
      expect(fitNoteToSampleRange('A2', keys), 'A3');
      expect(fitNoteToSampleRange('C7', keys), 'C4');
      expect(fitNoteToSampleRange('E3', keys), 'E3');
    });

    test('transportBeats and noteBeats parse Tone tokens', () {
      expect(transportBeats('1:2:0'), 6);
      expect(transportBeats('0:0:2'), 0.5);
      expect(noteBeats('4n'), 1);
      expect(noteBeats('2n.'), 3);
    });
  });

  group('BgmScore', () {
    test('sorts notes and merges instrument overrides', () {
      final score = BgmScore(
        id: 't',
        title: 'T',
        bpm: 120,
        loopBars: 2,
        instruments: const {ScoreLayer.melody: Instrument.pipa},
        notes: [
          N.melody('0:2:0', 'C5', '4n'),
          N.melody('0:0:0', 'E5', '4n'),
          N.drone('0:0:0', 'A2', 0.3),
        ],
      );

      expect(score.notes.first.note, 'E5');
      expect(score.instrumentFor(ScoreLayer.melody), Instrument.pipa);
      expect(score.instrumentFor(ScoreLayer.drone), Instrument.zheng);
      expect(score.usedInstruments, {Instrument.pipa, Instrument.zheng});
      expect(score.loopEndBeats, 8);
    });

    test('rejects non-positive bpm or loopBars', () {
      expect(
        () => BgmScore(id: 'a', title: 'A', bpm: 0, loopBars: 1, notes: const []),
        throwsArgumentError,
      );
      expect(
        () => BgmScore(id: 'a', title: 'A', bpm: 120, loopBars: 0, notes: const []),
        throwsArgumentError,
      );
    });

    test('applyPhraseDur reshapes lyr / stc', () {
      expect(applyPhraseDur('2n', PhraseMark.lyr), '2n.');
      expect(applyPhraseDur('2n', PhraseMark.stc), '4n');
      expect(applyPhraseDur('4n', null), '4n');
    });
  });

  group('AudioSample', () {
    test('covers all 67 shipped samples across 6 instruments', () {
      expect(AudioSample.values.length, 67);
      expect(AudioSample.forInstrument(Instrument.wood).length, 2);
      expect(AudioSample.forInstrument(Instrument.drum).length, 3);
      expect(AudioSample.forInstrument(Instrument.chime).length, 3);
      expect(AudioSample.forInstrument(Instrument.pipa).length, 15);
      expect(AudioSample.forInstrument(Instrument.zheng).length, 22);
      expect(AudioSample.forInstrument(Instrument.piano).length, 22);
    });
  });
}
