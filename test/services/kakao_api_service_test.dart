import 'dart:convert';

import 'package:app_for_traveler/core/core.dart';
import 'package:app_for_traveler/models/place.dart';
import 'package:app_for_traveler/services/kakao_api_service.dart';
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

Map<String, dynamic> _placeDoc(
  String id, {
  String name = '테스트 장소',
  String x = '127.0',
  String y = '37.5',
}) {
  return <String, dynamic>{
    'id': id,
    'place_name': name,
    'x': x,
    'y': y,
  };
}

KakaoApiService _buildService(
  http.Client client, {
  String apiKey = 'test-kakao-key',
  Duration timeout = const Duration(seconds: 1),
}) {
  return KakaoApiService(client: client, timeout: timeout, apiKey: apiKey);
}

void main() {
  group('KakaoApiService 카테고리 조회', () {
    test('페이지를 순회하며 장소를 누적하고 요청 헤더/파라미터를 구성한다', () async {
      final List<int> requestedPages = <int>[];
      String? capturedPath;
      String? capturedCategoryCode;
      String? capturedAuthorization;

      final client = MockClient((http.Request request) async {
        requestedPages.add(int.parse(request.url.queryParameters['page']!));
        capturedPath = request.url.path;
        capturedCategoryCode = request.url.queryParameters['category_group_code'];
        capturedAuthorization =
            request.headers['authorization'] ?? request.headers['Authorization'];

        final int page = requestedPages.last;
        if (page == 1) {
          return _jsonResponse(<String, dynamic>{
            'documents': <dynamic>[
              _placeDoc('h1', name: '서울병원', x: '127.0', y: '37.5'),
            ],
            'meta': <String, dynamic>{'is_end': false},
          });
        }
        return _jsonResponse(<String, dynamic>{
          'documents': <dynamic>[
            _placeDoc('h2', name: '부산병원', x: '129.1', y: '35.2'),
          ],
          'meta': <String, dynamic>{'is_end': true},
        });
      });

      final Result<List<Place>> result = await _buildService(client).fetchHospitals();

      expect(result.isSuccess, isTrue);
      final List<Place> places = result.getOrThrow();
      expect(places, hasLength(2));
      expect(places.first.id, 'h1');
      expect(places.first.name, '서울병원');
      expect(places.first.category, '응급 & 안전');
      expect(places.first.subcategory, '병원 위치');
      expect(places.first.location.latitude, 37.5);
      expect(places.first.location.longitude, 127.0);
      expect(places.last.id, 'h2');
      expect(places.last.location.latitude, 35.2);

      expect(requestedPages, <int>[1, 2]);
      expect(capturedPath, '/v2/local/search/category.json');
      expect(capturedCategoryCode, 'HP8');
      expect(capturedAuthorization, 'KakaoAK test-kakao-key');
    });

    test('키워드 검색은 query 파라미터를 URL 인코딩해 전달한다', () async {
      late Uri capturedUri;
      final client = MockClient((http.Request request) async {
        capturedUri = request.url;
        return _jsonResponse(<String, dynamic>{
          'documents': <dynamic>[],
          'meta': <String, dynamic>{'is_end': true},
        });
      });

      final Result<List<Place>> result =
          await _buildService(client).fetchPublicToilets();

      expect(result.isSuccess, isTrue);
      expect(result.getOrThrow(), isEmpty);
      expect(capturedUri.path, '/v2/local/search/keyword.json');
      expect(capturedUri.queryParameters['query'], '공중 화장실');
      expect(capturedUri.queryParameters['page'], '1');
    });

    test('손상된 문서 항목은 건너뛰고 유효한 장소만 반환한다', () async {
      final client = MockClient((http.Request request) async {
        return _jsonResponse(<String, dynamic>{
          'documents': <dynamic>[
            _placeDoc('ok'),
            <String, dynamic>{'id': 'missing-coords', 'place_name': '좌표 없음'},
            _placeDoc('out-of-range', x: '200', y: '37.5'),
            _placeDoc('invalid-number', x: 'abc', y: '37.5'),
            <String, dynamic>{'id': '', 'place_name': 'ID 없음', 'x': '127', 'y': '37'},
            'not-a-map',
          ],
          'meta': <String, dynamic>{'is_end': true},
        });
      });

      final Result<List<Place>> result =
          await _buildService(client).fetchPharmacies();

      expect(result.isSuccess, isTrue);
      final List<Place> places = result.getOrThrow();
      expect(places, hasLength(1));
      expect(places.single.id, 'ok');
      expect(places.single.subcategory, '약국 위치');
    });

    test('meta가 없으면 첫 페이지에서 조회를 종료한다', () async {
      int requestCount = 0;
      final client = MockClient((http.Request request) async {
        requestCount++;
        return _jsonResponse(<String, dynamic>{
          'documents': <dynamic>[_placeDoc('a1')],
        });
      });

      final Result<List<Place>> result = await _buildService(client).fetchAtms();

      expect(result.isSuccess, isTrue);
      expect(result.getOrThrow(), hasLength(1));
      expect(requestCount, 1);
    });

    test('HTTP 오류 상태 코드는 ApiError 실패로 반환한다', () async {
      for (final int status in <int>[401, 500]) {
        final client = MockClient((http.Request request) async {
          return _jsonResponse(<String, dynamic>{'error': 'fail'}, statusCode: status);
        });

        final Result<List<Place>> result =
            await _buildService(client).fetchBanks();

        expect(result.isFailure, isTrue);
        final ApiError error = result.errorOrNull! as ApiError;
        expect(error.statusCode, status);
        expect(
          error.code,
          status >= 500 ? 'api_server_error' : 'api_client_error',
        );
        expect(error.endpoint, KakaoApiService.categoryBaseUrl);
      }
    });

    test('두 번째 페이지가 실패하면 부분 결과가 아니라 실패를 반환한다', () async {
      final List<int> requestedPages = <int>[];
      final client = MockClient((http.Request request) async {
        final int page = int.parse(request.url.queryParameters['page']!);
        requestedPages.add(page);
        if (page == 1) {
          return _jsonResponse(<String, dynamic>{
            'documents': <dynamic>[_placeDoc('p1')],
            'meta': <String, dynamic>{'is_end': false},
          });
        }
        return _jsonResponse(<String, dynamic>{'error': 'fail'}, statusCode: 500);
      });

      final Result<List<Place>> result =
          await _buildService(client).fetchPoliceStations();

      expect(result.isFailure, isTrue);
      final ApiError error = result.errorOrNull! as ApiError;
      expect(error.statusCode, 500);
      expect(requestedPages, <int>[1, 2]);
    });

    test('is_end가 계속 false여도 최대 페이지(45)에서 종료한다', () async {
      int requestCount = 0;
      final client = MockClient((http.Request request) async {
        requestCount++;
        final String page = request.url.queryParameters['page']!;
        return _jsonResponse(<String, dynamic>{
          'documents': <dynamic>[_placeDoc('p$page')],
          'meta': <String, dynamic>{'is_end': false},
        });
      });

      final Result<List<Place>> result =
          await _buildService(client).fetchLockers();

      expect(result.isSuccess, isTrue);
      final List<Place> places = result.getOrThrow();
      expect(requestCount, AppConstants.kakaoMaxPage);
      expect(places, hasLength(AppConstants.kakaoMaxPage));
      expect(places.last.id, 'p${AppConstants.kakaoMaxPage}');
    });

    test('HTTP 200이지만 본문이 비어 있으면 ParsingError를 반환한다', () async {
      final client = MockClient((http.Request request) async {
        return http.Response('', 200);
      });

      final Result<List<Place>> result =
          await _buildService(client).fetchHospitals();

      expect(result.isFailure, isTrue);
      expect(result.errorOrNull, isA<ParsingError>());
    });

    test('잘못된 JSON이거나 documents가 목록이 아니면 ParsingError를 반환한다', () async {
      final List<http.Response> responses = <http.Response>[
        http.Response('{broken', 200),
        _jsonResponse(<String, dynamic>{
          'documents': <String, dynamic>{'id': 'not-a-list'},
          'meta': <String, dynamic>{'is_end': true},
        }),
        _jsonResponse(<String, dynamic>{
          'meta': <String, dynamic>{'is_end': true},
        }),
      ];

      for (final http.Response response in responses) {
        final client = MockClient((http.Request request) async => response);
        final Result<List<Place>> result =
            await _buildService(client).fetchHospitals();

        expect(result.isFailure, isTrue);
        expect(result.errorOrNull, isA<ParsingError>());
      }
    });

    test('요청 시간 초과는 network_timeout NetworkError로 반환한다', () async {
      final client = MockClient((http.Request request) {
        return Future<http.Response>.delayed(
          const Duration(milliseconds: 50),
          () => _jsonResponse(<String, dynamic>{
            'documents': <dynamic>[],
            'meta': <String, dynamic>{'is_end': true},
          }),
        );
      });

      final Result<List<Place>> result = await _buildService(
        client,
        timeout: const Duration(milliseconds: 5),
      ).fetchHospitals();

      expect(result.isFailure, isTrue);
      final NetworkError error = result.errorOrNull! as NetworkError;
      expect(error.isTimeout, isTrue);
      expect(error.code, 'network_timeout');
    });

    test('API 키가 비어 있으면 HTTP 요청 없이 ValidationError를 반환한다', () async {
      int requestCount = 0;
      final client = MockClient((http.Request request) async {
        requestCount++;
        return _jsonResponse(<String, dynamic>{
          'documents': <dynamic>[],
          'meta': <String, dynamic>{'is_end': true},
        });
      });

      final Result<List<Place>> result = await _buildService(
        client,
        apiKey: '  ',
      ).fetchHospitals();

      expect(result.isFailure, isTrue);
      expect(result.errorOrNull, isA<ValidationError>());
      expect(requestCount, 0);
    });
  });
}
