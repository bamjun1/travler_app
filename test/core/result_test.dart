import 'dart:async';

import 'package:app_for_traveler/core/core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Result.success', () {
    test('값을 보관하고 성공 상태를 나타낸다', () {
      const Result<int> result = Success<int>(42);

      expect(result.isSuccess, isTrue);
      expect(result.isFailure, isFalse);
      expect(result.dataOrNull, 42);
      expect(result.errorOrNull, isNull);
      expect(result.getOrElse((_) => -1), 42);
      expect(result.getOrThrow(), 42);
      expect(result.toString(), 'Success<int>(42)');
    });

    test('null 값을 성공으로 보관할 수 있다', () {
      final Result<String?> result = Result<String?>.success(null);

      expect(result.isSuccess, isTrue);
      expect(result.dataOrNull, isNull);
      expect(result.errorOrNull, isNull);
    });
  });

  group('Result.failure', () {
    const AppError error = NetworkError(message: '연결 실패');

    test('오류를 보관하고 실패 상태를 나타낸다', () {
      const Result<int> result = Failure<int>(error);

      expect(result.isFailure, isTrue);
      expect(result.isSuccess, isFalse);
      expect(result.dataOrNull, isNull);
      expect(result.errorOrNull, same(error));
      expect(result.getOrElse((AppError e) => e.code.length), 'network_error'.length);
      expect(result.toString(), contains('NetworkError'));
    });

    test('getOrThrow는 보관한 AppError를 던진다', () {
      const Result<int> result = Failure<int>(error);

      expect(result.getOrThrow, throwsA(same(error)));
    });
  });

  group('Result.guard', () {
    test('정상 실행 결과를 Success로 감싼다', () {
      final Result<int> result = Result.guard<int>(() => 1 + 1);

      expect(result.getOrThrow(), 2);
    });

    test('동기 예외를 Failure로 변환한다', () {
      final Result<int> result = Result.guard<int>(
        () => throw const FormatException('잘못된 형식'),
      );

      expect(result.isFailure, isTrue);
      expect(result.errorOrNull, isA<ParsingError>());
      expect(result.errorOrNull!.stackTrace, isNotNull);
    });

    test('TimeoutException을 시간 초과 NetworkError로 변환한다', () {
      final Result<int> result = Result.guard<int>(
        () => throw TimeoutException('timeout'),
      );

      final AppError? error = result.errorOrNull;
      expect(error, isA<NetworkError>());
      expect((error! as NetworkError).isTimeout, isTrue);
      expect(error.code, 'network_timeout');
    });

    test('guardAsync는 비동기 예외를 Failure로 변환한다', () async {
      final Result<int> result = await Result.guardAsync<int>(
        () async => throw StateError('잘못된 상태'),
      );

      expect(result.isFailure, isTrue);
      expect(result.errorOrNull, isA<UnknownError>());
    });

    test('guardAsync는 정상 비동기 결과를 Success로 감싼다', () async {
      final Result<String> result = await Result.guardAsync<String>(
        () async => 'done',
      );

      expect(result.getOrThrow(), 'done');
    });
  });

  group('Result 변환', () {
    const AppError error = ApiError(message: '서버 오류', statusCode: 500);

    test('map은 성공 값을 변환한다', () {
      const Result<int> result = Success<int>(2);
      final Result<String> mapped = result.map((int value) => '값:$value');

      expect(mapped.getOrThrow(), '값:2');
    });

    test('map은 실패를 그대로 전달한다', () {
      const Result<int> result = Failure<int>(error);
      final Result<String> mapped = result.map((int value) => '$value');

      expect(mapped.isFailure, isTrue);
      expect(mapped.errorOrNull, same(error));
    });

    test('map 내부에서 발생한 예외를 Failure로 변환한다', () {
      const Result<String> result = Success<String>('숫자아님');
      final Result<int> mapped = result.map(int.parse);

      expect(mapped.isFailure, isTrue);
      expect(mapped.errorOrNull, isA<ParsingError>());
    });

    test('flatMap은 성공 결과를 이어 붙인다', () {
      const Result<int> result = Success<int>(10);
      final Result<int> chained = result.flatMap(
        (int value) => Result<int>.success(value * 2),
      );

      expect(chained.getOrThrow(), 20);
    });

    test('flatMap은 중간 실패를 전파한다', () {
      const Result<int> result = Success<int>(10);
      final Result<int> chained = result.flatMap(
        (int value) => const Failure<int>(error),
      );

      expect(chained.errorOrNull, same(error));
    });

    test('mapError는 실패 오류만 변환한다', () {
      const Result<int> failure = Failure<int>(error);
      final Result<int> mapped = failure.mapError(
        (AppError e) => ValidationError(message: e.message, field: 'id'),
      );

      expect(mapped.errorOrNull, isA<ValidationError>());
      expect((mapped.errorOrNull! as ValidationError).field, 'id');

      const Result<int> success = Success<int>(1);
      final Result<int> untouched = success.mapError(
        (AppError e) => UnknownError(message: e.message),
      );
      expect(untouched.getOrThrow(), 1);
    });

    test('fold는 상태에 맞는 콜백만 실행한다', () {
      final Result<int> success = Result<int>.success(3);
      final Result<int> failure = Result<int>.failure(error);

      expect(
        success.fold(
          onSuccess: (int value) => 'ok:$value',
          onFailure: (AppError e) => 'fail:${e.code}',
        ),
        'ok:3',
      );
      expect(
        failure.fold(
          onSuccess: (int value) => 'ok:$value',
          onFailure: (AppError e) => 'fail:${e.code}',
        ),
        'fail:api_server_error',
      );
    });
  });
}
