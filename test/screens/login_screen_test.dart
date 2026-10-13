import 'dart:async';

import 'package:app_for_traveler/core/core.dart';
import 'package:app_for_traveler/models/user_profile.dart';
import 'package:app_for_traveler/screens/loginScreen.dart';
import 'package:app_for_traveler/services/user_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_user_repository.dart';

Widget wrapLoginScreen({
  required Function(String?) onLogin,
  required UserRepository repository,
  Widget Function(BuildContext context, String userId)? homeBuilder,
}) {
  return MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: LoginScreen(
      onLogin: onLogin,
      repository: repository,
      homeBuilder: homeBuilder,
    ),
  );
}

Future<void> enterCredentials(
  WidgetTester tester, {
  required String id,
  required String password,
  String? confirmPassword,
}) async {
  await tester.enterText(find.byKey(const Key('login_id_field')), id);
  await tester.enterText(find.byKey(const Key('login_password_field')), password);
  if (confirmPassword != null) {
    await tester.enterText(
      find.byKey(const Key('login_confirm_password_field')),
      confirmPassword,
    );
  }
}

void main() {
  group('LoginScreen 기본 구성', () {
    testWidgets('저장소를 주입하지 않아도 초기 빌드에서 Firebase에 접근하지 않는다',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: LoginScreen(onLogin: (_) {}),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('login_id_field')), findsOneWidget);
      expect(find.byKey(const Key('login_submit_button')), findsOneWidget);
    });
  });

  group('LoginScreen 로그인', () {
    testWidgets('빈 입력이면 검증 메시지를 표시하고 저장소를 호출하지 않는다',
        (WidgetTester tester) async {
      final FakeUserRepository repository = FakeUserRepository();
      addTearDown(repository.dispose);
      final List<String?> onLoginCalls = <String?>[];

      await tester.pumpWidget(
        wrapLoginScreen(onLogin: onLoginCalls.add, repository: repository),
      );

      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pump();

      expect(
        find.text('Please enter your ID and password.'),
        findsOneWidget,
      );
      expect(repository.findCredentialsCalls, isEmpty);
      expect(onLoginCalls, isEmpty);
    });

    testWidgets('올바른 자격 증명이면 onLogin 호출 후 홈으로 이동한다',
        (WidgetTester tester) async {
      final FakeUserRepository repository = FakeUserRepository(
        credentialsById: <String, UserCredentials>{
          'user1': const UserCredentials(id: 'user1', password: 'secret1'),
        },
      );
      addTearDown(repository.dispose);
      final List<String?> onLoginCalls = <String?>[];

      await tester.pumpWidget(
        wrapLoginScreen(
          onLogin: onLoginCalls.add,
          repository: repository,
          homeBuilder: (BuildContext context, String userId) =>
              Scaffold(body: Text('home:$userId')),
        ),
      );

      await enterCredentials(tester, id: ' user1 ', password: 'secret1');
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(repository.findCredentialsCalls, <String>['user1']);
      expect(onLoginCalls, <String?>['user1']);
      expect(find.text('home:user1'), findsOneWidget);
    });

    testWidgets('존재하지 않는 ID면 오류 메시지를 표시한다',
        (WidgetTester tester) async {
      final FakeUserRepository repository = FakeUserRepository();
      addTearDown(repository.dispose);
      final List<String?> onLoginCalls = <String?>[];

      await tester.pumpWidget(
        wrapLoginScreen(onLogin: onLoginCalls.add, repository: repository),
      );

      await enterCredentials(tester, id: 'unknown', password: 'secret1');
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('ID does not exist.'), findsOneWidget);
      expect(onLoginCalls, isEmpty);
    });

    testWidgets('비밀번호가 다르면 오류 메시지를 표시한다',
        (WidgetTester tester) async {
      final FakeUserRepository repository = FakeUserRepository(
        credentialsById: <String, UserCredentials>{
          'user1': const UserCredentials(id: 'user1', password: 'secret1'),
        },
      );
      addTearDown(repository.dispose);
      final List<String?> onLoginCalls = <String?>[];

      await tester.pumpWidget(
        wrapLoginScreen(onLogin: onLoginCalls.add, repository: repository),
      );

      await enterCredentials(tester, id: 'user1', password: 'wrong-password');
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Password does not match.'), findsOneWidget);
      expect(onLoginCalls, isEmpty);
    });

    testWidgets('저장소 조회가 실패하면 오류 메시지를 표시한다',
        (WidgetTester tester) async {
      final FakeUserRepository repository = FakeUserRepository()
        ..findCredentialsError = const AuthError(message: 'boom');
      addTearDown(repository.dispose);
      final List<String?> onLoginCalls = <String?>[];

      await tester.pumpWidget(
        wrapLoginScreen(onLogin: onLoginCalls.add, repository: repository),
      );

      await enterCredentials(tester, id: 'user1', password: 'secret1');
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(
        find.text('An error occurred during login: boom'),
        findsOneWidget,
      );
      expect(onLoginCalls, isEmpty);
    });

    testWidgets('제출 중에는 로딩 표시와 중복 제출 보호가 동작한다',
        (WidgetTester tester) async {
      final Completer<Result<UserCredentials?>> completer =
          Completer<Result<UserCredentials?>>();
      final FakeUserRepository repository = FakeUserRepository()
        ..findCredentialsCompleter = completer;
      addTearDown(repository.dispose);
      final List<String?> onLoginCalls = <String?>[];

      await tester.pumpWidget(
        wrapLoginScreen(
          onLogin: onLoginCalls.add,
          repository: repository,
          homeBuilder: (BuildContext context, String userId) =>
              Scaffold(body: Text('home:$userId')),
        ),
      );

      await enterCredentials(tester, id: 'user1', password: 'secret1');
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pump();

      expect(find.byKey(const Key('login_loading_indicator')), findsOneWidget);

      // 응답 대기 중 다시 눌러도 요청이 중복되지 않는다.
      await tester.tap(
        find.byKey(const Key('login_submit_button')),
        warnIfMissed: false,
      );
      await tester.pump();
      expect(repository.findCredentialsCalls.length, 1);

      completer.complete(
        const Success<UserCredentials?>(
          UserCredentials(id: 'user1', password: 'secret1'),
        ),
      );
      await tester.pumpAndSettle();

      expect(onLoginCalls, <String?>['user1']);
      expect(find.text('home:user1'), findsOneWidget);
    });
  });

  group('LoginScreen 회원가입', () {
    testWidgets('회원가입 모드로 전환하면 비밀번호 확인 필드가 표시된다',
        (WidgetTester tester) async {
      final FakeUserRepository repository = FakeUserRepository();
      addTearDown(repository.dispose);

      await tester.pumpWidget(
        wrapLoginScreen(onLogin: (_) {}, repository: repository),
      );

      expect(
        find.byKey(const Key('login_confirm_password_field')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('login_switch_mode_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('login_confirm_password_field')),
        findsOneWidget,
      );
    });

    testWidgets('빈 입력이면 필수 입력 메시지를 표시한다',
        (WidgetTester tester) async {
      final FakeUserRepository repository = FakeUserRepository();
      addTearDown(repository.dispose);

      await tester.pumpWidget(
        wrapLoginScreen(onLogin: (_) {}, repository: repository),
      );
      await tester.tap(find.byKey(const Key('login_switch_mode_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pump();

      expect(find.text('All fields are required.'), findsOneWidget);
      expect(repository.findCredentialsCalls, isEmpty);
    });

    testWidgets('비밀번호 확인이 다르면 오류 메시지를 표시한다',
        (WidgetTester tester) async {
      final FakeUserRepository repository = FakeUserRepository();
      addTearDown(repository.dispose);

      await tester.pumpWidget(
        wrapLoginScreen(onLogin: (_) {}, repository: repository),
      );
      await tester.tap(find.byKey(const Key('login_switch_mode_button')));
      await tester.pumpAndSettle();

      await enterCredentials(
        tester,
        id: 'user2',
        password: 'secret1',
        confirmPassword: 'secret2',
      );
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pump();

      expect(
        find.text('Password and confirm password do not match.'),
        findsOneWidget,
      );
      expect(repository.findCredentialsCalls, isEmpty);
    });

    testWidgets('비밀번호가 짧으면 길이 경고를 표시한다',
        (WidgetTester tester) async {
      final FakeUserRepository repository = FakeUserRepository();
      addTearDown(repository.dispose);

      await tester.pumpWidget(
        wrapLoginScreen(onLogin: (_) {}, repository: repository),
      );
      await tester.tap(find.byKey(const Key('login_switch_mode_button')));
      await tester.pumpAndSettle();

      await enterCredentials(
        tester,
        id: 'user2',
        password: 'abc',
        confirmPassword: 'abc',
      );
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pump();

      expect(
        find.text('Password must be at least 6 characters long.'),
        findsOneWidget,
      );
      expect(repository.findCredentialsCalls, isEmpty);
    });

    testWidgets('중복 ID면 오류 메시지를 표시하고 사용자를 생성하지 않는다',
        (WidgetTester tester) async {
      final FakeUserRepository repository = FakeUserRepository(
        credentialsById: <String, UserCredentials>{
          'taken': const UserCredentials(id: 'taken', password: 'secret1'),
        },
      );
      addTearDown(repository.dispose);
      final List<String?> onLoginCalls = <String?>[];

      await tester.pumpWidget(
        wrapLoginScreen(onLogin: onLoginCalls.add, repository: repository),
      );
      await tester.tap(find.byKey(const Key('login_switch_mode_button')));
      await tester.pumpAndSettle();

      await enterCredentials(
        tester,
        id: 'taken',
        password: 'secret1',
        confirmPassword: 'secret1',
      );
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('This ID already exists.'), findsOneWidget);
      expect(repository.createUserCalls, isEmpty);
      expect(onLoginCalls, isEmpty);
    });

    testWidgets('회원가입 성공 시 사용자를 생성하고 홈으로 이동한다',
        (WidgetTester tester) async {
      final FakeUserRepository repository = FakeUserRepository();
      addTearDown(repository.dispose);
      final List<String?> onLoginCalls = <String?>[];

      await tester.pumpWidget(
        wrapLoginScreen(
          onLogin: onLoginCalls.add,
          repository: repository,
          homeBuilder: (BuildContext context, String userId) =>
              Scaffold(body: Text('home:$userId')),
        ),
      );
      await tester.tap(find.byKey(const Key('login_switch_mode_button')));
      await tester.pumpAndSettle();

      await enterCredentials(
        tester,
        id: 'user2',
        password: 'secret1',
        confirmPassword: 'secret1',
      );
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(repository.createUserCalls, <String>['user2']);
      expect(onLoginCalls, <String?>['user2']);
      expect(find.text('home:user2'), findsOneWidget);
    });

    testWidgets('사용자 생성이 실패하면 오류 메시지를 표시한다',
        (WidgetTester tester) async {
      final FakeUserRepository repository = FakeUserRepository()
        ..createUserError = const AuthError(message: 'denied');
      addTearDown(repository.dispose);
      final List<String?> onLoginCalls = <String?>[];

      await tester.pumpWidget(
        wrapLoginScreen(onLogin: onLoginCalls.add, repository: repository),
      );
      await tester.tap(find.byKey(const Key('login_switch_mode_button')));
      await tester.pumpAndSettle();

      await enterCredentials(
        tester,
        id: 'user2',
        password: 'secret1',
        confirmPassword: 'secret1',
      );
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(
        find.text('An error occurred during sign up: denied'),
        findsOneWidget,
      );
      expect(onLoginCalls, isEmpty);
    });

    testWidgets('모드 전환 시 입력값과 오류 메시지를 초기화한다',
        (WidgetTester tester) async {
      final FakeUserRepository repository = FakeUserRepository();
      addTearDown(repository.dispose);

      await tester.pumpWidget(
        wrapLoginScreen(onLogin: (_) {}, repository: repository),
      );

      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pump();
      expect(find.text('Please enter your ID and password.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('login_switch_mode_button')));
      await tester.pumpAndSettle();

      expect(find.text('Please enter your ID and password.'), findsNothing);
      expect(
        find.byKey(const Key('login_confirm_password_field')),
        findsOneWidget,
      );
    });
  });
}
