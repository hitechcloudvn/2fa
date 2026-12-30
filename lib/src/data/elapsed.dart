import 'package:flutter/foundation.dart';

/// Đo thời gian đã qua cho việc tự khoá.
///
/// Đồng hồ hệ thống tính cả lúc máy ngủ nhưng người cầm máy chỉnh lùi được; bộ đếm của tiến trình thì
/// ngược lại. Dùng cả hai: đồng hồ mà chạy chậm hơn bộ đếm thì chắc chắn đã bị chỉnh, coi như hết giờ.
class Elapsed {
  Elapsed([DateTime Function()? now]) : _now = now ?? clock {
    _start = _now();
  }

  /// Đồng hồ dùng khi không truyền gì, để kiểm thử chỉnh được.
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  final DateTime Function() _now;
  late final DateTime _start;
  final _counter = Stopwatch()..start();

  Duration get value {
    final wall = _now().difference(_start);
    return wall < _counter.elapsed - const Duration(seconds: 2) ? const Duration(days: 365) : wall;
  }
}
