# App for Traveler

여행자를 위한 Flutter 앱입니다. 지도/보드/알림/마이페이지 화면과 재난문자·번역·지도
API 연동을 제공합니다.

## 주요 기능

- **지도**: 주변 편의시설(병원, 약국, ATM, 공중화장실 등) 검색 및 표시
- **보드**: 여행자 커뮤니티 게시글/댓글
- **알림**: 재난문자 및 댓글 알림
- **마이페이지**: 사용자 정보 및 언어 설정(한국어/영어)

## 시작하기

### 환경 준비

| 도구 | 버전/용도 |
| --- | --- |
| Flutter SDK | stable 채널, Dart `^3.7.2` (`flutter --version`) |
| Android Studio / Android SDK | Android 빌드·에뮬레이터 (JDK 17 권장) |
| Xcode + CocoaPods | iOS/macOS 빌드 (macOS 환경) |

```bash
flutter --version          # SDK 및 Dart 버전 확인
flutter doctor -v          # 플랫폼 도구/라이선스/에뮬레이터 상태 점검
flutter pub get            # 의존성 설치 (generate: true로 l10n 코드도 생성)
flutter gen-l10n           # (선택) ARB 변경 후 번역 코드 수동 재생성
```

- `flutter doctor`에서 Android toolchain / Xcode 항목의 오류를 먼저 해결한 뒤 실행하세요.
- Android는 `android/app/google-services.json`이 포함되어 있어 바로 Firebase를 초기화할 수 있습니다.
- iOS를 빌드하려면 Firebase 콘솔/FlutterFire CLI로 발급받은 `ios/Runner/GoogleService-Info.plist`를
  로컬에 추가해야 합니다(저장소에 커밋하지 않음). 파일이 없으면 앱 시작 시 오류 화면이 표시됩니다.
- 다국어 코드는 `lib/l10n/*.arb`에서 생성되며 `.dart_tool/flutter_gen`에 만들어집니다(커밋 대상 아님).
  생성 파일이 없으면 `flutter pub get` 또는 `flutter gen-l10n`을 실행하세요.

### 실행

```bash
flutter pub get          # 의존성 설치 (l10n 코드 생성 포함)
flutter analyze          # 정적 분석
flutter test             # 단위/위젯 테스트
flutter run              # 연결된 기기/에뮬레이터에서 앱 실행
```

#### API 키 설정

외부 API 키는 컴파일 타임에 `--dart-define`으로 주입하는 것을 권장합니다.

```bash
flutter run \
  --dart-define=KAKAO_REST_API_KEY=your_kakao_rest_api_key \
  --dart-define=DISASTER_API_KEY=your_safetydata_service_key
```

| 키 | 사용 서비스 | 발급처 |
| --- | --- | --- |
| `KAKAO_REST_API_KEY` | `KakaoApiService`, `KakaoTranslateService` | Kakao Developers > 내 애플리케이션 > REST API 키 |
| `DISASTER_API_KEY` | `DisasterApiService` (`serviceKey`) | 공공데이터포털 > 재난문자 서비스 활용신청 |

- 키가 비어 있으면 HTTP 요청을 보내지 않고 `ValidationError` 실패를 반환합니다.
- `DISASTER_API_KEY`는 URL 인코딩 여부와 무관하게 전달할 수 있으며, 서비스가 쿼리 구성 전에 원본 키로 정규화합니다.
- 저장소에는 로컬 개발용 기본 키가 남아 있으므로 운영 배포에서는 반드시 `--dart-define`으로 교체하고 키를 제한/회전하세요.
- 요청 로그에는 키가 포함된 전체 URL을 남기지 않고 엔드포인트와 상태 코드만 기록합니다.

## 프로젝트 구조

