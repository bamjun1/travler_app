import 'dart:async';

import 'package:app_for_traveler/core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show ClientException;

void main() {
  group('ErrorMapper.toAppError', () {
    test('TimeoutException을 시간 초과 NetworkError로 변환한다', () {
      final AppError error = ErrorMapper.toAppError(
        TimeoutException('slow'),
      );

      expect(error, isA<NetworkError>());
      expect((error as NetworkError).isTimeout, isTrue);
      expect(error.cause, isA<TimeoutException>());
    });

    test('ClientException을 NetworkError로 변환한다', () {
      final AppError error = ErrorMapper.toAppError(
        ClientException('connection closed'),
      );

      expect(error, isA<NetworkError>());
      expect((error as NetworkError).isTimeout, isFalse);
    });

    test('소켓 관련 오류 이름을 NetworkError로 변환한다', () {
      final AppError error = ErrorMapper.toAppError(_FakeSocketException());

      expect(error, isA<NetworkError>());
    });

    test('FormatException을 ParsingError로 변환한다', () {
      final AppError error = ErrorMapper.toAppError(
        const FormatException('Unexpected character'),
      );

      expect(error, isA<ParsingError>());
      expect(error.message, contains('Unexpected character'));
    });

    test('ArgumentError를 ValidationError로 변환한다', () {
      final AppError error = ErrorMapper.toAppError(
        ArgumentError('userId는 비어 있을 수 없습니다'),
      );

      expect(error, isA<ValidationError>());
    });

    test('StateError를 UnknownError로 변환한다', () {
      final AppError error = ErrorMapper.toAppError(StateError('초기화되지 않음'));

      expect(error, isA<UnknownError>());
    });

    test('분류되지 않은 예외는 UnknownError로 변환한다', () {
      final AppError error = ErrorMapper.toAppError(Exception('알 수 없는 실패'));

      expect(error, isA<UnknownError>());
      expect(error.message, contains('알 수 없는 실패'));
    });

    test('이미 AppError면 원본을 유지하고 스택 트레이스만 보강한다', () {
      const AppError original = StorageError(message: '읽기 실패', key: 'currentUserId');
      final StackTrace stackTrace = StackTrace.current;

      final AppError mapped = ErrorMapper.toAppError(original, stackTrace: stackTrace);

      expect(mapped, same(original));
      expect(mapped.stackTrace, same(stackTrace));
    });

    test('stackTrace가 이미 있는 AppError는 그대로 반환한다', () {
      final StackTrace first = StackTrace.current;
      final AppError original = UnknownError(message: 'm', stackTrace: first);

      final AppError mapped = ErrorMapper.toAppError(
        original,
        stackTrace: StackTrace.current,
      );

      expect(mapped, same(original));
      expect(mapped.stackTrace, same(first));
    });

    test('변환 시 전달한 스택 트레이스를 보존한다', () {
      final StackTrace stackTrace = StackTrace.current;

      final AppError mapped = ErrorMapper.toAppError(
        const FormatException('bad'),
        stackTrace: stackTrace,
      );

      expect(mapped.stackTrace, same(stackTrace));
    });
  });
}

/// `dart:io` import 없이 소켓 유사 예외를 재현하기 위한 테스트 더블.
class _FakeSocketException implements Exception {
  @override
  String toString() => 'FakeSocketException: Failed host lookup';
}
