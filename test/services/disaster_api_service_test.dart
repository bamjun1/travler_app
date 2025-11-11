import 'dart:convert';

import 'package:app_for_traveler/core/core.dart';
import 'package:app_for_traveler/services/disaster_api_service.dart';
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

DisasterApiService _buildService(
  http.Client client, {
  String apiKey = 'test-service-key',
  Duration timeout = const Duration(seconds: 1),
  DateTime Function()? clock,
}) {
  return DisasterApiService(
    client: client,
    timeout: timeout,
    apiKey: apiKey,
    clock: clock ?? () => DateTime(2025, 12, 5, 13, 27, 39),
  );
}

void main() {
  group('DisasterApiService.fetchTodayDisasterMessages', () {
    test('성공 응답을 sn/msg/timestamp 목록으로 변환하고 요청 파라미터를 구성한다', () async {
      late Uri capturedUri;
      final client = MockClient((http.Request request) async {
        capturedUri = request.url;
        return _jsonResponse(<String, dynamic>{
          'header': <String, dynamic>{
            'resultCode': '00',
            'resultMsg': 'NORMAL SERVICE.',
          },
          'body': <dynamic>[
            <String, dynamic>{
              'SN': 101,
              'MSG_CN': '강풍 주의',
              'CRT_DT': '2025/12/05 13:00:00',
            },
            <String, dynamic>{
              'SN': '102',
              'MSG_CN': '호우 주의',
              'CRT_DT': '2025/12/05 12:30:00',
            },
          ],
        });
      });

      final Result<List<Map<String, dynamic>>> result =
          await _buildService(client).fetchTodayDisasterMessages();

      expect(result.isSuccess, isTrue);
      final List<Map<String, dynamic>> messages = result.getOrThrow();
      expect(messages, hasLength(2));
      expect(messages.first['sn'], 101);
      expect(messages.first['msg'], '강풍 주의');
      expect(messages.first['timestamp'], DateTime(2025, 12, 5, 13));
      expect(messages.last['sn'], 102);
      expect(messages.last['timestamp'], DateTime(2025, 12, 5, 12, 30));

      expect(capturedUri.host, 'www.safetydata.go.kr');
      expect(capturedUri.queryParameters['serviceKey'], 'test-service-key');
      expect(capturedUri.queryParameters['crtDt'], '20251205');
      expect(
        capturedUri.queryParameters['numOfRows'],
        AppConstants.disasterMessagePageSize.toString(),
      );
      expect(capturedUri.queryParameters['pageNo'], '1');
      expect(capturedUri.queryParameters['returnType'], 'json');
    });

    test('퍼센트 인코딩된 serviceKey도 원본 키로 정규화해 전달한다', () async {
      late Uri capturedUri;
      final client = MockClient((http.Request request) async {
        capturedUri = request.url;
        return _jsonResponse(<String, dynamic>{
          'header': <String, dynamic>{'resultCode': '00'},
          'body': <dynamic>[],
        });
      });

      final Result<List<Map<String, dynamic>>> result =
          await _buildService(client, apiKey: 'abc%2Bdef%3D')
              .fetchTodayDisasterMessages();

      expect(result.isSuccess, isTrue);
      expect(capturedUri.queryParameters['serviceKey'], 'abc+def=');
    });

    test('date 인자로 조회 날짜를 지정할 수 있고 빈 body는 빈 목록 성공이다', () async {
      late Uri capturedUri;
      final client = MockClient((http.Request request) async {
        capturedUri = request.url;
        return _jsonResponse(<String, dynamic>{
          'header': <String, dynamic>{'resultCode': '00'},
          'body': <dynamic>[],
        });
      });

      final Result<List<Map<String, dynamic>>> result = await _buildService(
        client,
      ).fetchTodayDisasterMessages(date: DateTime(2026, 1, 9));

      expect(result.isSuccess, isTrue);
      expect(result.getOrThrow(), isEmpty);
      expect(capturedUri.queryParameters['crtDt'], '20260109');
    });

    test('CRT_DT가 없거나 잘못되면 주입된 현재 시각으로 대체한다', () async {
      final DateTime fixedNow = DateTime(2025, 12, 5, 13, 27, 39);
      final client = MockClient((http.Request request) async {
        return _jsonResponse(<String, dynamic>{
          'header': <String, dynamic>{'resultCode': '00'},
          'body': <dynamic>[
            <String, dynamic>{'SN': 1, 'MSG_CN': '형식 오류', 'CRT_DT': 'invalid'},
            <String, dynamic>{'SN': 2, 'MSG_CN': '누락'},
          ],
        });
      });

      final Result<List<Map<String, dynamic>>> result =
          await _buildService(client, clock: () => fixedNow)
              .fetchTodayDisasterMessages();

      expect(result.isSuccess, isTrue);
      final List<Map<String, dynamic>> messages = result.getOrThrow();
      expect(messages, hasLength(2));
      expect(messages[0]['timestamp'], fixedNow);
      expect(messages[1]['timestamp'], fixedNow);
    });

    test('header resultCode 03(NODATA)은 빈 목록 성공으로 처리한다', () async {
      final client = MockClient((http.Request request) async {
        return _jsonResponse(<String, dynamic>{
          'header': <String, dynamic>{
            'resultCode': '03',
            'resultMsg': 'NODATA_ERROR',
          },
        });
      });

      final Result<List<Map<String, dynamic>>> result =
          await _buildService(client).fetchTodayDisasterMessages();

      expect(result.isSuccess, isTrue);
      expect(result.getOrThrow(), isEmpty);
    });

    test('header resultCode 오류는 ApiError 실패로 반환한다', () async {
      final client = MockClient((http.Request request) async {
        return _jsonResponse(<String, dynamic>{
          'header': <String, dynamic>{
            'resultCode': '99',
            'resultMsg': 'UNKNOWN ERROR',
          },
        });
      });

      final Result<List<Map<String, dynamic>>> result =
          await _buildService(client).fetchTodayDisasterMessages();

      expect(result.isFailure, isTrue);
      final ApiError error = result.errorOrNull! as ApiError;
      expect(error.statusCode, 200);
      expect(error.message, contains('99'));
      expect(error.code, 'api_error');
    });

    test('HTTP 오류 상태 코드는 ApiError로 분류한다', () async {
      for (final int status in <int>[400, 401, 500]) {
        final client = MockClient((http.Request request) async {
          return _jsonResponse(<String, dynamic>{'error': 'fail'}, statusCode: status);
        });

        final Result<List<Map<String, dynamic>>> result =
            await _buildService(client).fetchTodayDisasterMessages();

        expect(result.isFailure, isTrue);
        final ApiError error = result.errorOrNull! as ApiError;
        expect(error.statusCode, status);
        expect(
          error.code,
          status >= 500 ? 'api_server_error' : 'api_client_error',
        );
        expect(error.endpoint, DisasterApiService.baseUrl);
      }
    });

    test('HTTP 200이지만 응답 본문이 비어 있으면 ParsingError를 반환한다', () async {
      final client = MockClient((http.Request request) async {
        return http.Response('', 200);
      });

      final Result<List<Map<String, dynamic>>> result =
          await _buildService(client).fetchTodayDisasterMessages();

      expect(result.isFailure, isTrue);
      expect(result.errorOrNull, isA<ParsingError>());
      expect(result.errorOrNull!.code, 'parsing_error');
    });

    test('잘못된 JSON 응답은 ParsingError를 반환한다', () async {
      final client = MockClient((http.Request request) async {
        return http.Response('{not-json', 200);
      });

      final Result<List<Map<String, dynamic>>> result =
          await _buildService(client).fetchTodayDisasterMessages();

      expect(result.isFailure, isTrue);
      expect(result.errorOrNull, isA<ParsingError>());
    });

    test('body가 없거나 목록이 아니면 ParsingError를 반환한다', () async {
      for (final Map<String, dynamic> payload in <Map<String, dynamic>>[
        <String, dynamic>{'header': <String, dynamic>{'resultCode': '00'}},
        <String, dynamic>{
          'header': <String, dynamic>{'resultCode': '00'},
          'body': <String, dynamic>{'items': <dynamic>[]},
        },
      ]) {
        final client = MockClient((http.Request request) async {
          return _jsonResponse(payload);
        });

        final Result<List<Map<String, dynamic>>> result =
            await _buildService(client).fetchTodayDisasterMessages();

        expect(result.isFailure, isTrue);
        expect(result.errorOrNull, isA<ParsingError>());
      }
    });

    test('항목 형식이 잘못되면 ParsingError를 반환한다', () async {
      final List<dynamic> invalidBodies = <dynamic>[
        'not-a-list',
        <dynamic>[
          <String, dynamic>{'SN': 1, 'MSG_CN': '', 'CRT_DT': '2025/12/05 13:00:00'},
        ],
        <dynamic>[
          <String, dynamic>{'SN': 'invalid', 'MSG_CN': '내용', 'CRT_DT': '2025/12/05 13:00:00'},
        ],
        <dynamic>[
          <String, dynamic>{'SN': 1, 'CRT_DT': '2025/12/05 13:00:00'},
        ],
      ];

      for (final dynamic body in invalidBodies) {
        final client = MockClient((http.Request request) async {
          return _jsonResponse(<String, dynamic>{
            'header': <String, dynamic>{'resultCode': '00'},
            'body': body is String
                ? <dynamic>['not-a-map']
                : body,
          });
        });

        final Result<List<Map<String, dynamic>>> result =
            await _buildService(client).fetchTodayDisasterMessages();

        expect(result.isFailure, isTrue);
        expect(result.errorOrNull, isA<ParsingError>());
      }
    });

    test('API 키가 비어 있으면 HTTP 요청 없이 ValidationError를 반환한다', () async {
      int requestCount = 0;
      final client = MockClient((http.Request request) async {
        requestCount++;
        return _jsonResponse(<String, dynamic>{});
      });

      final Result<List<Map<String, dynamic>>> result =
          await _buildService(client, apiKey: '   ')
              .fetchTodayDisasterMessages();

      expect(result.isFailure, isTrue);
      expect(result.errorOrNull, isA<ValidationError>());
      expect(result.errorOrNull!.code, 'validation_error');
      expect(requestCount, 0);
    });

    test('요청 시간 초과는 network_timeout NetworkError로 반환한다', () async {
      final client = MockClient((http.Request request) {
        return Future<http.Response>.delayed(
          const Duration(milliseconds: 50),
          () => _jsonResponse(<String, dynamic>{
            'header': <String, dynamic>{'resultCode': '00'},
            'body': <dynamic>[],
          }),
        );
      });

      final Result<List<Map<String, dynamic>>> result = await _buildService(
        client,
        timeout: const Duration(milliseconds: 5),
      ).fetchTodayDisasterMessages();

      expect(result.isFailure, isTrue);
      final NetworkError error = result.errorOrNull! as NetworkError;
      expect(error.isTimeout, isTrue);
      expect(error.code, 'network_timeout');
    });

    test('클라이언트 예외는 NetworkError로 반환한다', () async {
      final client = MockClient((http.Request request) async {
        throw http.ClientException('connection refused', request.url);
      });

      final Result<List<Map<String, dynamic>>> result =
          await _buildService(client).fetchTodayDisasterMessages();

      expect(result.isFailure, isTrue);
      final NetworkError error = result.errorOrNull! as NetworkError;
      expect(error.isTimeout, isFalse);
      expect(error.code, 'network_error');
    });
  });
}