```
lib/
  core/                  # 계층 공통 기반 (Flutter 위젯에 의존하지 않는 순수 로직 우선)
    constants/           # 앱/저장소 키 상수 (AppConstants, StorageKeys)
    errors/              # 오류 모델(AppError)과 예외 매퍼(ErrorMapper)
    logging/             # 태그 기반 로깅 파사드(AppLogger)
    result/              # 성공/실패를 값으로 다루는 Result<T>
    state/               # 비동기 화면 상태 AsyncState<T>
    core.dart            # core 공개 API barrel
  l10n/                  # ARB 다국어 리소스 (ko/en)
  models/                # 도메인 모델
  screens/               # 화면 위젯
  services/              # API/외부 연동 서비스 + UserRepository (모든 공개 메서드는 Result 반환)
  utils/                 # 확장(extension) 유틸리티, 순수 입력 검증(validators.dart), 알림 병합(notification_feed.dart)
  widgets/               # 공용 위젯(AsyncStateView)
  main.dart              # 부트스트랩 + 루트 위젯
test/                    # 단위/위젯 테스트
  core/                  # AppError/ErrorMapper, Result, AsyncState
  models/                # Place/Review, BoardPost, NotificationItem, UserProfile, DocumentParsing
  services/              # 재난문자/카카오맵/번역 API 서비스
  screens/               # 로그인/마이페이지/지도(위치·필터) 테스트
  utils/                 # Validators, NotificationFeed, l10n 확장
  widgets/               # AsyncStateView, HotspotCard 위젯 테스트
  helpers/               # FakeUserRepository 등 테스트 대역
  widget_test.dart       # MyApp 시작 오류/로딩 화면 테스트
  main_app_test.dart     # MyApp 세션/로케일 저장 회귀 테스트
```

### 계층 규칙

1. `lib/core`는 다른 계층(`screens`/`services`/`models`)을 import 하지 않는다.
2. `services`는 외부 연동 결과를 `Result<T>`로 감싸 반환하고, 예외를 직접 던지지 않는다.
3. `screens`는 `AsyncState<T>`로 로딩/데이터/실패 상태를 명시적으로 분기한다.
4. 사용자에게 노출되는 오류 메시지는 `AppError.userMessage`를 사용한다.
5. 저장소 키/타임아웃 등 상수는 `lib/core/constants/app_constants.dart`에 모은다.
6. `models`는 `core`의 오류 타입(`ParsingError` 등)에만 의존하고 `screens`/`services`를 import 하지 않는다.

## 오류 처리 모델

모든 실패는 `AppError` 계층으로 표현합니다.

| 오류 타입 | `code` | 사용 상황 |
| --- | --- | --- |
| `NetworkError` | `network_timeout` / `network_error` | 요청 시간 초과 / 네트워크 단절·클라이언트 예외 |
| `ApiError` | `api_client_error` / `api_server_error` / `api_error` | HTTP 4xx / HTTP 5xx / HTTP 200 API 오류 응답·규약 위반 |
| `StorageError` | `storage_error` | SharedPreferences 등 로컬 저장소 접근 실패 |
| `AuthError` | `auth_error` | 로그인/인증 실패, 세션 만료 |
| `ValidationError` | `validation_error` | 사용자 입력·API 키 등 설정값 검증 실패 |
| `ParsingError` | `parsing_error` | 빈 응답, JSON 구조/날짜 등 데이터 파싱 실패 |
| `UnknownError` | `unknown_error` | 분류되지 않은 예외 |

- `ErrorMapper.toAppError(error, stackTrace: ...)`로 임의 예외를 `AppError`로 변환합니다.
- `Result.guard` / `Result.guardAsync`로 예외를 `Failure`로 변환할 수 있습니다.
- `Result.fold(onSuccess:, onFailure:)`로 실패 처리를 강제합니다.

## 서비스 API 계약과 오류 처리

`DisasterApiService`, `KakaoApiService`, `KakaoTranslateService`의 공개 메서드는
예외를 던지지 않고 `Future<Result<T>>`를 반환합니다.

### 공통 규칙

- **클라이언트 주입**: 테스트에서는 `http.Client`(`MockClient`)를 생성자로 주입하고,
  타임아웃은 생성자 인자로 짧게 지정할 수 있습니다. 주입하지 않으면 요청마다
  `http` 패키지가 클라이언트를 생성·종료하므로 호출자가 별도로 닫을 필요가 없습니다.
- **타임아웃**: 기본값은 `AppConstants.disasterApiTimeout`(15초),
  `AppConstants.kakaoApiTimeout`(10초)이며 초과 시 `NetworkError(isTimeout: true)`
  (`code: network_timeout`)를 반환합니다.
