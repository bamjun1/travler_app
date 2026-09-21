import 'dart:convert';

import 'package:app_for_traveler/core/core.dart';
import 'package:http/http.dart' as http;

/// Kakao 번역 API를 호출하는 서비스.
///
/// 번역 실패는 [Result] 실패 값으로 반환한다. 화면에서 원문 유지가 필요한
/// 경우 [translateOrFallback]을 사용하면 검증 오류를 제외한 실패에서
/// 원문 또는 지정한 대체 텍스트를 성공 값으로 돌려받을 수 있다.
class KakaoTranslateService {
  KakaoTranslateService({
    http.Client? client,
    Duration timeout = AppConstants.kakaoApiTimeout,
    String? apiKey,
  })  : _client = client,
        _timeout = timeout,
        _apiKey = apiKey ?? kakaoApiKey;

  /// 컴파일 타임에 `--dart-define=KAKAO_REST_API_KEY=...`로 주입 가능한 REST API 키.
  ///
  /// 기본값은 로컬 개발/데모용이며 운영 배포에서는 반드시 주입해야 한다.
  static const String kakaoApiKey = String.fromEnvironment(
    'KAKAO_REST_API_KEY',
    defaultValue: '008935e7ada68384e86fbd19dcb8fc10',
  );

  static const String translateUrl =
      'https://dapi.kakao.com/v2/translation/translate';

  /// 한 번에 번역 요청할 수 있는 최대 문자 수.
  static const int maxTextLength = 5000;

