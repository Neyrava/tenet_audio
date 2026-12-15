import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tenet_audio/tenet_audio.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await TenetAudio.instance.shutdown();
    TenetAudio.instance
      ..setSfxOn(false)
      ..setMusicOn(false);
  });

  testWidgets('tap within slop does not throw', (tester) async {
    await tester.pumpWidget(
      const TenetAudioHost(child: SizedBox(width: 200, height: 200)),
    );

    final center = tester.getCenter(find.byType(SizedBox));
    final gesture = await tester.startGesture(center);
    await gesture.up();
    await tester.pump();
  });

  testWidgets('drag beyond slop does not throw', (tester) async {
    await tester.pumpWidget(
      const TenetAudioHost(
        clickDragSlop: 12,
        child: SizedBox(width: 200, height: 200),
      ),
    );

    final center = tester.getCenter(find.byType(SizedBox));
    final gesture = await tester.startGesture(center);
    await gesture.moveBy(const Offset(40, 0));
    await gesture.up();
    await tester.pump();
  });

  testWidgets('playClickOnTap false skips Listener and cleans up on update', (
    tester,
  ) async {
    await tester.pumpWidget(
      const TenetAudioHost(
        playClickOnTap: true,
        child: SizedBox(width: 200, height: 200),
      ),
    );
    expect(find.byType(Listener), findsOneWidget);

    await tester.pumpWidget(
      const TenetAudioHost(
        playClickOnTap: false,
        child: SizedBox(width: 200, height: 200),
      ),
    );
    expect(find.byType(Listener), findsNothing);
  });
}