- **HTTP 상태 코드**: 200만 성공으로 처리합니다. 4xx는 `api_client_error`,
  5xx는 `api_server_error`를 가진 `ApiError`로 반환하며 `endpoint`와 `statusCode`를
  보관합니다. API 키가 포함된 쿼리 문자열은 `endpoint`에 저장하지 않습니다.
- **빈 응답/잘못된 페이로드**: 본문이 비어 있거나 JSON이 아니거나 필수 구조가
  빠진 경우 `ParsingError`(`code: parsing_error`)를 반환합니다.
- **네트워크 예외**: `ClientException`, 소켓 오류는 `NetworkError`
  (`code: network_error`)로 변환됩니다.

### 서비스별 경계 조건

| 서비스 | 성공 조건 | 실패/보정 동작 |
| --- | --- | --- |
| `DisasterApiService` | HTTP 200 + `header.resultCode` `00`(또는 헤더 없음) + `body` 목록 | `header.resultCode` `03`(NODATA)은 빈 목록 성공, 그 외 코드는 `ApiError`; 항목의 `SN`/`MSG_CN` 누락·타입 오류는 `ParsingError`; `CRT_DT` 파싱 실패는 경고 로그 후 현재 시각으로 대체 |
| `KakaoApiService` | HTTP 200 + `documents` 목록(페이지네이션 최대 45페이지) | `documents` 누락·비목록은 `ParsingError`; 개별 문서의 필수 필드/좌표(`x`,`y`)가 잘못되면 경고 후 건너뜀; 어느 페이지든 실패하면 부분 결과 없이 실패 반환 |
| `KakaoTranslateService` | HTTP 200 + `translated_text`에서 비어 있지 않은 문자열 추출 | 빈 텍스트/언어 코드는 요청 없이 `ValidationError`; 응답 구조 오류는 `ParsingError` |

### 번역 실패 시 대체 전략

- `translate()`는 실패 시 `Failure`를 그대로 반환합니다.
- `translateOrFallback(text, targetLanguage, {fallback})`는 화면에서 원문을 유지해야 할 때 사용합니다.
  - `ValidationError`(빈 텍스트, 잘못된 언어 코드, 빈 API 키)는 호출자 오류이므로 그대로 `Failure`를 반환합니다.
  - 네트워크/API/파싱 실패는 `AppLogger` 경고를 남기고 `fallback`(지정하지 않으면 원문 `text`)을
    `Success`로 반환합니다.

## 도메인 모델 (`lib/models/place.dart`)

`Place`와 `Review`는 Firestore 문서/외부 API 응답을 방어적으로 파싱합니다.

- `Place.fromJson(json, {id})`: 필수 필드(`id`, `name`, `latitude`, `longitude`, `category`, `subcategory`)가
  누락/공백이거나 타입이 다르면 `ParsingError`를 던집니다. 좌표는 유한한 숫자(또는 숫자 문자열)여야 하며
  위도 `[-90, 90]`, 경도 `[-180, 180]` 범위를 벗어나면 실패합니다.
- 선택 필드(`isEncrypted`, `isFree`, `isUserAdded`, `reviews`, `reports`)는 타입이 잘못되어도
  기본값으로 정규화하며, 손상된 리뷰 항목은 건너뜁니다.
- `Place.tryFromJson` / `Review.tryFromJson`은 예외 대신 `null`을 반환하므로 목록 로딩 경계에서 사용합니다.
- `toJson()`은 Firestore 저장 형식(`latitude`/`longitude` 평면 필드, `reviews` 배열)과 동일한 맵을 반환합니다.
- `reviews`/`reports`는 불변 목록이며, `Review.rating`은 `0~5`, `likes`는 `0` 이상으로 정규화됩니다.
- 파싱 실패는 `ParsingError(source: 'Place' | 'Review')`로 표현되어 `Result`/`AsyncState` 흐름과 일관됩니다.

## 로그인/회원가입 화면 (`lib/screens/loginScreen.dart`)

- 입력 검증 규칙은 `lib/utils/validators.dart`의 순수 함수로 분리되어 있습니다.
  - 로그인: ID/비밀번호가 비어 있으면(공백만 있는 값 포함) `idPasswordEmpty` 문구를 표시합니다.
  - 회원가입: 필수 값 누락(`allFieldsRequired`) → 비밀번호 확인 불일치(`passwordConfirmMismatch`)
    → 비밀번호 6자 미만(`passwordLengthWarning`) 순으로 검사합니다.
  - 입력값은 조회/저장 전에 앞뒤 공백을 제거(trim)합니다.
