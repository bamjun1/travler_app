import 'dart:async';

import 'package:app_for_traveler/core/errors/app_error.dart';
import 'package:http/http.dart' show ClientException;

/// 임의의 예외를 [AppError]로 변환하는 매퍼.
///
/// 서비스/저장소 계층은 `try/catch`에서 직접 예외 타입을 판별하는 대신
/// [ErrorMapper.toAppError]를 사용해 오류 모델을 일관되게 유지한다.
abstract final class ErrorMapper {
  /// [error]를 [AppError]로 변환한다.
  ///
  /// 이미 [AppError]라면 스택 트레이스만 보강해 그대로 반환한다.
  static AppError toAppError(Object error, {StackTrace? stackTrace}) {
    if (error is AppError) {
      if (error.stackTrace == null && stackTrace != null) {
        return error.withStackTrace(stackTrace);
      }
      return error;
    }

    if (error is ClientException) {
      return NetworkError(
        message: 'HTTP 클라이언트 오류: ${error.message}',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    if (error is TimeoutException) {
      return NetworkError(
        message: '요청 시간 초과: ${error.message ?? 'unknown'}',
        cause: error,
        stackTrace: stackTrace,
        isTimeout: true,
      );
    }

    if (error is FormatException) {
      return ParsingError(
        message: '형식 오류: ${error.message}',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    if (error is ArgumentError) {
      return ValidationError(
        message: '잘못된 인자: ${error.message ?? error.toString()}',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    if (error is StateError) {
      return UnknownError(
        message: '잘못된 상태: ${error.message}',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    final String typeName = error.runtimeType.toString();
    final String rawMessage = error.toString();
    if (typeName.contains('SocketException') ||
        typeName.contains('HandshakeException') ||
        rawMessage.contains('Failed host lookup')) {
      return NetworkError(
        message: '네트워크 오류: $rawMessage',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    return UnknownError(
      message: rawMessage,
      cause: error,
      stackTrace: stackTrace,
    );
  }
}
