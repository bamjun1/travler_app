# Changelog

이 프로젝트의 주요 변경 사항을 기록합니다.
형식은 [Keep a Changelog](https://keepachangelog.com/ko/1.1.0/)를 따르며,
버전 규칙은 [Semantic Versioning](https://semver.org/lang/ko/)을 사용합니다.

## [Unreleased]

### Added

- `lib/core` 계층 신설
  - `core/errors/app_error.dart`: `AppError` 계층(`NetworkError`, `ApiError`, `StorageError`, `AuthError`, `ValidationError`, `ParsingError`, `UnknownError`)
  - `core/errors/error_mapper.dart`: 임의 예외를 `AppError`로 변환하는 `ErrorMapper`
  - `core/result/result.dart`: 성공/실패를 값으로 다루는 `Result<T>`(`Success`, `Failure`, `guard`, `guardAsync`)
  - `core/state/async_state.dart`: 화면 상태 모델 `AsyncState<T>`(`AsyncIdle`, `AsyncLoading`, `AsyncData`, `AsyncFailure`)
  - `core/constants/app_constants.dart`: `AppConstants`/`StorageKeys` 상수 모음
  - `core/logging/app_logger.dart`: 태그 기반 로깅 파사드 `AppLogger`
  - `core/core.dart`: core 공개 API barrel
- `test/core` 단위 테스트 추가 (`AppError`/`ErrorMapper`, `Result`, `AsyncState`)
- `lib/models/place.dart` 방어적 JSON 파싱/직렬화 도입
  - `Place.fromJson` / `Place.toJson` / `Place.tryFromJson`
  - `Review.fromJson` / `Review.toJson` / `Review.tryFromJson`
  - 필수 필드(`id`, `name`, `latitude`, `longitude`, `category`, `subcategory`) 누락·공백·타입 오류 검증
  - 위도 `[-90, 90]` / 경도 `[-180, 180]` 범위 및 유한값 검증
  - 선택 필드(`isEncrypted`, `isFree`, `isUserAdded`, `reviews`, `reports`) 기본값 정규화와 손상된 리뷰 항목 건너뛰기
  - `reviews`/`reports` 불변 목록화, `Review.rating`(`0~5`)·`likes`(`0` 이상) 정규화
- `test/models/place_test.dart` 단위 테스트 추가
  - 정상 입력, 필수 필드 누락, 좌표 범위 초과, 잘못된 타입, `tryFromJson`, `toJson` 왕복 직렬화 검증
- 외부 API 서비스 테스트 추가 (`test/services/`)
  - `disaster_api_service_test.dart`: 응답 변환, 헤더 오류 코드/NODATA, HTTP 4xx/5xx, 빈 응답, 잘못된 JSON/항목, API 키 누락, 타임아웃, 클라이언트 예외
  - `kakao_api_service_test.dart`: 카테고리 페이지네이션, 키워드 인코딩, 손상 문서 건너뛰기, 최대 45페이지 상한, 페이지 실패 시 전체 실패, HTTP 오류, 타임아웃
  - `kakao_translation_service_test.dart`: 번역문 추출, 입력 검증, HTTP 오류, 빈 응답/구조 오류, 타임아웃, `translateOrFallback` 대체 및 검증 오류 전파
- API 키 컴파일 타임 주입 지원: `KAKAO_REST_API_KEY`, `DISASTER_API_KEY` (`--dart-define`)
- 로그인/마이페이지 입력 검증·상태 관리 강화
  - `lib/utils/validators.dart`: 로그인/회원가입/닉네임 검증 순수 함수(`Validators`, `AuthValidationError`, `NicknameValidationError`)
  - `lib/models/user_profile.dart`: `UserProfile`(방어적 문서 변환, 찜 목록 중복 제거/불변화), `UserCredentials`
  - `lib/services/user_repository.dart`: `UserRepository` 계약과 `FirestoreUserRepository` 구현(모든 결과를 `Result`로 반환)
  - `test/utils/validators_test.dart`, `test/models/user_profile_test.dart` 단위 테스트 추가
  - `test/screens/login_screen_test.dart`, `test/screens/my_page_screen_test.dart` 위젯 테스트 및 `test/helpers/fake_user_repository.dart` 추가
  - i18n 키 `nicknameLengthWarning`, `retryButton` 추가(ko/en)
- README에 프로젝트 구조, 계층 규칙, 오류 처리 모델(오류 코드 포함), 서비스 API 계약/타임아웃/번역 대체 전략, 앱 시작 흐름, 정적 분석 규칙 문서화
- CHANGELOG 파일 도입
- 지도/위치 조회 견고성 및 테스트
  - `lib/services/location_service.dart`: `LocationService`/`LocationResolution`/`LocationCoordinates` 추가
    - 위치 서비스 비활성, 권한 거부/영구 거부, 권한 상태 판단 불가, 조회 예외 처리와 대체 좌표 폴백
    - `NaN`/무한대/범위 초과 좌표 검증 및 기본 좌표(서울 시청) 사용
  - `test/screens/map_screen_test.dart`: 위치 권한/좌표 오류 폴백, `MapScreen.displayablePlaces`/`findPlaceById` 단위 테스트
  - `lib/models/place.dart`: `Place.isValidCoordinate`/`isValidLocation`/`hasValidLocation`, `Place.averageRating` 추가 및 테스트 보강
  - `lib/hotspotCard.dart`: `formatRating` 추가 및 `-0.0`/무한대 별점 보정, `test/widgets/hotspot_card_test.dart` 테스트 보강
  - `lib/services/kakao_translation_service.dart`: 최대 길이(5,000자)·목표 언어 코드 형식 검증, 공백 대체 문구 처리 및 테스트 보강
  - `README.md`: 지도/Hotspot/번역 견고성 규칙과 알려진 제한 사항 문서화
- 도메인 모델/유틸리티 방어 로직 및 테스트 보강
  - `lib/models/document_parsing.dart`: Firestore 문서 값 방어적 추출 헬퍼(`DocumentParsing`)
  - `lib/models/board_post.dart`: `BoardPost` 방어적 문서 변환/`tryParse`, `test/models/board_post_test.dart`
  - `lib/models/notification_item.dart`: `NotificationItem`/`NotificationType` 정규화와 중복 제거 키, `test/models/notification_item_test.dart`
  - `lib/utils/notification_feed.dart`: `NotificationFeed` 병합·중복 제거·페이지 크기 보정/슬라이스, `test/utils/notification_feed_test.dart`
  - `lib/utils/app_localizations_extension.dart`: `context.l10n`/`context.l10nOr`와 카테고리 번역 키 대체, `test/utils/app_localizations_extension_test.dart`
  - `lib/widgets/async_state_view.dart`: `AsyncStateView` 공용 상태 분기 위젯, `test/widgets/async_state_view_test.dart`
- 앱 시작/회귀 테스트 보강 `(2026-12-18, 마일스톤 8)`
  - `test/main_app_test.dart`: 세션 없음 → 로그인 화면 전환, `setLocale` 로케일 저장, 동일 로케일 재저장 방지, 시작 오류 화면 유지 검증
  - `test/screens/login_screen_test.dart`: 저장소 미주입 시 초기 빌드에서 Firebase에 접근하지 않는 회귀 테스트 추가
  - `test/widget_test.dart`: 시작 오류 화면/세션 로딩 화면 검증
- 문서/저장소 정리 `(2026-12-18, 마일스톤 8)`
  - `README.md`: 환경 준비, 실행/테스트 명령, 테스트 디렉터리별 검증 범위, 문제 해결(FAQ), 품질 점검 체크리스트 추가
  - `CHANGELOG.md`: 누락된 모델/유틸리티/위젯 변경 사항과 마일스톤 8 변경 사항 정리
  - `.gitignore`: `coverage/`, `lcov.info`, `untranslated_messages.txt`, `.fvm/` 추가

### Changed

- `lib/screens/mapScreen.dart` 지도 화면 콜백/오류 처리 보강
  - 위치 조회를 `LocationService`에 위임하고 권한/서비스/좌표 오류 안내 스낵바 추가
  - 페이지 파괴 후 `setState`/`Navigator`/스낵바 호출 방지를 위해 `mounted`/`context.mounted` 검사 및 `_safeSetState` 도입
  - 지도 컨트롤러 대기 상한(`mapReadyTimeout`)과 중단 조건 추가, `dispose`에서 컨트롤러 정리
  - Firestore 목록 필드 방어적 파싱, 손상 문서/무효 좌표 장소 제외, 마커 아이콘 null 폴백
  - 찜/리뷰/장소 추가 실패를 `ErrorMapper` 기반 메시지로 안내하고 빈 리뷰/장소 이름 입력 차단
- `lib/services/kakao_api_service.dart`
  - 장소 좌표 검증을 `Place.isValidCoordinate`로 통합
  - 주입 클라이언트가 없을 때 임시 `http.Client`를 생성하고 `finally`에서 종료
- `lib/services/kakao_translation_service.dart`
  - 번역 텍스트/목표 언어 trim 후 전송, 임시 `http.Client` 생성 시 `finally`에서 종료
- `lib/screens/loginScreen.dart`
  - 입력 검증을 `Validators`로 분리하고 로그인/회원가입/모드 전환 흐름을 정리
  - `UserRepository` 주입 지원(미지정 시 Firestore 구현), `homeBuilder`로 이동 대상 화면 주입 가능
  - 제출 중 중복 요청 방지(`_isSubmitting`), 버튼 비활성화·로딩 인디케이터 표시, 컨트롤러 dispose 추가
  - 저장소 실패 시 원시 예외 문자열 대신 `AppError.userMessage` 기반 오류 문구 표시
- `lib/screens/myPageScreen.dart`
  - 프로필 상태를 `AsyncState<UserProfile?>`로 관리하고 로딩/실패(재시도)/빈 찜 목록 상태 분기 추가
  - Firestore 직접 접근을 `UserRepository`로 대체(테스트에서 주입 가능)
  - 실시간 스트림 오류를 상태로 보관해 오류 문구 표시, 이미 로드된 데이터는 유지
  - 닉네임 검증(`Validators.validateNickname`, 20자 제한)과 저장 중 중복 요청 방지·로딩 표시 추가
  - 장소 이름 조회 결과를 캐시해 재빌드마다 재요청하지 않도록 변경
- `lib/services/disaster_api_service.dart`, `lib/services/kakao_api_service.dart`, `lib/services/kakao_translation_service.dart` 서비스 계층 통합 정리
  - 모든 공개 조회 메서드가 `Future<Result<T>>`를 반환하도록 변경하고 예외 전파 제거
  - 생성자로 `http.Client`/타임아웃/API 키/시계 주입 가능하도록 변경(테스트 용이성 확보)
  - 요청 타임아웃(`AppConstants.disasterApiTimeout`, `AppConstants.kakaoApiTimeout`)과 HTTP 상태 코드 검증 추가
  - 빈 응답, 잘못된 JSON, 필수 필드/타입 오류를 `ParsingError`로 정규화
  - 재난문자는 `header.resultCode` 검증(`03`은 빈 목록 성공, 오류 코드는 `ApiError`) 및 `CRT_DT` 파싱 실패 시 경고 후 현재 시각 대체
  - 카카오맵은 잘못된 문서 항목을 경고 후 건너뛰고, 페이지 실패 시 부분 결과 대신 전체 실패 반환, 최대 페이지 상한 적용
  - 번역 서비스에 `translateOrFallback` 대체 전략 추가(검증 오류 외 실패는 원문/지정 텍스트로 대체)
  - `print` 기반 로그를 `AppLogger`로 교체
  - 재난문자 `serviceKey`가 URL 인코딩된 형태로 전달돼도 원본 키로 정규화
- `lib/core/constants/app_constants.dart`
  - `disasterApiTimeout`, `kakaoApiTimeout`, `kakaoMaxPage` 상수 추가
- `lib/screens/homeScreen.dart`, `lib/screens/mapScreen.dart`
  - `DisasterApiService`/`KakaoApiService`의 `Result` 반환에 맞춰 성공/실패 분기 처리
  - 지도 장소 동기화는 `_fetchAndSyncPlaces` 헬퍼로 통합하고, 실패 시 `ErrorMapper`로 변환한 `userMessage`를 스낵바에 표시하며 동기화 완료 플래그를 저장하지 않도록 변경
- `lib/main.dart` 부트스트랩/세션 로딩 리팩터링
  - `runZonedGuarded`로 전역 오류 로깅
  - Firebase 초기화를 `Result.guardAsync`로 감싸 실패 시 오류 화면 + 재시도 제공
  - 세션 상태를 `AsyncState<String?>`로 관리(로딩/로그인/홈/오류 분기)
  - 저장소 접근을 `Result` + `StorageError`로 래핑하고 저장소 키를 `StorageKeys` 상수로 대체
  - `MyApp.of(context)`가 공개 인터페이스 `LocaleController`를 반환하도록 변경
- `lib/screens/mapScreen.dart`, `lib/screens/homeScreen.dart`의 Firestore 장소/리뷰 파싱을
  `Place.tryFromJson` / `Review.tryFromJson`으로 전환
  - 손상된 장소 문서는 건너뛰고 `AppLogger`로 경고를 남겨 전체 데이터 로딩이 실패하지 않도록 개선
  - 리뷰 항목의 타입 캐스팅 예외(`TypeError`) 제거
- `analysis_options.yaml` lint 강화
  - 오류 처리/비동기 안전성/일반 실수 방지 규칙 추가
  - `missing_required_param`, `missing_return`을 오류로 승격, 생성 코드/`lib/l10n` 분석 제외
- `analysis_options.yaml` `avoid_print`를 오류로 승격하고 strict 옵션 비활성화 사유 주석 정리 `(2026-12-18, 마일스톤 8)`
- `lib/screens/loginScreen.dart` 기본 `FirestoreUserRepository`를 `initState`가 아닌 실제 조회/저장 시점에 지연 생성해 초기 빌드가 Firebase 초기화에 의존하지 않도록 변경 `(2026-12-18, 마일스톤 8)`

### Fixed

- Firebase 초기화 실패 시 앱이 아무 예외 처리 없이 종료되던 문제
- 저장소 접근 실패 시 처리되지 않은 예외가 화면까지 전파되던 문제
- 카카오맵 API 오류/타임아웃이 빈 목록으로 조용히 처리되어 동기화가 완료로 오인되던 문제
- 재난문자 API의 빈 응답/잘못된 JSON/항목 누락 시 원시 예외가 화면으로 전파되던 문제
- 번역 API의 빈 응답/`translated_text` 누락 시 `RangeError`/`TypeError` 등 원시 예외가 발생하던 문제
- 로그인 화면에서 제출 버튼을 연속으로 눌러 요청이 중복 전송되던 문제
- 마이페이지에서 사용자 문서가 없거나 실시간 스트림이 실패하면 오류 표시 없이 무시되던 문제
- 로그인/마이페이지 화면 종료 시 `TextEditingController`가 해제되지 않던 문제

### Removed

- 추적 중이던 `gen-l10n` 생성 리포트 `untranslated_messages.txt` 삭제 및 `.gitignore` 등록 `(2026-12-18, 마일스톤 8)`

## [1.0.0] - 2025-08-11

### Added

- Flutter 기반 여행자 앱 초기 버전
  - 지도 기반 편의시설 검색, 커뮤니티 보드, 재난문자/댓글 알림, 마이페이지
  - Firebase 인증/저장소 연동, 한국어/영어 다국어 지원