- 인증/저장은 `UserRepository`(`lib/services/user_repository.dart`)로 추상화되어 있으며
  화면 생성자로 주입할 수 있습니다(미지정 시 `FirestoreUserRepository` 사용).
- 제출 중에는 중복 요청을 막고(`_isSubmitting`), 버튼을 비활성화하며 로딩 인디케이터를 표시합니다.
- 저장소 조회 실패는 `AppError.userMessage`를 `loginError`/`signupError` 문구로 감싸 표시합니다.
- 인증 성공 시 `onLogin(id)` 호출 후 `HomeScreen`으로 교체 이동합니다(테스트에서는 `homeBuilder`로 대체).

## 마이페이지 (`lib/screens/myPageScreen.dart`)

- 프로필(닉네임/찜 목록) 상태는 `AsyncState<UserProfile?>`로 관리합니다.
  - 로딩: 프로필 탭 진행 바, 찜 목록 탭 로딩 인디케이터
  - 실패: `userDataLoadError` 문구와 재시도 버튼(`retryButton`)
  - 사용자 문서가 없는 경우: 오류 상태로 처리해 재시도를 유도
  - 찜 목록이 비어 있으면 `noFavoritesMessage` 빈 상태 문구 표시
- `UserRepository.watchProfile` 스트림으로 닉네임/찜 목록 실시간 변경을 반영하며,
  스트림 오류는 `realtimeDataError` 문구로 표시하고 이미 로드된 데이터는 유지합니다.
- 닉네임 검증(`Validators.validateNickname`): 공백만 있는 값은 `enterNicknamePrompt`,
  20자 초과는 `nicknameLengthWarning`. 저장 중에는 중복 요청을 막고 로딩 인디케이터를 표시합니다.
- 찜한 장소 이름 조회 결과는 캐시해 재빌드마다 재요청하지 않으며, 이름을 못 얻으면 장소 ID를 표시합니다.
- 로그아웃은 중복 실행을 막고 `LoginScreen`으로 교체 이동합니다.

## 앱 시작 흐름

1. `main()`이 `runZonedGuarded` 안에서 `_bootstrap()`을 실행합니다.
2. `WidgetsFlutterBinding.ensureInitialized()` 후 Firebase 초기화를 시도하고,
   실패하면 `AppError`를 `MyApp(bootstrapError: ...)`로 전달합니다.
3. `MyApp`은 `AsyncState<String?>`로 세션(로그인 사용자 ID)을 로드합니다.
   - 로딩 중: 로딩 화면
   - 사용자 없음: `LoginScreen`
   - 사용자 있음: `HomeScreen`
   - 실패: 오류 메시지 + 재시도 버튼
4. 로케일 변경은 `MyApp.of(context)?.setLocale(locale)`로 요청하고
   `StorageKeys.appLocale`에 저장합니다.

## 정적 분석 규칙

`analysis_options.yaml`은 `flutter_lints`를 기반으로 다음을 추가로 강제합니다.

- 비동기 안전성: `unawaited_futures`, `await_only_futures`, `cancel_subscriptions`, `close_sinks`
- 오류 처리: `empty_catches`, `avoid_empty_else`, `only_throw_errors`, `throw_in_finally`
- 일반 실수 방지: `always_declare_return_types`, `unnecessary_statements` 등
- `avoid_print`는 **오류**로 처리(디버그 출력 대신 `AppLogger` 사용)
- `missing_required_param` / `missing_return`은 경고가 아닌 **오류**로 처리

`strict-casts`/`strict-inference`/`strict-raw-types`는 `dynamic` 기반 JSON 접근을
정리한 뒤 별도 작업에서 검토하며, 현재는 비활성화 상태입니다.

## 테스트

```bash
flutter test                       # 전체 테스트
flutter test --coverage            # 전체 테스트 + coverage/lcov.info 생성 (gitignore 대상)
flutter test test/core             # core 계층 테스트만 실행
flutter test test/models           # 모델 테스트만 실행
flutter test test/services         # 서비스 계층 테스트만 실행
flutter test test/screens          # 화면 로직/위젯 테스트만 실행
flutter test test/utils            # 유틸리티 테스트만 실행
flutter test test/widgets          # 공용 위젯 테스트만 실행
flutter test test/widget_test.dart test/main_app_test.dart   # 앱 부트스트랩/세션/로케일 테스트
```

