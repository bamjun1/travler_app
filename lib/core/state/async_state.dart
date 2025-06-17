import 'package:app_for_traveler/core/errors/app_error.dart';

/// 비동기 데이터의 화면 상태.
///
/// 화면은 `idle / loading / data / failure` 네 상태를 명시적으로 분기하기
/// 위해 [AsyncState]를 사용한다. `AsyncState`는 [AppError]만 실패로
/// 인정하므로 실패 처리 경로가 하나로 통일된다.
sealed class AsyncState<T> {
  const AsyncState();

  /// 로딩 중 여부.
  bool get isLoading => this is AsyncLoading<T>;

  /// 데이터 준비 완료 여부.
  bool get hasData => this is AsyncData<T>;

  /// 실패 여부.
  bool get hasError => this is AsyncFailure<T>;

  /// 데이터(없으면 null).
  T? get dataOrNull => switch (this) {
        AsyncData<T>(:final T data) => data,
        _ => null,
      };

  /// 오류(없으면 null).
  AppError? get errorOrNull => switch (this) {
        AsyncFailure<T>(:final AppError error) => error,
        _ => null,
      };

  /// 네 가지 상태를 모두 명시적으로 처리하도록 강제하는 분기문.
  R when<R>({
    required R Function() idle,
    required R Function() loading,
    required R Function(T data) data,
    required R Function(AppError error) failure,
  }) =>
      switch (this) {
        AsyncIdle<T>() => idle(),
        AsyncLoading<T>() => loading(),
        AsyncData<T>(data: final T value) => data(value),
        AsyncFailure<T>(:final AppError error) => failure(error),
      };
}

/// 초기 상태.
final class AsyncIdle<T> extends AsyncState<T> {
  const AsyncIdle();

  @override
  String toString() => 'AsyncIdle<$T>()';
}

/// 로딩 상태.
final class AsyncLoading<T> extends AsyncState<T> {
  const AsyncLoading();

  @override
  String toString() => 'AsyncLoading<$T>()';
}

/// 데이터 준비 완료 상태.
final class AsyncData<T> extends AsyncState<T> {
  const AsyncData(this.data);

  /// 로드된 데이터.
  final T data;

  @override
  String toString() => 'AsyncData<$T>($data)';
}

/// 실패 상태.
final class AsyncFailure<T> extends AsyncState<T> {
  const AsyncFailure(this.error);

  /// 실패 사유.
  final AppError error;

  @override
  String toString() => 'AsyncFailure<$T>($error)';
}
