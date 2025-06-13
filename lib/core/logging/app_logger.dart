import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

/// 로그 레벨.
enum LogLevel {
  debug,
  info,
  warning,
  error,
}

/// 태그 기반의 얇은 로깅 파사드.
///
/// `print` 대신 [developer.log]를 사용해 릴리스 빌드에서도 성능 저하 없이
/// DevTools에서 로그를 확인할 수 있다. 디버그 로그는 프로필/릴리스에서 무시된다.
class AppLogger {
  const AppLogger._(this.tag);

  /// 로거 태그(DevTools 필터링에 사용).
  final String tag;

  /// 앱 기본 로거.
  static const AppLogger app = AppLogger._('app');

  /// [name] 태그를 가진 로거를 생성한다.
  static AppLogger forTag(String name) => AppLogger._(name);

  void debug(String message) => _log(LogLevel.debug, message);

  void info(String message) => _log(LogLevel.info, message);

  void warning(String message, [Object? error, StackTrace? stackTrace]) =>
      _log(LogLevel.warning, message, error, stackTrace);

  void error(String message, [Object? error, StackTrace? stackTrace]) =>
      _log(LogLevel.error, message, error, stackTrace);

  void _log(
    LogLevel level,
    String message, [
    Object? error,
    StackTrace? stackTrace,
  ]) {
    if (level == LogLevel.debug && !kDebugMode) {
      return;
    }
    developer.log(
      message,
      name: '$tag/${level.name}',
      level: _levelValue(level),
      error: error,
      stackTrace: stackTrace,
    );
  }

  static int _levelValue(LogLevel level) => switch (level) {
        LogLevel.debug => 500,
        LogLevel.info => 800,
        LogLevel.warning => 900,
        LogLevel.error => 1000,
      };
}