| 위치 | 검증 대상 |
| --- | --- |
| `test/core/` | `AppError`/`ErrorMapper`, `Result`(`guard`/`Map`/`fold`), `AsyncState` 경계 조건 |
| `test/models/` | `Place`/`Review`, `board_post`, `notification_item`, `user_profile`, `DocumentParsing`의 방어적 파싱·직렬화 |
| `test/services/` | 재난문자/카카오맵/번역 API의 성공 변환, HTTP 4xx/5xx, 빈 응답, 잘못된 JSON, 타임아웃, API 키 누락, 번역 대체 전략 |
| `test/screens/` | 로그인/회원가입·마이페이지 위젯 흐름, 위치 권한/좌표 폴백 및 `MapScreen` 장소 필터 |
| `test/utils/` | 입력 검증 규칙(trim/경계 길이), 알림 병합·페이지 계산, l10n 확장 대체 문구 |
| `test/widgets/` | `AsyncStateView` 상태 분기, `HotspotCard` 별점 보정/대체 문구 |
| `test/widget_test.dart`, `test/main_app_test.dart` | `MyApp` 시작 오류 화면, 로딩, 저장된 세션 유무, 로케일 저장/재기록 방지 |

테스트 작성 원칙:

- 네트워크/저장소/인증 의존성은 생성자로 주입합니다(`http.Client`, `UserRepository`,
  `SharedPreferences.setMockInitialValues`, `LocationService` 콜백).
- 위젯 테스트에서는 `FakeUserRepository`(`test/helpers/fake_user_repository.dart`)를 사용하고
  `LoginScreen`/`MyPageScreen`에 주입합니다. 기본 저장소는 제출 시점에만 생성되므로
  저장소를 주입하지 않은 화면도 초기 빌드에서 Firebase에 접근하지 않습니다.
- `MapScreen`/`HomeScreen`처럼 Firebase·Google Maps 플랫폼 채널에 의존하는 화면은
  위젯 렌더링 대신 순수 로직(`displayablePlaces`, `findPlaceById`, `LocationService`)을 검증합니다.
- 회귀 버그를 수정할 때는 실패를 재현하는 테스트를 먼저 추가하고 수정 후 전체 `flutter test`로 확인합니다.

`test/core`에는 오류 모델/매퍼, `Result`, `AsyncState`의 경계 조건 테스트가 있습니다.
`test/models/place_test.dart`에는 `Place`/`Review`의 정상 입력, 필수 필드 누락, 좌표 범위 초과,
타입 오류, 방어적 정규화, JSON 왕복 직렬화 테스트가 있습니다.
`test/services`에는 세 외부 API 서비스의 성공 변환, HTTP 4xx/5xx, 빈 응답, 잘못된 JSON/페이로드,
좌표 범위 보정, 페이지네이션 상한, 타임아웃, API 키 누락, 번역 대체 전략 테스트가 있습니다.
`test/utils/validators_test.dart`에는 로그인/회원가입/닉네임 검증 규칙(공백 trim, 경계 길이 포함) 테스트가 있습니다.
`test/models/user_profile_test.dart`에는 프로필 방어적 변환(누락/타입 오류/중복 제거/불변 목록) 테스트가 있습니다.
`test/screens/login_screen_test.dart`와 `test/screens/my_page_screen_test.dart`에는
`FakeUserRepository`(`test/helpers/fake_user_repository.dart`)를 주입한 위젯 테스트로
입력 검증 오류, 로딩/실패/빈 상태, 재시도, 중복 제출 방지, 화면 전환 흐름을 검증합니다.

## 지도 · Hotspot · 번역 견고성

- 위치 조회는 `lib/services/location_service.dart`의 `LocationService`로 분리되어 있습니다.
  - 위치 서비스 비활성화(`serviceDisabled`), 권한 거부(`permissionDenied`),
    영구 거부(`permissionDeniedForever`), 권한 상태 확인 불가/조회 실패(`unavailable`)를
    모두 예외 없이 `LocationResolution`으로 반환합니다.
  - 조회된 위도/경도가 `NaN`/무한대/허용 범위를 벗어나면 서울 시청 좌표
    (`LocationService.defaultFallbackPosition`)로 대체하고 `permissionGranted=false`로 표시합니다.
  - `MapScreen`은 결과 상태에 따라 `locationServiceDisabled` 등 안내 스낵바를 다음 프레임에
    표시하고, 지도에는 항상 유효한 좌표만 전달합니다.
