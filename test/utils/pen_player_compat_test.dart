import 'package:PiliPlus/utils/pen_player_compat.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('bounds output texture while retaining aspect ratio and small sources', () {
    expect(penVideoOutputSize(1920, 1080, 960), (width: 960, height: 540));
    expect(penVideoOutputSize(1080, 1920, 960), (width: 540, height: 960));
    expect(penVideoOutputSize(852, 480, 960), (width: 852, height: 480));
    expect(penVideoOutputSize(0, 480, 960), isNull);
    expect(penVideoOutputSize(1920, 1080, double.nan), isNull);
  });

  test('automatic fit budgets physical pixels in both orientations', () {
    expect(penVideoOutputSize(852, 480, 960, fitWidth: 960, fitHeight: 266),
        (width: 472, height: 266));
    expect(penVideoOutputSize(852, 480, 960, fitWidth: 266, fitHeight: 960),
        (width: 266, height: 150));
    expect(penVideoOutputSize(1080, 1920, 960, fitWidth: 266, fitHeight: 960),
        (width: 266, height: 473));
    expect(penVideoOutputSize(160, 90, 960, fitWidth: 266, fitHeight: 960),
        (width: 160, height: 90));
    expect(penVideoOutputSize(852, 480, 960, fitWidth: 0, fitHeight: 266),
        (width: 852, height: 480));
  });

  test('converts saved lists to a single method supported by bundled mpv', () {
    expect(penHardwareDecoding('rkmpp-copy,auto-safe'), 'rkmpp-copy');
    expect(penHardwareDecoding(' auto-safe , rkmpp-copy '), 'rkmpp-copy');
    expect(penHardwareDecoding('rkmpp'), 'rkmpp-copy');
    expect(penHardwareDecoding(''), 'rkmpp-copy');
    expect(penHardwareDecoding(' , '), 'rkmpp-copy');
  });

  test('preserves an explicit software choice and first-choice ordering', () {
    expect(penHardwareDecoding('no,rkmpp-copy'), 'no');
    expect(penHardwareDecoding('rkmpp-copy,no'), 'rkmpp-copy');
    expect(penHardwareDecoding('other,auto-safe'), 'other');
  });
}
