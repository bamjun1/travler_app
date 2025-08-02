import 'package:app_for_traveler/core/core.dart';
import 'package:app_for_traveler/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('MyApp', () {
    testWidgets('bootstrapError가 있으면 시작 오류 화면과 재시도 버튼을 표시한다',
        (WidgetTester tester) async {
      const NetworkError error = NetworkError(message: 'Firebase 초기화 실패');

      await tester.pumpWidget(const MyApp(bootstrapError: error));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      // 사용자에게는 개발자용 메시지가 아닌 userMessage를 노출한다.
      expect(find.text(error.userMessage), findsOneWidget);
      expect(find.byType(ElevatedButton), findsOneWidget);
    });

    testWidgets('bootstrapError가 없으면 세션을 읽는 동안 로딩 화면을 표시한다',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});

    // Tap the '+' icon and trigger a frame.
    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();

    // Verify that our counter has incremented.
    expect(find.text('0'), findsNothing);
    expect(find.text('1'), findsOneWidget);
  });
}
