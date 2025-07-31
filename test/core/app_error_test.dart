import 'package:app_for_traveler/core/core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppError', () {
    test('code와 userMessage 기본값을 제공한다', () {
      const NetworkError network = NetworkError(message: '연결 실패');
      const ApiError api = ApiError(message: '서버 오류', statusCode: 404);
      const StorageError storage = StorageError(message: '저장 실패', key: 'k');
      const AuthError auth = AuthError(message: '로그인 실패', reason: 'invalid_credentials');
      const ValidationError validation = ValidationError(message: '아이디 필요', field: 'id');
      const ParsingError parsing = ParsingError(message: '파싱 실패', source: 'disaster');
      const UnknownError unknown = UnknownError(message: '알 수 없음');

      expect(network.code, 'network_error');
      expect(api.code, 'api_client_error');
      expect(storage.code, 'storage_error');
      expect(auth.code, 'auth_error');
      expect(validation.code, 'validation_error');
      expect(parsing.code, 'parsing_error');
      expect(unknown.code, 'unknown_error');

      expect(network.userMessage, isNot('연결 실패'));
      expect(validation.userMessage, '아이디 필요');
      expect(auth.userMessage, '로그인 실패');
    });

    test('Http 상태 코드에 따라 ApiError code가 달라진다', () {
      expect(const ApiError(message: 'm', statusCode: 500).code, 'api_server_error');
      expect(const ApiError(message: 'm', statusCode: 503).code, 'api_server_error');
      expect(const ApiError(message: 'm', statusCode: 401).code, 'api_client_error');
      expect(const ApiError(message: 'm').code, 'api_error');
    });

    test('시간 초과 NetworkError는 별도 code와 메시지를 가진다', () {
      const NetworkError timeout = NetworkError(
        message: '시간 초과',
        isTimeout: true,
      );

      expect(timeout.code, 'network_timeout');
      expect(timeout.userMessage, contains('시간'));
      expect(const NetworkError(message: 'm').code, 'network_error');
    });

    test('toString은 타입, 코드, 메시지와 cause를 포함한다', () {
      final UnknownError error = UnknownError(
        message: '예상 밖 오류',
        cause: StateError('원인'),
      );

      expect(error.toString(), contains('UnknownError'));
      expect(error.toString(), contains('unknown_error'));
      expect(error.toString(), contains('예상 밖 오류'));
      expect(error.toString(), contains('원인'));
    });

    test('withStackTrace는 기존 정보를 유지하고 스택 트레이스를 보강한다', () {
      final StackTrace stackTrace = StackTrace.current;
      final AppError base = const ApiError(
        message: '서버 오류',
        statusCode: 500,
        endpoint: '/disaster',
      );

      final AppError updated = base.withStackTrace(stackTrace);

      expect(updated, isA<ApiError>());
      expect(updated.stackTrace, same(stackTrace));
      expect(updated.message, '서버 오류');
      expect(updated.cause, isNull);
      expect((updated as ApiError).statusCode, 500);
      expect(updated.endpoint, '/disaster');
    });

    test('동일한 스택 트레이스가 이미 있으면 덮어쓰지 않는다', () {
      final StackTrace first = StackTrace.current;
      final AppError base = UnknownError(message: 'm', stackTrace: first);

      expect(base.withStackTrace(StackTrace.current).stackTrace, same(first));
    });

    test('sealed 타입이므로 패턴 매칭으로 모든 오류를 분기할 수 있다', () {
      String describe(AppError error) => switch (error) {
            NetworkError() => 'network',
            ApiError() => 'api',
            StorageError() => 'storage',
            AuthError() => 'auth',
            ValidationError() => 'validation',
            ParsingError() => 'parsing',
            UnknownError() => 'unknown',
          };

      expect(describe(const NetworkError(message: 'm')), 'network');
      expect(describe(const ApiError(message: 'm')), 'api');
      expect(describe(const StorageError(message: 'm')), 'storage');
      expect(describe(const AuthError(message: 'm')), 'auth');
      expect(describe(const ValidationError(message: 'm')), 'validation');
      expect(describe(const ParsingError(message: 'm')), 'parsing');
      expect(describe(const UnknownError(message: 'm')), 'unknown');
    });
  });
}