  /// 허용되는 목표 언어 코드 형식(예: `en`, `zh-TW`).
  static final RegExp _targetLanguagePattern =
      RegExp(r'^[A-Za-z]{2,3}(?:-[A-Za-z0-9]{2,8})*

  static final AppLogger _logger =
      AppLogger.forTag('KakaoTranslateService');

  /// 주입된 클라이언트가 없으면 요청마다 `http` 패키지가 클라이언트를 생성/종료한다.
  final http.Client? _client;
  final Duration _timeout;
  final String _apiKey;

  /// [text]를 [targetLanguage]로 번역한 결과를 반환한다.
  ///
  /// 빈 텍스트/목표 언어는 [ValidationError], HTTP 오류는 [ApiError],
  /// 빈 응답/잘못된 JSON/번역문 누락은 [ParsingError], 네트워크 오류와
  /// 시간 초과는 [NetworkError] 실패로 반환한다.
  Future<Result<String>> translate(String text, String targetLanguage) {
    return Result.guardAsync<String>(() async {
      final String restApiKey = _apiKey.trim();
      if (restApiKey.isEmpty) {
        throw const ValidationError(
          message: 'Kakao REST API 키가 설정되지 않았습니다.',
          field: 'apiKey',
        );
      }
      if (text.trim().isEmpty) {
        throw const ValidationError(
          message: '번역할 텍스트가 비어 있습니다.',
          field: 'query',
        );
      }
      final String normalizedText = text.trim();
      if (normalizedText.length > maxTextLength) {
        throw ValidationError(
          message: '번역할 텍스트가 최대 길이($maxTextLength자)를 초과했습니다.',
          field: 'query',
        );
      }

      final String normalizedTarget = targetLanguage.trim();
      if (normalizedTarget.isEmpty) {
        throw const ValidationError(
          message: '목표 언어 코드가 비어 있습니다.',
          field: 'target_lang',
        );
      }
      if (!_targetLanguagePattern.hasMatch(normalizedTarget)) {
        throw const ValidationError(
          message: '목표 언어 코드 형식이 올바르지 않습니다.',
          field: 'target_lang',
        );
      }

      final http.Response response = await _post(
        Uri.parse(translateUrl),
        headers: <String, String>{
          'Authorization': 'KakaoAK $restApiKey',
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: <String, String>{
          'query': normalizedText,
          'target_lang': normalizedTarget,
        },
      );

      if (response.statusCode != 200) {
        throw ApiError(
          message: '번역 API 호출 실패: HTTP ${response.statusCode}',
          statusCode: response.statusCode,
          endpoint: translateUrl,
        );
      }

      final String body = utf8
          .decode(response.bodyBytes, allowMalformed: true)
          .trim();
      if (body.isEmpty) {
        throw const ParsingError(
          message: '번역 API 응답이 비어 있습니다.',
          source: 'translation',
        );
      }

      final dynamic decoded;
      try {
        decoded = jsonDecode(body);
      } on FormatException catch (error, stackTrace) {
        throw ParsingError(
          message: '번역 API 응답 형식이 올바르지 않습니다: ${error.message}',
          cause: error,
          stackTrace: stackTrace,
          source: 'translation',
        );
      }

      if (decoded is! Map) {
        throw const ParsingError(
          message: '번역 API 응답이 JSON 객체가 아닙니다.',
          source: 'translation',
        );
      }

      final String? translated = _extractTranslatedText(
        decoded['translated_text'],
      );
      if (translated == null || translated.trim().isEmpty) {
        throw const ParsingError(
          message: '번역 API 응답에 translated_text가 없습니다.',
          source: 'translation',
        );
      }

      return translated;
    });
  }

  /// 번역 실패 시 [fallback](기본: 원문 [text])을 반환하는 완화 API.
  ///
  /// 입력 검증 실패([ValidationError])는 호출자 오류이므로 그대로 실패를
  /// 반환하고, 네트워크/API/파싱 실패는 경고 로그 후 대체 텍스트를
  /// [Success]로 반환해 화면이 원문을 계속 표시할 수 있게 한다.
  Future<Result<String>> translateOrFallback(
    String text,
    String targetLanguage, {
    String? fallback,
  }) async {
    final Result<String> result = await translate(text, targetLanguage);
    return result.fold(
      onSuccess: (String value) => Result<String>.success(value),
      onFailure: (AppError error) {
        if (error is ValidationError) {
          return Result<String>.failure(error);
        }
        // 빈/공백 대체 문구가 전달되면 원문을 유지한다.
        final String fallbackText =
            fallback != null && fallback.trim().isNotEmpty ? fallback : text;
        _logger.warning(
          '번역 실패(${error.code})로 대체 텍스트를 사용합니다.',
          error,
        );
        return Result<String>.success(fallbackText);
      },
    );
  }

  Future<http.Response> _post(
    Uri uri, {
    required Map<String, String> headers,
    required Map<String, String> body,
  }) async {
    final http.Client? client = _client;
    if (client != null) {
      return client
          .post(uri, headers: headers, body: body)
          .timeout(_timeout);
    }
    // 주입된 클라이언트가 없으면 요청 단위 임시 클라이언트를 만들고 반드시 닫는다.
    final http.Client temporaryClient = http.Client();
    try {
      return await temporaryClient
          .post(uri, headers: headers, body: body)
          .timeout(_timeout);
    } finally {
      temporaryClient.close();
    }
  }

  String? _extractTranslatedText(dynamic rawValue) {
    if (rawValue is! List || rawValue.isEmpty) return null;
    final dynamic first = rawValue.first;
    if (first is List && first.isNotEmpty && first.first is String) {
      return first.first as String;
    }
    if (first is String) return first;
    return null;
  }
}
);

  static final AppLogger _logger =
      AppLogger.forTag('KakaoTranslateService');

  /// 주입된 클라이언트가 없으면 요청마다 `http` 패키지가 클라이언트를 생성/종료한다.
  final http.Client? _client;
  final Duration _timeout;
  final String _apiKey;

