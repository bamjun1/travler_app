import 'package:app_for_traveler/core/core.dart';
import 'package:app_for_traveler/widgets/async_state_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget wrapAsyncView(Widget child) {
  return MaterialApp(home: Scaffold(body: child));
}

Widget Function(BuildContext, int) buildData(BuildContext context, int data) {
  return Text('data:$data', key: const Key('async_state_data'));
}

void main() {
  group('AsyncStateView', () {
    testWidgets('로딩 상태에서는 로딩 표시를 보여준다', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrapAsyncView(
          AsyncStateView<int>(
            state: const AsyncLoading<int>(),
            dataBuilder: buildData,
          ),
        ),
      );

      expect(find.byKey(const Key('async_state_loading')), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byKey(const Key('async_state_data')), findsNothing);
    });

    testWidgets('초기(idle) 상태도 로딩 표시로 처리한다', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrapAsyncView(
          AsyncStateView<int>(
            state: const AsyncIdle<int>(),
            dataBuilder: buildData,
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('데이터 상태에서는 데이터 빌더 결과를 보여준다', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrapAsyncView(
          AsyncStateView<int>(
            state: const AsyncData<int>(7),
            dataBuilder: buildData,
          ),
        ),
      );

      expect(find.byKey(const Key('async_state_data')), findsOneWidget);
      expect(find.text('data:7'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('빈 데이터는 emptyBuilder 결과를 보여준다', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrapAsyncView(
          AsyncStateView<List<int>>(
            state: const AsyncData<List<int>>(<int>[]),
            isEmpty: (List<int> data) => data.isEmpty,
            emptyBuilder: (BuildContext context) => const Text('비어 있음'),
            dataBuilder: (BuildContext context, List<int> data) =>
                Text('count:${data.length}'),
          ),
        ),
      );

      expect(find.byKey(const Key('async_state_empty')), findsOneWidget);
      expect(find.text('비어 있음'), findsOneWidget);
      expect(find.text('count:0'), findsNothing);
    });

    testWidgets('오류 상태에서는 오류 문구와 재시도 버튼을 보여준다', (WidgetTester tester) async {
      int retryCount = 0;
      await tester.pumpWidget(
        wrapAsyncView(
          AsyncStateView<int>(
            state: const AsyncFailure<int>(NetworkError(message: 'offline')),
            onRetry: () => retryCount++,
            retryLabel: 'Retry',
            dataBuilder: buildData,
          ),
        ),
      );

      expect(find.byKey(const Key('async_state_error')), findsOneWidget);
      const NetworkError error = NetworkError(message: 'offline');
      expect(find.text(error.userMessage), findsOneWidget);

      await tester.tap(find.byKey(const Key('async_state_retry')));
      await tester.pump();
      expect(retryCount, 1);
    });

    testWidgets('errorMessageBuilder가 있으면 오류 문구를 대체한다', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        wrapAsyncView(
          AsyncStateView<int>(
            state: const AsyncFailure<int>(UnknownError(message: 'boom')),
            errorMessageBuilder: (AppError error) => '치환:${error.message}',
            dataBuilder: buildData,
          ),
        ),
      );

      expect(find.text('치환:boom'), findsOneWidget);
    });

    testWidgets('onRetry가 없으면 재시도 버튼을 숨긴다', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrapAsyncView(
          AsyncStateView<int>(
            state: const AsyncFailure<int>(UnknownError(message: 'boom')),
            dataBuilder: buildData,
          ),
        ),
      );

      expect(find.byKey(const Key('async_state_error')), findsOneWidget);
      expect(find.byKey(const Key('async_state_retry')), findsNothing);
      expect(find.byType(ElevatedButton), findsNothing);
    });

    testWidgets('커스텀 키를 지정하면 해당 키로 상태를 찾을 수 있다', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        wrapAsyncView(
          AsyncStateView<int>(
            state: const AsyncLoading<int>(),
            loadingKey: const Key('custom_loading'),
            dataBuilder: buildData,
          ),
        ),
      );

      expect(find.byKey(const Key('custom_loading')), findsOneWidget);
      expect(find.byKey(const Key('async_state_loading')), findsNothing);
    });
  });
}
