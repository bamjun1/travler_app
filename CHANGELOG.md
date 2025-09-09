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
- README에 프로젝트 구조, 계층 규칙, 오류 처리 모델, 앱 시작 흐름, 정적 분석 규칙 문서화
- CHANGELOG 파일 도입

### Changed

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

### Fixed

- Firebase 초기화 실패 시 앱이 아무 예외 처리 없이 종료되던 문제
- 저장소 접근 실패 시 처리되지 않은 예외가 화면까지 전파되던 문제

## [1.0.0] - 2025-08-11

### Added

- Flutter 기반 여행자 앱 초기 버전
  - 지도 기반 편의시설 검색, 커뮤니티 보드, 재난문자/댓글 알림, 마이페이지
  - Firebase 인증/저장소 연동, 한국어/영어 다국어 지원
