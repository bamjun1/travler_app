// lib/widgets/async_state_view.dart
import 'package:app_for_traveler/core/core.dart';
import 'package:flutter/material.dart';

/// [AsyncState]를 로딩/오류/빈 목록/데이터 화면으로 분기하는 공용 위젯.
///
/// 화면마다 반복되던 `isLoading ? ... : isError ? ... : isEmpty ? ... : ...`
/// 분기를 한 곳으로 모아 로딩 표시, 오류 문구, 재시도 버튼, 빈 목록 처리를
/// 일관되게 유지한다.
///
/// - `AsyncIdle`/`AsyncLoading`: 로딩 표시([loadingKey])
/// - `AsyncFailure`: 오류 문구 + (재시도 콜백이 있으면) 재시도 버튼([errorKey])
/// - `AsyncData`: [isEmpty]가 참이면 [emptyBuilder]([emptyKey]), 아니면 [dataBuilder]
class AsyncStateView<T> extends StatelessWidget {
  const AsyncStateView({
    super.key,
    required this.state,
    required this.dataBuilder,
    this.isEmpty,
    this.emptyBuilder,
    this.onRetry,
    this.retryLabel,
    this.errorMessageBuilder,
    this.loadingKey = const Key('async_state_loading'),
    this.errorKey = const Key('async_state_error'),
    this.emptyKey = const Key('async_state_empty'),
    this.retryButtonKey = const Key('async_state_retry'),
    this.padding = EdgeInsets.zero,
  });

  /// 현재 화면 상태.
  final AsyncState<T> state;

  /// 데이터가 준비된 경우 렌더링할 위젯 빌더.
  final Widget Function(BuildContext context, T data) dataBuilder;

  /// 데이터가 "비어 있음"으로 간주되는지 판단하는 선택적 조건.
  final bool Function(T data)? isEmpty;

  /// 데이터가 비어 있을 때 표시할 위젯 빌더.
  final WidgetBuilder? emptyBuilder;

  /// 오류 화면에서 재시도 버튼을 눌렀을 때 호출되는 콜백(`null`이면 버튼 숨김).
  final VoidCallback? onRetry;

  /// 재시도 버튼 문구(지역화 문구 주입용).
  final String? retryLabel;

  /// 오류 문구를 화면 문구로 변환하는 선택적 빌더(디폴트: `error.userMessage`).
  final String Function(AppError error)? errorMessageBuilder;

  /// 로딩 표시 위젯에 부여할 키.
  final Key loadingKey;

  /// 오류 화면 컨테이너에 부여할 키.
  final Key errorKey;

  /// 빈 목록 컨테이너에 부여할 키.
  final Key emptyKey;

  /// 재시도 버튼에 부여할 키.
  final Key retryButtonKey;

  /// 전체 영역에 적용할 패딩.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final Widget child = switch (state) {
      AsyncData<T>(data: final T data) => _buildData(context, data),
      AsyncFailure<T>(error: final AppError error) =>
        _buildError(context, error),
      AsyncIdle<T>() || AsyncLoading<T>() => Center(
          key: loadingKey,
          child: const CircularProgressIndicator(),
        ),
    };
    return Padding(padding: padding, child: child);
  }

  Widget _buildData(BuildContext context, T data) {
    final bool Function(T)? predicate = isEmpty;
    if (predicate != null && predicate(data)) {
      return SizedBox(
        key: emptyKey,
        width: double.infinity,
        child: emptyBuilder?.call(context) ?? const SizedBox.shrink(),
      );
    }
    return dataBuilder(context, data);
  }

  Widget _buildError(BuildContext context, AppError error) {
    final String message =
        errorMessageBuilder?.call(error) ?? error.userMessage;
    return Center(
      key: errorKey,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(
              Icons.error_outline,
              size: 40,
              color: Colors.redAccent,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: Colors.black87),
            ),
            if (onRetry != null) ...<Widget>[
              const SizedBox(height: 16),
              ElevatedButton(
                key: retryButtonKey,
                onPressed: onRetry,
                child: Text(retryLabel ?? error.code),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
