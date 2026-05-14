import 'dart:async';

import 'package:app_for_traveler/core/core.dart';
import 'package:app_for_traveler/models/user_profile.dart';
import 'package:app_for_traveler/screens/myPageScreen.dart';
import 'package:app_for_traveler/services/user_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_user_repository.dart';

Widget wrapMyPage({
  required UserRepository repository,
  String currentUserId = 'user1',
  void Function(String?)? onLogout,
  void Function(String)? onPlaceSelected,
}) {
  return MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: MyPageScreen(
      currentUserId: currentUserId,
      onLogout: onLogout ?? (_) {},
      onPlaceSelected: onPlaceSelected ?? (_) {},
      repository: repository,
    ),
  );
}

UserProfile buildProfile({
  String id = 'user1',
  String nickname = '탐험가',
  List<String> favorites = const <String>[],
}) {
  return UserProfile(id: id, nickname: nickname, favorites: favorites);
}

Future<void> openFavoritesTab(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('my_page_favorites_tab')));
  await tester.pumpAndSettle();
}

void main() {
  group('MyPageScreen 프로필 로딩 상태', () {
    testWidgets('데이터 로딩 중에는 로딩 표시를 보여준다', (WidgetTester tester) async {
      final Completer<Result<UserProfile?>> completer =
          Completer<Result<UserProfile?>>();
      final FakeUserRepository repository = FakeUserRepository()
        ..fetchProfileCompleter = completer;
      addTearDown(repository.dispose);

      await tester.pumpWidget(wrapMyPage(repository: repository));
      await tester.pump();

      expect(
        find.byKey(const Key('my_page_loading_indicator')),
        findsOneWidget,
      );

      completer.complete(Success<UserProfile?>(buildProfile()));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('my_page_loading_indicator')),
        findsNothing,
      );
      expect(find.text('탐험가'), findsOneWidget);
    });

    testWidgets('데이터 로딩에 실패하면 오류 메시지와 재시도 버튼을 표시한다',
        (WidgetTester tester) async {
      final FakeUserRepository repository = FakeUserRepository()
        ..fetchProfileError = const AuthError(message: 'offline');
      addTearDown(repository.dispose);

      await tester.pumpWidget(wrapMyPage(repository: repository));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('my_page_load_error')), findsOneWidget);
      expect(
        find.text('An error occurred while loading user data: offline'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('my_page_retry_button')), findsOneWidget);
    });

    testWidgets('사용자 문서가 없으면 오류 상태로 처리한다', (WidgetTester tester) async {
      final FakeUserRepository repository = FakeUserRepository();
      addTearDown(repository.dispose);

      await tester.pumpWidget(wrapMyPage(repository: repository));
      await tester.pumpAndSettle();

      expect(
        find.text('An error occurred while loading user data: user_not_found'),
        findsOneWidget,
      );
    });

    testWidgets('재시도 버튼을 누르면 다시 로드해 성공 상태로 전환한다',
        (WidgetTester tester) async {
      final FakeUserRepository repository = FakeUserRepository()
        ..fetchProfileError = const AuthError(message: 'offline');
      addTearDown(repository.dispose);

      await tester.pumpWidget(wrapMyPage(repository: repository));
      await tester.pumpAndSettle();

      repository.fetchProfileError = null;
      repository.profile = buildProfile();

      await tester.tap(find.byKey(const Key('my_page_retry_button')));
      await tester.pumpAndSettle();

      expect(repository.fetchProfileCalls.length, 2);
      expect(find.byKey(const Key('my_page_load_error')), findsNothing);
      expect(find.text('탐험가'), findsOneWidget);
    });
  });

  group('MyPageScreen 닉네임 수정', () {
    testWidgets('빈 닉네임이면 입력 안내를 표시하고 저장하지 않는다',
        (WidgetTester tester) async {
      final FakeUserRepository repository = FakeUserRepository()
        ..profile = buildProfile();
      addTearDown(repository.dispose);

      await tester.pumpWidget(wrapMyPage(repository: repository));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('my_page_nickname_field')),
        '   ',
      );
      await tester.tap(find.byKey(const Key('my_page_update_nickname_button')));
      await tester.pump();

      expect(find.text('Please enter a nickname.'), findsOneWidget);
      expect(repository.updateNicknameCalls, isEmpty);
    });

    testWidgets('닉네임이 너무 길면 길이 경고를 표시한다', (WidgetTester tester) async {
      final FakeUserRepository repository = FakeUserRepository()
        ..profile = buildProfile();
      addTearDown(repository.dispose);

      await tester.pumpWidget(wrapMyPage(repository: repository));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('my_page_nickname_field')),
        'a' * 21,
      );
      await tester.tap(find.byKey(const Key('my_page_update_nickname_button')));
      await tester.pump();

      expect(
        find.text('Nickname must be 20 characters or less.'),
        findsOneWidget,
      );
      expect(repository.updateNicknameCalls, isEmpty);
    });

    testWidgets('닉네임을 저장하면 성공 스낵바를 표시한다', (WidgetTester tester) async {
      final FakeUserRepository repository = FakeUserRepository()
        ..profile = buildProfile();
      addTearDown(repository.dispose);

      await tester.pumpWidget(wrapMyPage(repository: repository));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('my_page_nickname_field')),
        ' 새탐험가 ',
      );
      await tester.tap(find.byKey(const Key('my_page_update_nickname_button')));
      await tester.pumpAndSettle();

      expect(repository.updateNicknameCalls, <String>['새탐험가']);
      expect(find.text('Nickname updated.'), findsOneWidget);
      expect(find.byKey(const Key('my_page_error_message')), findsNothing);
    });

    testWidgets('닉네임 저장에 실패하면 오류 메시지를 표시한다',
        (WidgetTester tester) async {
      final FakeUserRepository repository = FakeUserRepository()
        ..profile = buildProfile()
        ..updateNicknameError = const AuthError(message: 'denied');
      addTearDown(repository.dispose);

      await tester.pumpWidget(wrapMyPage(repository: repository));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('my_page_nickname_field')),
        '새탐험가',
      );
      await tester.tap(find.byKey(const Key('my_page_update_nickname_button')));
      await tester.pumpAndSettle();

      expect(
        find.text('An error occurred while updating nickname: denied'),
        findsOneWidget,
      );
    });

    testWidgets('저장 중에는 로딩 표시와 중복 요청 보호가 동작한다',
        (WidgetTester tester) async {
      final Completer<Result<void>> completer = Completer<Result<void>>();
      final FakeUserRepository repository = FakeUserRepository()
        ..profile = buildProfile()
        ..updateNicknameCompleter = completer;
      addTearDown(repository.dispose);

      await tester.pumpWidget(wrapMyPage(repository: repository));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('my_page_nickname_field')),
        '새탐험가',
      );
      await tester.tap(find.byKey(const Key('my_page_update_nickname_button')));
      await tester.pump();

      expect(
        find.byKey(const Key('my_page_update_loading_indicator')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const Key('my_page_update_nickname_button')),
        warnIfMissed: false,
      );
      await tester.pump();
      expect(repository.updateNicknameCalls.length, 1);

      completer.complete(Result<void>.success(null));
      await tester.pumpAndSettle();

      expect(find.text('Nickname updated.'), findsOneWidget);
      expect(
        find.byKey(const Key('my_page_update_loading_indicator')),
        findsNothing,
      );
    });
  });

  group('MyPageScreen 찜 목록', () {
    testWidgets('찜한 목록이 비어 있으면 빈 상태 문구를 표시한다',
        (WidgetTester tester) async {
      final FakeUserRepository repository = FakeUserRepository()
        ..profile = buildProfile(favorites: const <String>[]);
      addTearDown(repository.dispose);

      await tester.pumpWidget(wrapMyPage(repository: repository));
      await tester.pumpAndSettle();

      await openFavoritesTab(tester);

      expect(find.byKey(const Key('my_page_empty_favorites')), findsOneWidget);
      expect(find.text('No favorites yet.'), findsOneWidget);
      expect(repository.fetchPlaceNameCalls, isEmpty);
    });

    testWidgets('찜한 장소 이름을 표시하고 이름이 없으면 ID로 대체한다',
        (WidgetTester tester) async {
      final List<String> selectedPlaceIds = <String>[];
      final FakeUserRepository repository = FakeUserRepository()
        ..profile = buildProfile(
          favorites: const <String>['place-1', 'place-2'],
        );
      repository.placeNames['place-1'] = '서울역';
      addTearDown(repository.dispose);

      await tester.pumpWidget(
        wrapMyPage(
          repository: repository,
          onPlaceSelected: selectedPlaceIds.add,
        ),
      );
      await tester.pumpAndSettle();

      await openFavoritesTab(tester);

      expect(find.text('서울역'), findsOneWidget);
      expect(find.text('place-2'), findsOneWidget);
      expect(repository.fetchPlaceNameCalls.toSet(), <String>{
        'place-1',
        'place-2',
      });

      await tester.tap(
        find.byKey(const ValueKey<String>('my_page_favorite_place-1')),
      );
      await tester.pump();

      expect(selectedPlaceIds, <String>['place-1']);
    });

    testWidgets('실시간 스트림으로 받은 찜 목록을 반영한다', (WidgetTester tester) async {
      final FakeUserRepository repository = FakeUserRepository()
        ..profile = buildProfile();
      repository.placeNames['place-9'] = '강남역';
      addTearDown(repository.dispose);

      await tester.pumpWidget(wrapMyPage(repository: repository));
      await tester.pumpAndSettle();

      repository.profileController.add(
        Success<UserProfile?>(
          buildProfile(
            nickname: '실시간탐험가',
            favorites: const <String>['place-9'],
          ),
        ),
      );
      await tester.pump();

      await openFavoritesTab(tester);

      expect(find.text('강남역'), findsOneWidget);
    });

    testWidgets('실시간 스트림 오류는 오류 메시지로 표시한다', (WidgetTester tester) async {
      final FakeUserRepository repository = FakeUserRepository()
        ..profile = buildProfile();
      addTearDown(repository.dispose);

      await tester.pumpWidget(wrapMyPage(repository: repository));
      await tester.pumpAndSettle();

      repository.profileController.add(
        Failure<UserProfile?>(const AuthError(message: 'stream down')),
      );
      await tester.pump();

      expect(find.byKey(const Key('my_page_realtime_error')), findsOneWidget);
      expect(
        find.text('An error occurred while detecting real-time data: stream down'),
        findsOneWidget,
      );
    });

    testWidgets('로딩 중 찜 목록 탭은 로딩 표시를 보여준다', (WidgetTester tester) async {
      final Completer<Result<UserProfile?>> completer =
          Completer<Result<UserProfile?>>();
      final FakeUserRepository repository = FakeUserRepository()
        ..fetchProfileCompleter = completer;
      addTearDown(repository.dispose);

      await tester.pumpWidget(wrapMyPage(repository: repository));
      await tester.pump();

      await tester.tap(find.byKey(const Key('my_page_favorites_tab')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(
        find.byKey(const Key('my_page_favorites_loading_indicator')),
        findsOneWidget,
      );

      completer.complete(Success<UserProfile?>(buildProfile()));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('my_page_favorites_loading_indicator')),
        findsNothing,
      );
      expect(find.text('No favorites yet.'), findsOneWidget);
    });
  });
}
