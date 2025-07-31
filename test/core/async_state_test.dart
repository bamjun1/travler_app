import 'package:app_for_traveler/core/core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const AppError error = AuthError(message: '세션이 만료되었습니다.');

  group('AsyncState', () {
    test('하위 상태들이 서로 다른 타입으로 구분된다', () {
      const AsyncState<String> idle = AsyncIdle<String>();
      const AsyncState<String> loading = AsyncLoading<String>();
      const AsyncState<String> data = AsyncData<String>('값');
      const AsyncState<String> failure = AsyncFailure<String>(error);

      expect(idle, isA<AsyncIdle<String>>());
      expect(loading, isA<AsyncLoading<String>>());
      expect(data, isA<AsyncData<String>>());
      expect(failure, isA<AsyncFailure<String>>());
      expect(idle, isNot(isA<AsyncLoading<String>>()));
    });

    test('상태 플래그와 데이터/오류 접근자가 일관적이다', () {
      const AsyncState<String> idle = AsyncIdle<String>();
      const AsyncState<String> loading = AsyncLoading<String>();
      const AsyncState<String> data = AsyncData<String>('traveler');
      const AsyncState<String> failure = AsyncFailure<String>(error);

      expect(idle.isLoading, isFalse);
      expect(idle.hasData, isFalse);
      expect(idle.hasError, isFalse);
      expect(idle.dataOrNull, isNull);
      expect(idle.errorOrNull, isNull);

      expect(loading.isLoading, isTrue);
      expect(loading.hasData, isFalse);
      expect(loading.hasError, isFalse);
      expect(loading.dataOrNull, isNull);

      expect(data.hasData, isTrue);
      expect(data.isLoading, isFalse);
      expect(data.hasError, isFalse);
      expect(data.dataOrNull, 'traveler');
      expect(data.errorOrNull, isNull);

      expect(failure.hasError, isTrue);
      expect(failure.isLoading, isFalse);
      expect(failure.hasData, isFalse);
      expect(failure.dataOrNull, isNull);
      expect(failure.errorOrNull, same(error));
    });

    test('null 데이터도 데이터 상태로 표현할 수 있다', () {
      const AsyncState<String?> state = AsyncData<String?>(null);

      expect(state.hasData, isTrue);
      expect(state.dataOrNull, isNull);
      expect(state.errorOrNull, isNull);
    });

    test('when은 현재 상태에 해당하는 콜백만 실행한다', () {
      String render(AsyncState<String> state) => state.when(
            idle: () => 'idle',
            loading: () => 'loading',
            data: (String value) => 'data:$value',
            failure: (AppError e) => 'failure:${e.code}',
          );

      expect(render(const AsyncIdle<String>()), 'idle');
      expect(render(const AsyncLoading<String>()), 'loading');
      expect(render(const AsyncData<String>('seoul')), 'data:seoul');
      expect(
        render(const AsyncFailure<String>(error)),
        'failure:auth_error',
      );
    });

    test('toString은 상태와 데이터를 노출한다', () {
      expect(const AsyncLoading<int>().toString(), 'AsyncLoading<int>()');
      expect(const AsyncIdle<int>().toString(), 'AsyncIdle<int>()');
      expect(const AsyncData<int>(7).toString(), 'AsyncData<int>(7)');
      expect(
        const AsyncFailure<int>(error).toString(),
        contains('AsyncFailure<int>'),
      );
      expect(
        const AsyncFailure<int>(error).toString(),
        contains('auth_error'),
      );
    });
  });
}
