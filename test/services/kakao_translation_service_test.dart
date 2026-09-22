import 'dart:convert';

import 'package:app_for_traveler/core/core.dart';
import 'package:app_for_traveler/services/kakao_translation_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _jsonResponse(Object body, {int statusCode = 200}) {
  return http.Response(
    body is String ? body : jsonEncode(body),
    statusCode,
    headers: const <String, String>{
      'content-type': 'application/json; charset=utf-8',
    },
  );
}

KakaoTranslateService _buildService(
  http.Client client, {
  String apiKey = 'test-kakao-key',
  Duration timeout = const Duration(seconds: 1),
}) {
  return KakaoTranslateService(client: client, timeout: timeout, apiKey: apiKey);
}

void main() {
  group('KakaoTranslateService.translate', () {
    test('중첩 배열 응답에서 번역문을 추출하고 요청을 올바르게 구성한다', () async {
      late http.Request capturedRequest;
      final client = MockClient((http.Request request) async {
        capturedRequest = request;
        return _jsonResponse(<String, dynamic>{
          'translated_text': <dynamic>[
            <dynamic>['Hello'],
          ],
          'src_lang': 'kr',
          'target_lang': 'en',
        });
      });

      final Result<String> result =
          await _buildService(client).translate('안녕하세요', 'en');

      expect(result.isSuccess, isTrue);
      expect(result.getOrThrow(), 'Hello');
      expect(capturedRequest.method, 'POST');
      expect(capturedRequest.url.toString(), KakaoTranslateService.translateUrl);
      expect(
        capturedRequest.headers['authorization'] ??
            capturedRequest.headers['Authorization'],
        'KakaoAK test-kakao-key',
      );
      expect(
        capturedRequest.headers['content-type'] ??
            capturedRequest.headers['Content-Type'],
        contains('application/x-www-form-urlencoded'),
      );
      expect(capturedRequest.bodyFields['query'], '안녕하세요');
      expect(capturedRequest.bodyFields['target_lang'], 'en');
    });

    test('평탄한 배열 응답도 번역문으로 추출한다', () async {
      final client = MockClient((http.Request request) async {
        return _jsonResponse(<String, dynamic>{
          'translated_text': <dynamic>['Good morning'],
        });
      });

      final Result<String> result =
          await _buildService(client).translate('좋은 아침', 'en');

      expect(result.isSuccess, isTrue);
      expect(result.getOrThrow(), 'Good morning');
    });

    test('입력값이 비어 있거나 언어 코드에 공백이 있으면 요청 없이 ValidationError를 반환한다', () async {
      int requestCount = 0;
      final client = MockClient((http.Request request) async {
        requestCount++;
        return _jsonResponse(<String, dynamic>{
          'translated_text': <dynamic>[
            <dynamic>['ok'],
          ],
        });
      });
      final service = _buildService(client);

      final Result<String> emptyText = await service.translate('   ', 'en');
      final Result<String> emptyLanguage = await service.translate('안녕', '  ');
      final Result<String> spacedLanguage = await service.translate('안녕', 'en us');

      expect(emptyText.errorOrNull, isA<ValidationError>());
      expect(emptyText.errorOrNull!.code, 'validation_error');
      expect(emptyLanguage.errorOrNull, isA<ValidationError>());
      expect(spacedLanguage.errorOrNull, isA<ValidationError>());
      expect(requestCount, 0);
    });

    test('API 키가 비어 있으면 HTTP 요청 없이 ValidationError를 반환한다', () async {
      int requestCount = 0;
      final client = MockClient((http.Request request) async {
        requestCount++;
        return _jsonResponse(<String, dynamic>{});
      });

      final Result<String> result =
          await _buildService(client, apiKey: '   ').translate('안녕', 'en');

      expect(result.isFailure, isTrue);
      expect(result.errorOrNull, isA<ValidationError>());
      expect(result.errorOrNull!.code, 'validation_error');
      expect(requestCount, 0);
    });

    test('HTTP 오류 상태 코드는 ApiError로 분류한다', () async {
      for (final int status in <int>[400, 401, 500]) {
        final client = MockClient((http.Request request) async {
          return _jsonResponse(<String, dynamic>{'error': 'fail'}, statusCode: status);
        });

        final Result<String> result =
            await _buildService(client).translate('안녕하세요', 'en');

        expect(result.isFailure, isTrue);
        final ApiError error = result.errorOrNull! as ApiError;
        expect(error.statusCode, status);
        expect(
          error.code,
          status >= 500 ? 'api_server_error' : 'api_client_error',
        );
        expect(error.endpoint, KakaoTranslateService.translateUrl);
      }
    });

    test('응답 본문이 비어 있으면 ParsingError를 반환한다', () async {
      final client = MockClient((http.Request request) async {
        return http.Response('', 200);
      });

      final Result<String> result =
          await _buildService(client).translate('안녕하세요', 'en');

      expect(result.isFailure, isTrue);
      expect(result.errorOrNull, isA<ParsingError>());
      expect(result.errorOrNull!.code, 'parsing_error');
    });

    test('JSON 형식 오류나 translated_text 누락은 ParsingError를 반환한다', () async {
      final List<http.Response> responses = <http.Response>[
        http.Response('{not-json', 200),
        _jsonResponse(<String, dynamic>{'src_lang': 'kr'}),
        _jsonResponse(<String, dynamic>{'translated_text': <dynamic>[]}),
        _jsonResponse(<String, dynamic>{
          'translated_text': <dynamic>[
            <dynamic>['   '],
          ],
        }),
        _jsonResponse(<String, dynamic>{
          'translated_text': <dynamic>[
            <dynamic>[123],
          ],
        }),
      ];

      for (final http.Response response in responses) {
        final client = MockClient((http.Request request) async => response);
        final Result<String> result =
            await _buildService(client).translate('안녕하세요', 'en');

        expect(result.isFailure, isTrue);
        expect(result.errorOrNull, isA<ParsingError>());
      }
    });

    test('요청 시간 초과는 network_timeout NetworkError로 반환한다', () async {
      final client = MockClient((http.Request request) {
        return Future<http.Response>.delayed(
          const Duration(milliseconds: 50),
          () => _jsonResponse(<String, dynamic>{
            'translated_text': <dynamic>[
              <dynamic>['Hello'],
            ],
          }),
        );
      });

      final Result<String> result = await _buildService(
        client,
        timeout: const Duration(milliseconds: 5),
      ).translate('안녕하세요', 'en');

      expect(result.isFailure, isTrue);
      final NetworkError error = result.errorOrNull! as NetworkError;
      expect(error.isTimeout, isTrue);
      expect(error.code, 'network_timeout');
    });

    test('클라이언트 예외는 NetworkError로 반환한다', () async {
      final client = MockClient((http.Request request) async {
        throw http.ClientException('connection refused', request.url);
      });

      final Result<String> result =
          await _buildService(client).translate('안녕하세요', 'en');

      expect(result.isFailure, isTrue);
      final NetworkError error = result.errorOrNull! as NetworkError;
      expect(error.isTimeout, isFalse);
      expect(error.code, 'network_error');
    });
  });

  group('KakaoTranslateService.translateOrFallback', () {
    test('번역 성공 시 번역문을 반환한다', () async {
      final client = MockClient((http.Request request) async {
        return _jsonResponse(<String, dynamic>{
          'translated_text': <dynamic>[
            <dynamic>['Hello'],
          ],
        });
      });

      final Result<String> result =
          await _buildService(client).translateOrFallback('안녕하세요', 'en');

      expect(result.isSuccess, isTrue);
      expect(result.getOrThrow(), 'Hello');
    });

    test('네트워크 실패 시 원문을 대체 텍스트로 반환한다', () async {
      final client = MockClient((http.Request request) async {
        throw http.ClientException('connection refused', request.url);
      });

      final Result<String> result =
          await _buildService(client).translateOrFallback('안녕하세요', 'en');

      expect(result.isSuccess, isTrue);
      expect(result.getOrThrow(), '안녕하세요');
    });

    test('API/파싱 실패 시 지정한 대체 텍스트를 반환한다', () async {
      final MockClient serverErrorClient = MockClient((http.Request request) async {
        return _jsonResponse(<String, dynamic>{'error': 'fail'}, statusCode: 500);
      });
      final MockClient malformedClient = MockClient((http.Request request) async {
        return http.Response('{broken', 200);
      });

      final Result<String> apiFallback = await _buildService(serverErrorClient)
          .translateOrFallback('안녕하세요', 'en', fallback: '(번역 없음)');
      final Result<String> parsingFallback =
          await _buildService(malformedClient).translateOrFallback('안녕하세요', 'en');

      expect(apiFallback.isSuccess, isTrue);
      expect(apiFallback.getOrThrow(), '(번역 없음)');
      expect(parsingFallback.isSuccess, isTrue);
      expect(parsingFallback.getOrThrow(), '안녕하세요');
    });

    test('입력 검증 실패는 대체하지 않고 ValidationError를 그대로 반환한다', () async {
      int requestCount = 0;
      final client = MockClient((http.Request request) async {
        requestCount++;
        return _jsonResponse(<String, dynamic>{});
      });

      final Result<String> result =
          await _buildService(client).translateOrFallback('   ', 'en');

      expect(result.isFailure, isTrue);
      expect(result.errorOrNull, isA<ValidationError>());
      expect(requestCount, 0);
    });

    test('공백만 있는 대체 문구가 전달되면 원문을 유지한다', () async {
      final client = MockClient((http.Request request) async {
        return _jsonResponse(<String, dynamic>{'error': 'fail'}, statusCode: 500);
      });

      final Result<String> blankFallback = await _buildService(client)
          .translateOrFallback('안녕하세요', 'en', fallback: '   ');
      final Result<String> emptyFallback = await _buildService(client)
          .translateOrFallback('안녕하세요', 'en', fallback: '');

      expect(blankFallback.isSuccess, isTrue);
      expect(blankFallback.getOrThrow(), '안녕하세요');
      expect(emptyFallback.isSuccess, isTrue);
      expect(emptyFallback.getOrThrow(), '안녕하세요');
    });
  });

  group('KakaoTranslateService 입력 경계 검증', () {
    test('최대 길이를 초과한 텍스트는 요청 없이 ValidationError를 반환한다', () async {
      int requestCount = 0;
      final client = MockClient((http.Request request) async {
        requestCount++;
        return _jsonResponse(<String, dynamic>{});
      });
      final String tooLong =
          List<String>.filled(KakaoTranslateService.maxTextLength + 1, 'a').join();

      final Result<String> result =
          await _buildService(client).translate(tooLong, 'en');

      expect(result.isFailure, isTrue);
      expect(result.errorOrNull, isA<ValidationError>());
      expect(result.errorOrNull!.code, 'validation_error');
      expect(requestCount, 0);
    });

    test('허용되지 않는 목표 언어 코드 형식은 요청 없이 ValidationError를 반환한다', () async {
      int requestCount = 0;
      final client = MockClient((http.Request request) async {
        requestCount++;
        return _jsonResponse(<String, dynamic>{});
      });
      final service = _buildService(client);

      for (final String invalidLanguage in <String>['e', 'english!', 'en_US', '12']) {
        final Result<String> result =
            await service.translate('안녕하세요', invalidLanguage);
        expect(result.isFailure, isTrue, reason: invalidLanguage);
        expect(result.errorOrNull, isA<ValidationError>(), reason: invalidLanguage);
      }
      expect(requestCount, 0);
    });

    test('텍스트와 목표 언어 코드의 앞뒤 공백을 제거해 요청한다', () async {
      late http.Request captured;
      final client = MockClient((http.Request request) async {
        captured = request;
        return _jsonResponse(<String, dynamic>{
          'translated_text': <dynamic>[
            <dynamic>['Hello'],
          ],
        });
      });

      final Result<String> result =
          await _buildService(client).translate('  안녕하세요  ', ' en ');

      expect(result.isSuccess, isTrue);
      expect(captured.bodyFields['query'], '안녕하세요');
      expect(captured.bodyFields['target_lang'], 'en');
    });
  });
}
