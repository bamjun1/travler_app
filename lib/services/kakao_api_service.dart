import 'dart:convert';

import 'package:app_for_traveler/core/core.dart';
import 'package:app_for_traveler/models/place.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;

/// Kakao 로컬 API를 통해 주변 장소 데이터를 조회하는 서비스.
///
/// 모든 조회 메서드는 [Result]를 반환한다. HTTP 오류, 타임아웃, 빈 응답,
/// 잘못된 JSON 구조는 [Failure]로 변환되고, 문서 단위의 손상된 항목은
/// 경고 로그를 남긴 뒤 건너뛴다.
class KakaoApiService {
  KakaoApiService({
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

  static const String categoryBaseUrl =
      'https://dapi.kakao.com/v2/local/search/category.json';
  static const String keywordBaseUrl =
      'https://dapi.kakao.com/v2/local/search/keyword.json';

  static final AppLogger _logger = AppLogger.forTag('KakaoApiService');

  /// 주입된 클라이언트가 없으면 요청마다 `http` 패키지가 클라이언트를 생성/종료한다.
  final http.Client? _client;
  final Duration _timeout;
  final String _apiKey;

  /// 병원(HP8) 위치 데이터를 조회한다.
  Future<Result<List<Place>>> fetchHospitals() {
    return _fetchPlacesByCategory('HP8', '응급 & 안전', '병원 위치');
  }

  /// 약국(PM9) 위치 데이터를 조회한다.
  Future<Result<List<Place>>> fetchPharmacies() {
    return _fetchPlacesByCategory('PM9', '응급 & 안전', '약국 위치');
  }

  /// 경찰서/파출소(PO3) 위치 데이터를 조회한다.
  Future<Result<List<Place>>> fetchPoliceStations() {
    return _fetchPlacesByCategory('PO3', '응급 & 안전', '경찰서/파출소');
  }

  /// ATM(AT4) 위치 데이터를 조회한다.
  Future<Result<List<Place>>> fetchAtms() {
    return _fetchPlacesByCategory('AT4', '금융 & 환전', 'ATM기 위치');
  }

  /// 은행(BK9) 위치 데이터를 조회한다.
  Future<Result<List<Place>>> fetchBanks() {
    return _fetchPlacesByCategory('BK9', '금융 & 환전', '은행 위치');
  }

  /// 환전소 위치 데이터를 키워드 검색으로 조회한다.
  Future<Result<List<Place>>> fetchCurrencyExchanges() {
    return _fetchPlacesByKeyword('환전소', '금융 & 환전', '환전소 위치');
  }

  /// 공중 화장실 위치 데이터를 키워드 검색으로 조회한다.
  Future<Result<List<Place>>> fetchPublicToilets() {
    return _fetchPlacesByKeyword('공중 화장실', '편의시설', '공중 화장실');
  }

  /// 물품 보관함 위치 데이터를 키워드 검색으로 조회한다.
  Future<Result<List<Place>>> fetchLockers() {
    return _fetchPlacesByKeyword('물품 보관함', '편의시설', '물품 보관함');
  }

  Future<Result<List<Place>>> _fetchPlacesByCategory(
    String categoryCode,
    String category,
    String subcategory,
  ) {
    final String normalizedCode = categoryCode.trim();
    if (normalizedCode.isEmpty) {
      return Future<Result<List<Place>>>.value(
        const Failure<List<Place>>(
          ValidationError(
            message: '카카오 카테고리 코드가 비어 있습니다.',
            field: 'category_group_code',
          ),
        ),
      );
    }

    return _fetchPagedPlaces(
      endpoint: categoryBaseUrl,
      queryBuilder: (int page) => <String, String>{
        'category_group_code': normalizedCode,
        'page': page.toString(),
      },
      category: category,
      subcategory: subcategory,
      source: 'category:$normalizedCode',
    );
  }

  Future<Result<List<Place>>> _fetchPlacesByKeyword(
    String keyword,
    String category,
    String subcategory,
  ) {
    final String normalizedKeyword = keyword.trim();
    if (normalizedKeyword.isEmpty) {
      return Future<Result<List<Place>>>.value(
        const Failure<List<Place>>(
          ValidationError(
            message: '카카오 키워드 검색어가 비어 있습니다.',
            field: 'query',
          ),
        ),
      );
    }

    return _fetchPagedPlaces(
      endpoint: keywordBaseUrl,
      queryBuilder: (int page) => <String, String>{
        'query': normalizedKeyword,
        'page': page.toString(),
      },
      category: category,
      subcategory: subcategory,
      source: 'keyword:$normalizedKeyword',
    );
  }

  /// 페이지 단위로 장소를 조회하고 [AppConstants.kakaoMaxPage]까지 누적한다.
  ///
  /// 페이지 단위 요청이 실패하면 이미 누적한 데이터가 있어도 전체를 실패로
  /// 처리해 부분 동기화가 완료 상태로 저장되지 않도록 한다.
  Future<Result<List<Place>>> _fetchPagedPlaces({
    required String endpoint,
    required Map<String, String> Function(int page) queryBuilder,
    required String category,
    required String subcategory,
    required String source,
  }) {
    return Result.guardAsync<List<Place>>(() async {
      final String restApiKey = _apiKey.trim();
      if (restApiKey.isEmpty) {
        throw const ValidationError(
          message: 'Kakao REST API 키가 설정되지 않았습니다.',
          field: 'apiKey',
        );
      }

      final List<Place> allPlaces = <Place>[];
      int page = 1;
      bool hasMore = true;

      while (hasMore && page <= AppConstants.kakaoMaxPage) {
        final Uri uri = Uri.parse(endpoint)
            .replace(queryParameters: queryBuilder(page));

        final http.Response response = await _get(
          uri,
          headers: <String, String>{
            'Authorization': 'KakaoAK $restApiKey',
            'Accept': 'application/json',
          },
        );

        if (response.statusCode != 200) {
          throw ApiError(
            message: '카카오맵 API 호출 실패: HTTP ${response.statusCode}',
            statusCode: response.statusCode,
            endpoint: endpoint,
          );
        }

        final String body = utf8
            .decode(response.bodyBytes, allowMalformed: true)
            .trim();
        if (body.isEmpty) {
          throw ParsingError(
            message: '카카오맵 API 응답이 비어 있습니다.',
            source: source,
          );
        }

        final dynamic decoded;
        try {
          decoded = jsonDecode(body);
        } on FormatException catch (error, stackTrace) {
          throw ParsingError(
            message: '카카오맵 API 응답 형식이 올바르지 않습니다: ${error.message}',
            cause: error,
            stackTrace: stackTrace,
            source: source,
          );
        }

        if (decoded is! Map) {
          throw ParsingError(
            message: '카카오맵 API 응답이 JSON 객체가 아닙니다.',
            source: source,
          );
        }

        final dynamic rawDocuments = decoded['documents'];
        if (rawDocuments is! List) {
          throw ParsingError(
            message: '카카오맵 API 응답에 documents 목록이 없습니다.',
            source: source,
          );
        }

        for (int index = 0; index < rawDocuments.length; index++) {
          final Place? place = _parsePlace(
            rawDocuments[index],
            category: category,
            subcategory: subcategory,
            index: index,
            source: source,
          );
          if (place != null) {
            allPlaces.add(place);
          }
        }

        final dynamic rawMeta = decoded['meta'];
        final bool isEnd = rawMeta is Map ? rawMeta['is_end'] != false : true;
        hasMore = !isEnd && page < AppConstants.kakaoMaxPage;
        page++;
      }

      return allPlaces;
    });
  }

  Future<http.Response> _get(Uri uri, Map<String, String> headers) async {
    final http.Client? client = _client;
    if (client != null) {
      return client.get(uri, headers: headers).timeout(_timeout);
    }
    // 주입된 클라이언트가 없으면 요청 단위 임시 클라이언트를 만들고 반드시 닫는다.
    final http.Client temporaryClient = http.Client();
    try {
      return await temporaryClient.get(uri, headers: headers).timeout(_timeout);
    } finally {
      temporaryClient.close();
    }
  }

  Place? _parsePlace(
    dynamic rawDocument, {
    required String category,
    required String subcategory,
    required int index,
    required String source,
  }) {
    if (rawDocument is! Map) {
      _logger.warning('$source 문서[$index]가 객체가 아니어서 건너뜁니다.');
      return null;
    }

    final String id = rawDocument['id']?.toString().trim() ?? '';
    final String name = rawDocument['place_name']?.toString().trim() ?? '';
    final double? latitude = _parseCoordinate(rawDocument['y']);
    final double? longitude = _parseCoordinate(rawDocument['x']);

    final bool invalid = id.isEmpty ||
        name.isEmpty ||
        !Place.isValidCoordinate(latitude, longitude);
    if (invalid) {
      _logger.warning('$source 문서[$index]의 필수 필드가 유효하지 않아 건너뜁니다.');
      return null;
    }

    return Place(
      id: id,
      name: name,
      final LatLng location = LatLng(latitude!, longitude!);
      category: category,
      subcategory: subcategory,
      isEncrypted: false,
      isUserAdded: false,
    );
  }

  double? _parseCoordinate(Object? rawValue) {
    if (rawValue is num) {
      final double value = rawValue.toDouble();
      return value.isFinite ? value : null;
    }
    if (rawValue is String) {
      final double? value = double.tryParse(rawValue.trim());
      return value != null && value.isFinite ? value : null;
    }
    return null;
  }
}
