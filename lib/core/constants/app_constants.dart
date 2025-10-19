/// 앱 전역에서 공유하는 상수.
abstract final class AppConstants {
  /// 앱 표시 이름.
  static const String appName = 'App for Traveler';

  /// 기본 로케일 언어 코드.
  static const String defaultLanguageCode = 'ko';

  /// 지원 언어 코드 목록.
  static const List<String> supportedLanguageCodes = <String>['ko', 'en'];

  /// 화면 전환/애니메이션 기본 시간.
  static const Duration transitionDuration = Duration(milliseconds: 250);

  /// HTTP 요청 기본 타임아웃.
  static const Duration requestTimeout = Duration(seconds: 15);

  /// 재난문자 API 요청 타임아웃.
  static const Duration disasterApiTimeout = Duration(seconds: 15);

  /// 카카오맵/번역 API 요청 타임아웃.
  static const Duration kakaoApiTimeout = Duration(seconds: 10);

  /// 재난문자 API 페이지 크기.
  static const int disasterMessagePageSize = 10;

  /// 카카오맵 페이지네이션 최대 페이지 수(무한 루프 방지).
  static const int kakaoMaxPage = 45;

  /// 재난문자 캐시 유효 시간.
  static const Duration disasterMessageCacheTtl = Duration(minutes: 5);
}

/// 로컬 저장소(SharedPreferences) 키 모음.
///
/// 저장소 키를 한 곳에서 관리해 오타/중복 키로 인한 세션 버그를 방지한다.
abstract final class StorageKeys {
  /// 로그인한 사용자 ID.
  static const String currentUserId = 'currentUserId';

  /// 사용자가 선택한 언어 코드.
  static const String appLocale = 'app_locale';
}
