import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../lib/plugin/pl_player/widgets/player_time_display.dart';

void main() {
  testWidgets('time display keeps finite layout on pen sizes and time updates', (tester) async {
    for (final width in [266.0, 960.0]) {
      for (final scale in [1.0, 1.5]) {
        for (final time in ['00:00', '09:59', '10:00', '1:00:00', '']) {
          await tester.pumpWidget(Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Center(child: SizedBox(width: width, child: Row(children: [
                PlayerTimeDisplay(position: time, duration: '1:30:00', fontSize: 12),
              ]))),
            ),
          ));
          expect(tester.takeException(), isNull);
          final size = tester.getSize(find.byType(PlayerTimeDisplay));
          expect(size.width.isFinite && size.width > 0, isTrue);
          expect(size.height.isFinite && size.height > 0, isTrue);
          expect(size.width, lessThan(width));
        }
      }
    }
  });
}
