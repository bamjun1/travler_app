import 'package:app_for_traveler/core/errors/app_error.dart';
import 'package:app_for_traveler/core/errors/error_mapper.dart';

/// 성공/실패를 값으로 표현하는 결과 타입.
///
/// 예외를 던지는 대신 [Result]를 반환하면 호출자는 실패 처리를 강제로
/// 고려하게 되고, 화면/서비스 경계에서 오류 흐름이 명확해진다.
sealed class Result<T> {
  const Result();

  /// 성공 결과 생성.
  factory Result.success(T value) => Success<T>(value);

  /// 실패 결과 생성.
  factory Result.failure(AppError error) => Failure<T>(error);

  /// 동기 작업을 실행하고 예외를 [Failure]로 변환한다.
  static Result<T> guard<T>(T Function() body) {
    try {
      return Success<T>(body());
    } catch (error, stackTrace) {
      return Failure<T>(ErrorMapper.toAppError(error, stackTrace: stackTrace));
    }
  }

  /// 비동기 작업을 실행하고 예외를 [Failure]로 변환한다.
  static Future<Result<T>> guardAsync<T>(Future<T> Function() body) async {
    try {
      return Success<T>(await body());
    } catch (error, stackTrace) {
      return Failure<T>(ErrorMapper.toAppError(error, stackTrace: stackTrace));
    }
  }

  /// 성공 여부.
  bool get isSuccess => this is Success<T>;

  /// 실패 여부.
  bool get isFailure => this is Failure<T>;

  /// 성공 값(실패 시 null).
  T? get dataOrNull => switch (this) {
        Success<T>(:final T value) => value,
        Failure<T>() => null,
      };

  /// 실패 오류(성공 시 null).
  AppError? get errorOrNull => switch (this) {
        Success<T>() => null,
        Failure<T>(:final AppError error) => error,
      };

  /// 성공/실패 분기 처리.
  R fold<R>({
    required R Function(T value) onSuccess,
    required R Function(AppError error) onFailure,
  }) =>
      switch (this) {
        Success<T>(:final T value) => onSuccess(value),
        Failure<T>(:final AppError error) => onFailure(error),
      };

  /// 성공 값을 변환한다. 실패는 그대로 전달된다.
  Result<R> map<R>(R Function(T value) transform) => switch (this) {
        Success<T>(:final T value) => Result<R>.guard(() => transform(value)),
        Failure<T>(:final AppError error) => Failure<R>(error),
      };

  /// 성공 값을 다른 [Result]로 이어 붙인다(flatMap).
  Result<R> flatMap<R>(Result<R> Function(T value) transform) =>
      switch (this) {
        Success<T>(:final T value) => Result<R>.guard(() => transform(value)),
        Failure<T>(:final AppError error) => Failure<R>(error),
      };

  /// 실패 오류를 변환한다. 성공은 그대로 전달된다.
  Result<T> mapError(AppError Function(AppError error) transform) =>
      switch (this) {
        Success<T>() => this,
        Failure<T>(:final AppError error) => Failure<T>(transform(error)),
      };

  /// 성공 값 반환, 실패 시 [fallback] 결과 반환.
  T getOrElse(T Function(AppError error) fallback) => switch (this) {
        Success<T>(:final T value) => value,
        Failure<T>(:final AppError error) => fallback(error),
      };

  /// 성공 값 반환, 실패 시 [error]를 그대로 던진다.
  T getOrThrow() => switch (this) {
        Success<T>(:final T value) => value,
        Failure<T>(:final AppError error) => throw error,
      };
}

/// 성공 결과.
final class Success<T> extends Result<T> {
  const Success(this.value);

  /// 성공 값.
  final T value;

  @override
  String toString() => 'Success<$T>($value)';
}

/// 실패 결과.
final class Failure<T> extends Result<T> {
  const Failure(this.error);

  /// 실패 사유.
  final AppError error;

  @override
  String toString() => 'Failure<$T>($error)';
}