  /// [text]를 [targetLanguage]로 번역한 결과를 반환한다.
  ///
  /// 빈 텍스트/목표 언어는 [ValidationError], HTTP 오류는 [ApiError],
  /// 빈 응답/잘못된 JSON/번역문 누락은 [ParsingError], 네트워크 오류와
  /// 시간 초과는 [NetworkError] 실패로 반환한다.
  Future<Result<String>> translate(String text, String targetLanguage) {
    return Result.guardAsync<String>(() async {
      final String restApiKey = _apiKey.trim();
      if (restApiKey.isEmpty) {
        throw const ValidationError(
          message: 'Kakao REST API 키가 설정되지 않았습니다.',
          field: 'apiKey',
        );
      }
      if (text.trim().isEmpty) {
        throw const ValidationError(
          message: '번역할 텍스트가 비어 있습니다.',
          field: 'query',
        );
      }

      final String normalizedTarget = targetLanguage.trim();
      if (normalizedTarget.isEmpty) {
        throw const ValidationError(
          message: '목표 언어 코드가 비어 있습니다.',
          field: 'target_lang',
        );
      }
      if (normalizedTarget.contains(RegExp(r'\s'))) {
        throw const ValidationError(
          message: '목표 언어 코드에는 공백이 포함될 수 없습니다.',
          field: 'target_lang',
        );
      }

      final http.Response response = await _post(
        Uri.parse(translateUrl),
        headers: <String, String>{
          'Authorization': 'KakaoAK $restApiKey',
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: <String, String>{
          'query': text,
          'target_lang': normalizedTarget,
        },
      );

      if (response.statusCode != 200) {
        throw ApiError(
          message: '번역 API 호출 실패: HTTP ${response.statusCode}',
          statusCode: response.statusCode,
          endpoint: translateUrl,
        );
      }

      final String body = utf8
          .decode(response.bodyBytes, allowMalformed: true)
          .trim();
      if (body.isEmpty) {
        throw const ParsingError(
          message: '번역 API 응답이 비어 있습니다.',
          source: 'translation',
        );
      }

      final dynamic decoded;
      try {
        decoded = jsonDecode(body);
      } on FormatException catch (error, stackTrace) {
        throw ParsingError(
          message: '번역 API 응답 형식이 올바르지 않습니다: ${error.message}',
          cause: error,
          stackTrace: stackTrace,
          source: 'translation',
        );
      }

      if (decoded is! Map) {
        throw const ParsingError(
          message: '번역 API 응답이 JSON 객체가 아닙니다.',
          source: 'translation',
        );
      }

      final String? translated = _extractTranslatedText(
        decoded['translated_text'],
      );
      if (translated == null || translated.trim().isEmpty) {
        throw const ParsingError(
          message: '번역 API 응답에 translated_text가 없습니다.',
          source: 'translation',
        );
      }

      return translated;
    });
  }

  /// 번역 실패 시 [fallback](기본: 원문 [text])을 반환하는 완화 API.
  ///
  /// 입력 검증 실패([ValidationError])는 호출자 오류이므로 그대로 실패를
  /// 반환하고, 네트워크/API/파싱 실패는 경고 로그 후 대체 텍스트를
  /// [Success]로 반환해 화면이 원문을 계속 표시할 수 있게 한다.
  Future<Result<String>> translateOrFallback(
    String text,
    String targetLanguage, {
    String? fallback,
  }) async {
    final Result<String> result = await translate(text, targetLanguage);
    return result.fold(
      onSuccess: (String value) => Result<String>.success(value),
      onFailure: (AppError error) {
        if (error is ValidationError) {
          return Result<String>.failure(error);
        }
        final String fallbackText = fallback ?? text;
        _logger.warning(
          '번역 실패(${error.code})로 대체 텍스트를 사용합니다.',
          error,
        );
        return Result<String>.success(fallbackText);
      },
    );
  }

  Future<http.Response> _post(
    Uri uri, {
    required Map<String, String> headers,
    required Map<String, String> body,
  }) {
    final http.Client? client = _client;
    final Future<http.Response> request = client == null
        ? http.post(uri, headers: headers, body: body)
        : client.post(uri, headers: headers, body: body);
    return request.timeout(_timeout);
  }

  String? _extractTranslatedText(dynamic rawValue) {
    if (rawValue is! List || rawValue.isEmpty) return null;
    final dynamic first = rawValue.first;
    if (first is List && first.isNotEmpty && first.first is String) {
      return first.first as String;
    }
    if (first is String) return first;
    return null;
  }
}
