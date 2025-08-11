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

  /// 선택한 언어 코드를 저장소에 기록한다(실패해도 UI는 유지).
  Future<void> _persistLocale(String languageCode) async {
    final Result<void> saved = await _writeStoredString(
      StorageKeys.appLocale,
      languageCode,
    );
    saved.fold(
      onSuccess: (_) {},
      onFailure: (AppError error) => _logger.warning(
        '언어 설정을 저장하지 못했습니다: ${error.message}',
        error.cause,
        error.stackTrace,
      ),
    );
  }

  /// 저장소에서 현재 사용자 ID를 읽어 세션 상태를 갱신한다.
  Future<void> _fetchSessionUserId() async {
    final Result<String?> result = await _readStoredString(
      StorageKeys.currentUserId,
    );

    if (!mounted) {
      return;
    }

    result.fold(
      onSuccess: (String? userId) {
        setState(() => _sessionState = AsyncData<String?>(userId));
      },
      onFailure: (AppError error) {
        _logger.error(
          '세션 정보를 불러오지 못했습니다: ${error.message}',
          error.cause,
          error.stackTrace,
        );
        setState(() => _sessionState = AsyncFailure<String?>(error));
      },
    );
  }

  /// 로그인/로그아웃 시 사용자 ID를 저장하거나 삭제한다.
  Future<void> _setCurrentUser(String? userId) async {
    final Result<void> saved = userId == null
        ? await _removeStored(StorageKeys.currentUserId)
        : await _writeStoredString(StorageKeys.currentUserId, userId);

    if (!mounted) {
      return;
    }

    saved.fold(
      onSuccess: (_) {
        setState(() => _sessionState = AsyncData<String?>(userId));
      },
      onFailure: (AppError error) {
        _logger.error(
          '사용자 세션을 갱신하지 못했습니다: ${error.message}',
          error.cause,
          error.stackTrace,
        );
        setState(() => _sessionState = AsyncFailure<String?>(error));
      },
    );
  }

  /// 시작 오류/세션 오류 화면에서 재시도할 때 호출된다.
  Future<void> _retryStartup() async {
    setState(() {
      _startupError = null;
      _sessionState = const AsyncLoading<String?>();
    });

    final Result<void> firebaseInit = await Result.guardAsync<void>(
      () async {
        await Firebase.initializeApp();
      },
    );

    final AppError? bootstrapError = firebaseInit.errorOrNull;
    if (bootstrapError != null) {
      _logger.error(
        'Firebase 재초기화에 실패했습니다: ${bootstrapError.message}',
        bootstrapError.cause,
        bootstrapError.stackTrace,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _startupError = bootstrapError;
        _sessionState = const AsyncIdle<String?>();
      });
      return;
    }

    await _fetchSessionUserId();
  }

  /// SharedPreferences에서 문자열 값을 읽는다.
  static Future<Result<String?>> _readStoredString(String key) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      return Result<String?>.success(prefs.getString(key));
    } catch (error, stackTrace) {
      return Result<String?>.failure(
        StorageError(
          message: '저장소에서 "$key" 값을 읽지 못했습니다: $error',
          cause: error,
          stackTrace: stackTrace,
          key: key,
        ),
      );
    }
  }

  /// SharedPreferences에 문자열 값을 저장한다.
  static Future<Result<void>> _writeStoredString(
    String key,
    String value,
  ) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final bool saved = await prefs.setString(key, value);
      if (!saved) {
        return Result<void>.failure(
          StorageError(
            message: '저장소에 "$key" 값을 쓰지 못했습니다.',
            key: key,
          ),
        );
      }
      return Result<void>.success(null);
    } catch (error, stackTrace) {
      return Result<void>.failure(
        StorageError(
          message: '저장소에 "$key" 값을 쓰지 못했습니다: $error',
          cause: error,
          stackTrace: stackTrace,
          key: key,
        ),
      );
    }
  }

  /// SharedPreferences에서 값을 삭제한다.
  static Future<Result<void>> _removeStored(String key) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
      return Result<void>.success(null);
    } catch (error, stackTrace) {
      return Result<void>.failure(
        StorageError(
          message: '저장소에서 "$key" 값을 삭제하지 못했습니다: $error',
          cause: error,
          stackTrace: stackTrace,
          key: key,
        ),
      );
    }
  }

  /// 세션 상태에 따라 표시할 첫 화면을 결정한다.
  Widget _buildHome() {
    final AppError? startupError = _startupError;
    if (startupError != null) {
      return _StartupErrorView(error: startupError, onRetry: _retryStartup);
    }

    return _sessionState.when(
      idle: () => const _StartupLoadingView(),
      loading: () => const _StartupLoadingView(),
      data: (String? userId) => userId == null
          ? LoginScreen(onLogin: _setCurrentUser)
          : HomeScreen(currentUserId: userId, onLogout: _setCurrentUser),
      failure: (AppError error) =>
          _StartupErrorView(error: error, onRetry: _retryStartup),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appName,
      theme: ThemeData(primarySwatch: Colors.blue),
      locale: _locale,
      home: _buildHome(),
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

/// 세션 정보를 읽는 동안 표시하는 로딩 화면.
class _StartupLoadingView extends StatelessWidget {
  const _StartupLoadingView();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    );
  }
}

/// 시작/세션 오류를 사용자에게 알리고 재시도를 제공하는 화면.
class _StartupErrorView extends StatelessWidget {
  const _StartupErrorView({required this.error, required this.onRetry});

  final AppError error;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final bool isKorean = Localizations.localeOf(context).languageCode == 'ko';
    final String title = isKorean ? '앱을 시작할 수 없습니다' : 'Unable to start';
    final String retryLabel = isKorean ? '다시 시도' : 'Retry';

    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline,
                size: 48,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                error.userMessage,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () => unawaited(onRetry()),
                child: Text(retryLabel),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
