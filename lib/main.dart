import 'dart:async';

import 'package:app_for_traveler/core/core.dart';
import 'package:app_for_traveler/screens/homeScreen.dart';
import 'package:app_for_traveler/screens/loginScreen.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 앱 진입점.
///
/// 부트스트랩과 UI 초기화를 분리한다.
/// 1. [_bootstrap]: 바인딩/Firebase 초기화. 실패해도 앱은 실행되며,
///    오류는 [MyApp.bootstrapError]로 전달되어 오류 화면에 표시된다.
/// 2. [MyApp]: 저장된 세션(로그인 사용자)과 로케일을 관리한다.
Future<void> main() async {
  await runZonedGuarded<Future<void>>(
    _bootstrap,
    (Object error, StackTrace stackTrace) {
      AppLogger.app.error('전역에서 처리되지 않은 오류가 발생했습니다.', error, stackTrace);
    },
  );
}

/// 앱 실행에 필요한 초기화를 수행하고 루트 위젯을 실행한다.
Future<void> _bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();

  final Result<void> firebaseInit = await Result.guardAsync<void>(
    () async {
      await Firebase.initializeApp();
    },
  );

  final AppError? bootstrapError = firebaseInit.errorOrNull;
  if (bootstrapError != null) {
    AppLogger.app.error(
      'Firebase 초기화에 실패했습니다: ${bootstrapError.message}',
      bootstrapError.cause,
      bootstrapError.stackTrace,
    );
  }

  runApp(MyApp(bootstrapError: bootstrapError));
}

/// [MyApp]이 하위 위젯에 노출하는 로케일 제어 인터페이스.
abstract interface class LocaleController {
  /// 앱 언어를 변경하고 저장한다.
  void setLocale(Locale newLocale);
}

/// 앱의 루트 위젯.
///
/// 테마/로케일을 설정하고, 세션 상태([AsyncState])에 따라
/// 로딩 화면·로그인 화면·홈 화면·오류 화면을 분기한다.
class MyApp extends StatefulWidget {
  const MyApp({super.key, this.initialLocale, this.bootstrapError});

  /// 테스트/개발 편의를 위해 주입할 초기 로케일.
  final Locale? initialLocale;

  /// 앱 시작 시 발생한 치명적 초기화 오류. null이 아니면 오류 화면을 표시한다.
  final AppError? bootstrapError;

  @override
  State<MyApp> createState() => _MyAppState();

  /// 하위 위젯에서 로케일을 변경할 수 있도록 상태 컨트롤러를 조회한다.
  static LocaleController? of(BuildContext context) =>
      context.findAncestorStateOfType<_MyAppState>();
}

/// [MyApp] 상태 관리 클래스.
///
/// 세션(로그인 사용자 ID)과 로케일을 관리한다. 저장소 접근은 항상
/// [Result]로 감싸 실패를 값으로 처리하고, 화면에는 [AsyncState]로 전달한다.
class _MyAppState extends State<MyApp> implements LocaleController {
  static final AppLogger _logger = AppLogger.forTag('MyApp');

  Locale? _locale;
  AppError? _startupError;
  AsyncState<String?> _sessionState = const AsyncIdle<String?>();

  @override
  void initState() {
    super.initState();
    _locale = widget.initialLocale;
    _startupError = widget.bootstrapError;
    if (_startupError == null) {
      _sessionState = const AsyncLoading<String?>();
      unawaited(_fetchSessionUserId());
    }
  }

  /// 앱 언어를 변경하고 저장한다.
  @override
  void setLocale(Locale newLocale) {
    if (_locale == newLocale) {
      return;
    }
    setState(() => _locale = newLocale);
    unawaited(_persistLocale(newLocale.languageCode));
  }
  // _loadCurrentUser: SharedPreferences에서 사용자 ID 로드
  // 역할: 저장된 사용자 ID 가져와 상태 업데이트
  // 분류: 로직
  Future<void> _loadCurrentUser() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    setState(() {
      _currentUserId = prefs.getString('currentUserId');
    });
  }

  // _setCurrentUser: SharedPreferences에 사용자 ID 저장/삭제
  // 역할: 로그인/로그아웃 시 사용자 ID 관리 및 상태 업데이트
  // 분류: 로직
  Future<void> _setCurrentUser(String? userId) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    if (userId != null) {
      await prefs.setString('currentUserId', userId);
    } else {
      await prefs.remove('currentUserId');
    }
    setState(() {
      _currentUserId = userId;
    });
  }

  // build: 앱 UI 및 초기 화면 구성
  // 역할: 테마 설정 및 로그인/홈 화면 선택
  // 분류: 디자인
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Travel App',
      theme: ThemeData(primarySwatch: Colors.blue),
      locale: _locale, // _locale 값에 따라 언어가 변경됨
      home: _currentUserId == null
          ? LoginScreen(onLogin: _setCurrentUser)
          : HomeScreen(currentUserId: _currentUserId!, onLogout: _setCurrentUser),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('ko', 'KR'),
        Locale('en', 'US'),
      ],
    );
  }
}