- `MapScreen`(`lib/screens/mapScreen.dart`)의 비동기 콜백은 페이지 파괴 후 실행되지 않도록 보호합니다.
  - `_fetchData`, `_fetchCurrentUserNickname`, `_toggleFavorite`, 리뷰/장소 추가, 상세 바텀시트,
    카테고리 필터 시트는 `mounted`/`context.mounted` 확인 후에만 `setState`/`Navigator`/스낵바를 호출합니다.
  - 지도 컨트롤러 대기는 최대 `MapScreen.mapReadyTimeout`(10초)까지만 하고, 페이지가 사라지면 즉시 중단합니다.
  - Firestore 목록 필드(`favorites`, `reports` 등)는 리스트가 아니거나 비문자열 항목이 섞여도
    빈 목록으로 안전하게 읽고, 손상된 장소 문서/유효하지 않은 좌표의 장소는 건너뜁니다.
  - 마커 아이콘이 아직 준비되지 않았으면 기본 마커로 대체하며, 찜/리뷰/장소 저장 실패는
    `ErrorMapper`로 변환해 사용자 메시지로 안내합니다.
- `HotspotCard`(`lib/hotspotCard.dart`)는 `normalizeRating`/`formatRating`으로 별점을
  `0.0~5.0`으로 보정하고, 빈 제목/설명/리뷰는 로컬라이제이션 또는 상수 대체 문구로 표시합니다.
- `KakaoTranslateService`(`lib/services/kakao_translation_service.dart`)는
  - 번역할 텍스트/목표 언어 코드를 trim한 뒤 전송하고, 빈 값·공백 포함·형식 오류
    (예: `en_US`, `english!`)·최대 길이(`5,000`자) 초과를 `ValidationError`로 거부합니다.
  - 네트워크/HTTP/파싱 실패 시 `translateOrFallback`이 원문 또는 지정한 대체 문구를
    성공 값으로 반환하며, 대체 문구가 공백뿐이면 원문을 사용합니다.
  - 주입된 클라이언트가 없을 때는 요청 단위 임시 클라이언트를 생성하고 `finally`에서 닫습니다.

### 알려진 제한 사항

- 위치 권한/위치 서비스가 거부·비활성 상태이면 지도는 서울 시청 좌표에서 시작하며,
  사용자가 설정에서 권한을 바꾸기 전까지 자동으로 다시 요청하지 않습니다(재진입 시 재확인).
- `MapScreen` 위젯은 Firebase/Google Maps 플랫폼 채널에 의존하므로 위젯 렌더링 테스트 대신
  `test/screens/map_screen_test.dart`에서 위치 조회·장소 필터 등 순수 로직을 검증합니다.
- Kakao 번역 API는 한 번에 최대 5,000자까지만 요청하며, 목표 언어는 `^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})*$`
  형식만 허용합니다. 번역 실패 시 원문이 표시됩니다.
- Kakao REST API 키 기본값은 로컬 개발/데모용입니다. 운영 배포에서는
  `--dart-define=KAKAO_REST_API_KEY=...`로 반드시 주입해야 합니다.
- Firestore 동기화는 장소별 `get` 후 배치 쓰기 방식이라 장소 수가 많으면 초기 동기화가 느릴 수 있습니다.

## 문제 해결 (FAQ)

### `flutter` 명령을 찾을 수 없습니다

- Flutter SDK의 `bin` 디렉터리를 `PATH`에 추가한 뒤 터미널을 새로 여세요.
- `flutter --version`과 `flutter doctor -v`로 설치 상태를 확인합니다.

### `package:flutter_gen/gen_l10n/app_localizations.dart`를 찾을 수 없습니다

- 저장소 루트에서 `flutter pub get`을 실행하면 `generate: true` 설정에 따라 `lib/l10n/*.arb`에서
  번역 코드가 생성됩니다. 필요하면 `flutter gen-l10n`을 직접 실행하세요.
