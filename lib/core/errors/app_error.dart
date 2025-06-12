/// 애플리케이션 전역에서 사용하는 오류 모델.
///
/// 모든 계층(서비스/저장소/화면)은 [AppError]로 실패를 표현하고,
/// `Result`/`AsyncState`와 함께 사용해 예외를 값으로 다룬다.
/// 덕분에 호출자는 실패를 명시적으로 처리할 수 있고 테스트도 쉬워진다.
sealed class AppError implements Exception {
  const AppError({
    required this.message,
    this.cause,
    this.stackTrace,
  });

  /// 개발자/로그용 상세 메시지.
  final String message;

  /// 원본 예외 또는 하위 오류.
  final Object? cause;

  /// 원본 예외의 스택 트레이스.
  final StackTrace? stackTrace;

  /// 로깅/텔레메트리에서 사용하는 분류 코드.
  String get code;

  /// 사용자에게 그대로 노출 가능한 메시지. 기본값은 [message].
  String get userMessage => message;

  /// 동일한 오류 정보를 유지한 채 스택 트레이스만 보강한다.
  AppError withStackTrace(StackTrace? stackTrace);

  @override
  String toString() {
    final StringBuffer buffer = StringBuffer('$runtimeType($code): $message');
    if (cause != null) {
      buffer.write(' | cause: $cause');
    }
    return buffer.toString();
  }
}

/// 네트워크 단절, DNS 실패, 요청 시간 초과 등 연결 계층의 오류.
final class NetworkError extends AppError {
  const NetworkError({
    required super.message,
    super.cause,
    super.stackTrace,
    this.isTimeout = false,
    this.statusCode,
  });

  /// 시간 초과로 인한 실패 여부.
  final bool isTimeout;

  /// HTTP 응답 상태 코드(있는 경우).
  final int? statusCode;

  @override
  String get code => isTimeout ? 'network_timeout' : 'network_error';

  @override
  String get userMessage => isTimeout
      ? '요청 시간이 초과되었습니다. 잠시 후 다시 시도해 주세요.'
      : '네트워크 연결을 확인한 뒤 다시 시도해 주세요.';

  @override
  AppError withStackTrace(StackTrace? stackTrace) => NetworkError(
        message: message,
        cause: cause,
        stackTrace: stackTrace ?? this.stackTrace,
        isTimeout: isTimeout,
        statusCode: statusCode,
      );
}

/// 원격 API가 오류 응답을 반환했거나 호출 규약을 위반한 경우.
final class ApiError extends AppError {
  const ApiError({
    required super.message,
    super.cause,
    super.stackTrace,
    this.statusCode,
    this.endpoint,
  });

  /// HTTP 상태 코드.
  final int? statusCode;

  /// 호출한 엔드포인트(로깅용, 민감 정보는 제외해야 한다).
  final String? endpoint;

  @override
  String get code {
    final int? status = statusCode;
    if (status == null) return 'api_error';
    if (status >= 500) return 'api_server_error';
    if (status >= 400) return 'api_client_error';
    return 'api_error';
  }

  @override
  String get userMessage => '서버와 통신하는 중 문제가 발생했습니다.';

  @override
  AppError withStackTrace(StackTrace? stackTrace) => ApiError(
        message: message,
        cause: cause,
        stackTrace: stackTrace ?? this.stackTrace,
        statusCode: statusCode,
        endpoint: endpoint,
      );
}

/// 로컬 저장소(SharedPreferences 등) 읽기/쓰기 실패.
final class StorageError extends AppError {
  const StorageError({
    required super.message,
    super.cause,
    super.stackTrace,
    this.key,
  });

  /// 접근에 실패한 저장소 키.
  final String? key;

  @override
  String get code => 'storage_error';

  @override
  String get userMessage => '기기 저장소에 접근하지 못했습니다.';

  @override
  AppError withStackTrace(StackTrace? stackTrace) => StorageError(
        message: message,
        cause: cause,
        stackTrace: stackTrace ?? this.stackTrace,
        key: key,
      );
}

/// 인증/인가 실패(로그인 실패, 세션 만료 등).
final class AuthError extends AppError {
  const AuthError({
    required super.message,
    super.cause,
    super.stackTrace,
    this.reason,
  });

  /// 인증 실패 사유 코드(예: `invalid_credentials`).
  final String? reason;

  @override
  String get code => 'auth_error';

  @override
  String get userMessage => message;

  @override
  AppError withStackTrace(StackTrace? stackTrace) => AuthError(
        message: message,
        cause: cause,
        stackTrace: stackTrace ?? this.stackTrace,
        reason: reason,
      );
}

/// 사용자 입력이 규칙을 만족하지 못한 경우.
final class ValidationError extends AppError {
  const ValidationError({
    required super.message,
    super.cause,
    super.stackTrace,
    this.field,
  });

  /// 문제가 발생한 입력 필드 이름.
  final String? field;

  @override
  String get code => 'validation_error';

  @override
  String get userMessage => message;

  @override
  AppError withStackTrace(StackTrace? stackTrace) => ValidationError(
        message: message,
        cause: cause,
        stackTrace: stackTrace ?? this.stackTrace,
        field: field,
      );
}

/// 응답/문서 파싱 실패(JSON 구조 불일치, 날짜 형식 오류 등).
final class ParsingError extends AppError {
  const ParsingError({
    required super.message,
    super.cause,
    super.stackTrace,
    this.source,
  });

  /// 파싱하려던 대상(예: `disaster_messages`).
  final String? source;

  @override
  String get code => 'parsing_error';

  @override
  String get userMessage => '데이터를 해석하지 못했습니다.';

  @override
  AppError withStackTrace(StackTrace? stackTrace) => ParsingError(
        message: message,
        cause: cause,
        stackTrace: stackTrace ?? this.stackTrace,
        source: source,
      );
}

/// 분류되지 않은 예상 밖의 오류.
final class UnknownError extends AppError {
  const UnknownError({
    required super.message,
    super.cause,
    super.stackTrace,
  });

  @override
  String get code => 'unknown_error';

  @override
  String get userMessage => '알 수 없는 오류가 발생했습니다.';

  @override
  AppError withStackTrace(StackTrace? stackTrace) => UnknownError(
        message: message,
        cause: cause,
        stackTrace: stackTrace ?? this.stackTrace,
      );
}
