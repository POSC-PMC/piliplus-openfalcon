import 'dart:ui' show FontFeature;

import 'package:flutter/widgets.dart';

/// Uses Flutter's text layout instead of an infinitely wide native paragraph.
/// Some embedded font backends report infinite intrinsic widths for that input.
class PlayerTimeDisplay extends StatelessWidget {
  const PlayerTimeDisplay({
    super.key,
    required this.position,
    required this.duration,
    required this.fontSize,
  });

  final String position;
  final String duration;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: fontSize,
      height: 1.4,
      fontFamily: 'Monospace',
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Semantics(
      label: 'position:$position\nduration:$duration',
      excludeSemantics: true,
      child: IntrinsicWidth(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(position, style: style.copyWith(color: const Color(0xFFFFFFFF)),
                maxLines: 1, softWrap: false),
            Text(duration, style: style.copyWith(color: const Color(0xFFD0D0D0)),
                maxLines: 1, softWrap: false),
          ],
        ),
      ),
    );
  }
}
