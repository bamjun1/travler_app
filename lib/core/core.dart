/// `lib/core` 공개 API 진입점(barrel file).
///
/// 화면/서비스 계층은 개별 파일 경로 대신 이 파일을 import 해
/// 코어 타입을 한 곳에서 관리한다.
library;

export 'constants/app_constants.dart';
export 'errors/app_error.dart';
export 'errors/error_mapper.dart';
export 'logging/app_logger.dart';
export 'result/result.dart';
export 'state/async_state.dart';
