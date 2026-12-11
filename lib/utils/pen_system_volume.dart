import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:PiliPlus/utils/device_utils.dart';
import 'package:openfalcon_flutter/openfalcon_flutter.dart';

/// Uses the compositor's native speaker control; opening a player only reads it.
abstract final class PenSystemVolume {
  static int _serial = 0;
  static Future<void> _writes = Future<void>.value();
  static int _pending = 0;
  static bool get isSetting => _pending > 0;

  static Future<Map<String, dynamic>> _request(
    String method,
    Map<String, dynamic> params,
  ) async {
    final path = Platform.environment['DENIAL_SOCKET'] ??
        '${Platform.environment['XDG_RUNTIME_DIR'] ?? '/userdisk/denial/run'}/denial/control.sock';
    final id = ++_serial;
    final socket = await Socket.connect(
      InternetAddress(path, type: InternetAddressType.unix), 0,
      timeout: const Duration(seconds: 2),
    );
    try {
      final response = socket.cast<List<int>>().transform(utf8.decoder)
          .transform(const LineSplitter()).first.timeout(const Duration(seconds: 3));
      socket.writeln(jsonEncode({'version': 1, 'id': id, 'method': method, 'params': params}));
      await socket.flush();
      final data = jsonDecode(await response) as Map<String, dynamic>;
      if (data['version'] != 1 || data['id'] != id || data['ok'] != true) {
        throw const FormatException('Native volume request failed');
      }
      return data['result'] as Map<String, dynamic>;
    } finally {
      socket.destroy();
    }
  }

  static Future<double?> read() async {
    if (DeviceUtils.isOpenFalcon) {
      try {
        return await OpenFalcon.getVolume();
      } catch (_) {
        return null;
      }
    }
    try {
      final data = await _request('audio.get', {});
      final level = data['level'];
      if (level is num && level.isFinite && level >= 0 && level <= 1) {
        return level.toDouble();
      }
    } catch (_) {}
    return null;
  }

  static Future<void> set(double level) {
    if (!level.isFinite) return Future<void>.error(ArgumentError.value(level));
    _pending++;
    final operation = _writes.then((_) async {
      if (DeviceUtils.isOpenFalcon) {
        await OpenFalcon.setVolume(level);
      } else {
        await _request('audio.set', {'percent': (level.clamp(0.0, 1.0) * 100).round()});
      }
    });
    _writes = operation.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return operation.whenComplete(() => _pending--);
  }
}