- ARB 키를 추가/수정했다면 `app_en.arb`와 `app_ko.arb`를 같은 키 집합·순서로 유지합니다.
- `.dart_tool/flutter_gen`은 커밋 대상이 아니므로 `flutter clean` 후에는 다시 `flutter pub get`을 실행해야 합니다.

### 앱 시작 시 "앱을 시작할 수 없습니다" 오류 화면이 표시됩니다

- Firebase 초기화 실패입니다. Android는 `android/app/google-services.json`, iOS는
  `ios/Runner/GoogleService-Info.plist`가 올바른 Firebase 프로젝트인지 확인하세요.
- 설정 파일을 교체한 뒤 `flutter clean && flutter pub get` 후 다시 실행합니다.
- 오류 화면의 재시도 버튼은 Firebase 초기화와 세션 읽기를 다시 시도합니다.

### API 호출이 `validation_error` 또는 401/403으로 실패합니다

- `KAKAO_REST_API_KEY`, `DISASTER_API_KEY`가 `--dart-define`으로 주입되었는지 확인하세요.
- `DISASTER_API_KEY`는 URL 인코딩된 값과 원본 값 모두 전달할 수 있으며, 서비스가 쿼리 구성 전에 정규화합니다.
- 공공데이터포털에서 재난문자 서비스 활용신청이 승인되었는지 확인합니다.
- 요청 로그에는 엔드포인트와 상태 코드만 남으므로 키 값 자체는 로그에서 확인할 수 없습니다.

### 지도가 현재 위치가 아닌 서울 시청에서 시작합니다

- 위치 서비스가 꺼져 있거나 권한이 거부/영구 거부된 경우의 정상 폴백 동작입니다.
- 기기 설정에서 위치 서비스와 앱 위치 권한을 허용한 뒤 지도 화면에 다시 진입하세요.

### `flutter test`에서 `MissingPluginException` 또는 Firebase 오류가 발생합니다

- 단위/위젯 테스트에서는 플랫폼 채널(`google_maps_flutter`, `geolocator`, Firebase 플러그인)을
  사용할 수 없습니다. `http.Client`, `UserRepository`, 위치 조회 콜백을 테스트 대역으로 주입하세요.
- `SharedPreferences`를 쓰는 테스트는 `TestWidgetsFlutterBinding.ensureInitialized()` 후
  `SharedPreferences.setMockInitialValues(...)`로 초기화합니다.

### `flutter analyze`에서 `strict-casts` 관련 경고가 보이지 않습니다

- `analysis_options.yaml`에서 `strict-casts`/`strict-inference`/`strict-raw-types`는
  현재 명시적으로 비활성화되어 있습니다. `avoid_print`, `unawaited_futures`, `empty_catches`,
  `missing_required_param`, `missing_return` 등은 활성화되어 있습니다.

### `untranslated_messages.txt`가 보이거나 번역 키 누락이 감지됩니다

- `flutter gen-l10n`이 생성하는 리포트 파일이며 `.gitignore`에 등록되어 있습니다(커밋하지 않음).
- 파일 내용이 `{}`가 아니면 `app_en.arb`/`app_ko.arb`의 키 누락을 의미하므로 두 파일을 맞춘 뒤 다시 생성하세요.

### 빌드나 테스트가 이전 상태를 물고 있습니다

```bash
flutter clean
flutter pub get
flutter analyze
flutter test
```

## 품질 점검 체크리스트

릴리스/PR 전에 아래 명령을 순서대로 실행합니다.

```bash
flutter pub get
flutter analyze
flutter test
flutter test --coverage   # 선택: coverage/lcov.info 생성 (gitignore 대상)
git status --short        # 생성 산출물/로컬 설정 파일이 섞이지 않았는지 확인
```

- `flutter analyze`: 오류/경고 0건 유지 (`avoid_print`, `unawaited_futures`, `empty_catches` 등 강제)
- `flutter test`: 전체 테스트 통과, 실패 시 재현 테스트를 먼저 추가
- `lib/l10n/app_en.arb`와 `lib/l10n/app_ko.arb` 키 집합/순서 일치 확인
- `untranslated_messages.txt`는 생성 산출물이므로 커밋하지 않음

## 변경 이력

자세한 변경 사항은 [CHANGELOG.md](CHANGELOG.md)를 참고하세요.
