import 'package:app_for_traveler/core/core.dart';
import 'package:app_for_traveler/main.dart';
import 'package:app_for_traveler/screens/loginScreen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('MyApp 세션/로케일 흐름', () {
    testWidgets('저장된 세션이 없으면 로딩 후 로그인 화면을 표시한다',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});

      await tester.pumpWidget(const MyApp());
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('setLocale은 앱 로케일을 변경하고 언어 코드를 저장한다',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});

      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();

      final BuildContext loginContext = tester.element(find.byType(LoginScreen));
      final LocaleController? controller = MyApp.of(loginContext);
      expect(controller, isNotNull);

      controller!.setLocale(const Locale('ko', 'KR'));
      await tester.pumpAndSettle();

      final MaterialApp app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.locale, const Locale('ko', 'KR'));

      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(StorageKeys.appLocale), 'ko');
    });

    testWidgets('이미 같은 로케일이면 저장소를 다시 쓰지 않는다',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});

      await tester.pumpWidget(
        const MyApp(
          initialLocale: Locale('ko', 'KR'),
          bootstrapError: NetworkError(message: '초기화 실패'),
        ),
      );
      await tester.pumpAndSettle();

      final BuildContext errorContext =
          tester.element(find.byIcon(Icons.error_outline));
      MyApp.of(errorContext)!.setLocale(const Locale('ko', 'KR'));
      await tester.pumpAndSettle();

      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(StorageKeys.appLocale), isNull);
    });

    testWidgets('bootstrapError 화면에서 언어를 바꾸면 오류 화면은 유지되고 로케일만 저장된다',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});

      await tester.pumpWidget(
        const MyApp(
          initialLocale: Locale('ko', 'KR'),
          bootstrapError: NetworkError(message: '초기화 실패'),
        ),
      );
      await tester.pumpAndSettle();

      final BuildContext errorContext =
          tester.element(find.byIcon(Icons.error_outline));
      MyApp.of(errorContext)!.setLocale(const Locale('en', 'US'));
      await tester.pumpAndSettle();

      // 재시도 버튼이 있는 시작 오류 화면은 그대로 유지된다.
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      expect(find.byType(ElevatedButton), findsOneWidget);

      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(StorageKeys.appLocale), 'en');
    });
  });
}
