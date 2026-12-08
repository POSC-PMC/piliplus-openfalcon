/// The pen's bundled libmpv 0.35 accepts one hwdec method, not a priority list.
/// Its verified MPP path copies decoded frames into the libmpv GL renderer.
String penHardwareDecoding(String configured) {
  final method = configured
      .split(',')
      .map((s) => s.trim())
      .firstWhere(
        (s) => s.isNotEmpty,
        orElse: () => 'rkmpp-copy',
      );
  return switch (method) {
    'auto' ||
    'auto-safe' ||
    'auto-copy' ||
    'auto-copy-safe' ||
    'yes' ||
    'rkmpp' => 'rkmpp-copy',
    _ => method,
  };
}

/// FFmpeg 5.1 HTTP options: retry interrupted responses from their byte offset.
/// A three-second maximum backoff keeps a failed CDN request bounded.
const penStreamLavfOptions =
    'reconnect=1,reconnect_on_network_error=1,'
    'reconnect_on_http_error=5xx,reconnect_delay_max=3';

({int width, int height})? penVideoOutputSize(
  int width, int height, double maxDimension, {double? fitWidth, double? fitHeight}
) {
  if (width <= 0 || height <= 0 || !maxDimension.isFinite || maxDimension <= 0) {
    return null;
  }
  final longest = width > height ? width : height;
  var scale = longest > maxDimension ? maxDimension / longest : 1.0;
  if (fitWidth != null && fitWidth.isFinite && fitWidth > 0 &&
      fitHeight != null && fitHeight.isFinite && fitHeight > 0) {
    if (fitWidth / width < scale) scale = fitWidth / width;
    if (fitHeight / height < scale) scale = fitHeight / height;
  }
  return (width: (width * scale).round().clamp(1, width),
          height: (height * scale).round().clamp(1, height));
}
