import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'package:app_for_traveler/core/errors/app_error.dart';

/// 지도에 표시되는 장소 도메인 모델.
///
/// Firestore 문서나 외부 API 응답을 그대로 신뢰하지 않는다.
/// [Place.fromJson]은 필수 필드/좌표 범위/타입을 검증하고,
/// 선택 필드는 기본값으로 정규화해 UI가 예외 없이 동작하도록 돕는다.
class Place {
  /// 허용되는 최소 위도.
  static const double minLatitude = -90;

  /// 허용되는 최대 위도.
  static const double maxLatitude = 90;

  /// 허용되는 최소 경도.
  static const double minLongitude = -180;

  /// 허용되는 최대 경도.
  static const double maxLongitude = 180;

  /// 오류 메시지에 기록할 파싱 대상 이름.
  static const String _source = 'Place';

  final String id;
  final String name;
  final LatLng location;
  final String category;
  final String subcategory;
  final bool isEncrypted;
  final bool isFree; // 무료/유료 여부 (물품 보관함에서 사용)
  final List<Review> reviews;
  final List<String> reports;
  final bool isUserAdded;

  Place({
    required this.id,
    required this.name,
    required this.location,
    required this.category,
    required this.subcategory,
    this.isEncrypted = false,
    this.isFree = true, // 기본값은 무료
    List<Review> reviews = const <Review>[],
    List<String> reports = const <String>[],
    this.isUserAdded = false,
  })  : reviews = List<Review>.unmodifiable(reviews),
        reports = List<String>.unmodifiable(reports);

  /// 좌표가 유한값이고 위도/경도 허용 범위 안인지 검사한다.
  static bool isValidCoordinate(double? latitude, double? longitude) {
    if (latitude == null || longitude == null) return false;
    if (!latitude.isFinite || !longitude.isFinite) return false;
    return latitude >= minLatitude &&
        latitude <= maxLatitude &&
        longitude >= minLongitude &&
        longitude <= maxLongitude;
  }

  /// [location]이 지도에 표시 가능한 유효 좌표인지 검사한다.
  static bool isValidLocation(LatLng? location) {
    return location != null &&
        isValidCoordinate(location.latitude, location.longitude);
  }

  /// 지도 마커로 표시할 수 있는 유효 좌표를 보유하는지 여부.
  bool get hasValidLocation => isValidLocation(location);

  /// 리뷰 평균 별점(`0~5`).
  ///
  /// 리뷰가 없거나 유효한 별점이 없으면 `0.0`을 반환하고, 평균은 항상
  /// `[0, 5]` 범위로 보정한다.
  double get averageRating {
    double sum = 0.0;
    int count = 0;
    for (final Review review in reviews) {
      if (review.rating.isFinite) {
        sum += review.rating;
        count++;
      }
    }
    if (count == 0) return 0.0;
    final double average = sum / count;
    if (!average.isFinite) return 0.0;
    final double clamped = average.clamp(0.0, 5.0).toDouble();
    return clamped == 0.0 ? 0.0 : clamped;
  }

  /// JSON/맵 데이터로부터 [Place]를 생성한다.
  ///
  /// - 필수 필드(`id`, `name`, `category`, `subcategory`): 누락/공백/타입 불일치 시
  ///   [ParsingError]를 던진다.
  /// - 좌표(`latitude`, `longitude`): 숫자 또는 숫자 문자열만 허용하며,
  ///   위도 `[-90, 90]`, 경도 `[-180, 180]` 범위를 벗어나거나 유한하지 않으면
  ///   [ParsingError]를 던진다.
  /// - 선택 필드(`isEncrypted`, `isFree`, `isUserAdded`, `reviews`, `reports`):
  ///   타입이 잘못되어도 기본값으로 정규화한다.
  /// - [id]가 주어지면 문서 ID처럼 맵에 없는 식별자를 우선 사용한다.
  factory Place.fromJson(Map<String, dynamic> json, {String? id}) {
    final String resolvedId = _resolveId(json, id);
    final String name = _readRequiredString(json, 'name', source: _source);
    final LatLng location = _readLocation(json, source: _source);
    final String category =
        _readRequiredString(json, 'category', source: _source);
    final String subcategory =
        _readRequiredString(json, 'subcategory', source: _source);

    return Place(
      id: resolvedId,
      name: name,
      location: location,
      category: category,
      subcategory: subcategory,
      isEncrypted: _readBool(json['isEncrypted'], fallback: false),
      isFree: _readBool(json['isFree'], fallback: true),
      reviews: _readReviews(json['reviews']),
      reports: _readStringList(json['reports']),
      isUserAdded: _readBool(json['isUserAdded'], fallback: false),
    );
  }

  /// 예외를 던지지 않고 파싱을 시도한다. 실패하면 `null`을 반환한다.
  ///
  /// Firestore 문서 목록처럼 일부 문서가 손상되어 있을 수 있는 경계에서 사용한다.
  static Place? tryFromJson(Object? json, {String? id}) {
    final Map<String, dynamic>? map = _asStringKeyedMap(json);
    if (map == null) return null;
    try {
      return Place.fromJson(map, id: id);
    } on AppError {
      return null;
    }
  }

  /// Firestore/외부 저장소에 저장할 수 있는 맵으로 직렬화한다.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'latitude': location.latitude,
        'longitude': location.longitude,
        'category': category,
        'subcategory': subcategory,
        'isEncrypted': isEncrypted,
        'isFree': isFree,
        'reviews': reviews
            .map((Review review) => review.toJson())
            .toList(growable: false),
        'reports': List<String>.of(reports),
        'isUserAdded': isUserAdded,
      };
}

/// 장소에 등록된 사용자 리뷰.
///
/// [rating]은 `[0, 5]` 범위로, [likes]는 `0` 이상으로 생성 시점에 정규화된다.
class Review {
  /// 오류 메시지에 기록할 파싱 대상 이름.
  static const String _source = 'Review';

  Review({
    required this.userId,
    required double rating,
    required this.comment,
    int likes = 0,
  })  : rating = _normalizeRating(rating),
        likes = _normalizeLikes(likes);

  /// JSON/맵 데이터로부터 [Review]를 생성한다.
  ///
  /// [userId]는 비어 있지 않은 문자열이어야 하며, 그렇지 않으면
  /// [ParsingError]를 던진다. 나머지 필드는 누락/타입 불일치 시에도
  /// 안전한 기본값으로 정규화한다.
  factory Review.fromJson(Map<String, dynamic> json) {
    final Object? rawUserId = json['userId'];
    if (rawUserId is! String) {
      throw _error(
        _source,
        rawUserId == null
            ? '필수 필드 "userId"이(가) 누락되었습니다.'
            : '필드 "userId"은(는) 문자열이어야 하지만 ${rawUserId.runtimeType}을(를) 받았습니다.',
      );
    }
    final String userId = rawUserId.trim();
    if (userId.isEmpty) {
      throw _error(_source, '필수 필드 "userId"이(가) 비어 있습니다.');
    }

    final Object? rawComment = json['comment'];
    final String comment = rawComment is String ? rawComment.trim() : '';

    return Review(
      userId: userId,
      rating: _parseRating(json['rating']),
      comment: comment,
      likes: _parseLikes(json['likes']),
    );
  }

  /// 예외를 던지지 않고 파싱을 시도한다. 실패하면 `null`을 반환한다.
  static Review? tryFromJson(Object? json) {
    final Map<String, dynamic>? map = _asStringKeyedMap(json);
    if (map == null) return null;
    try {
      return Review.fromJson(map);
    } on AppError {
      return null;
    }
  }

  final String userId;
  final double rating;
  final String comment;
  int likes;

  /// 리뷰를 맵으로 직렬화한다.
  Map<String, dynamic> toJson() => <String, dynamic>{
        'userId': userId,
        'rating': rating,
        'comment': comment,
        'likes': likes,
      };
}

ParsingError _error(String source, String message, {Object? cause}) =>
    ParsingError(message: message, source: source, cause: cause);

/// `Map`을 `String` 키 기반 맵으로 변환한다. 맵이 아니면 `null`.
Map<String, dynamic>? _asStringKeyedMap(Object? raw) {
  if (raw is! Map) return null;
  final Map<String, dynamic> result = <String, dynamic>{};
  raw.forEach((Object? key, Object? value) {
    result[key is String ? key : key.toString()] = value;
  });
  return result;
}

String _resolveId(Map<String, dynamic> json, String? overrideId) {
  if (overrideId != null) {
    final String trimmed = overrideId.trim();
    if (trimmed.isNotEmpty) return trimmed;
  }
  return _readRequiredString(json, 'id', source: Place._source);
}

String _readRequiredString(
  Map<String, dynamic> json,
  String key, {
  required String source,
}) {
  final Object? raw = json[key];
  if (raw == null) {
    throw _error(source, '필수 필드 "$key"이(가) 누락되었습니다.');
  }
  if (raw is! String) {
    throw _error(
      source,
      '필드 "$key"은(는) 문자열이어야 하지만 ${raw.runtimeType}을(를) 받았습니다.',
    );
  }
  final String value = raw.trim();
  if (value.isEmpty) {
    throw _error(source, '필수 필드 "$key"이(가) 비어 있습니다.');
  }
  return value;
}

LatLng _readLocation(Map<String, dynamic> json, {required String source}) {
  final double latitude = _readCoordinate(
    json['latitude'],
    field: 'latitude',
    min: Place.minLatitude,
    max: Place.maxLatitude,
    source: source,
  );
  final double longitude = _readCoordinate(
    json['longitude'],
    field: 'longitude',
    min: Place.minLongitude,
    max: Place.maxLongitude,
    source: source,
  );
  return LatLng(latitude, longitude);
}

double _readCoordinate(
  Object? raw, {
  required String field,
  required double min,
  required double max,
  required String source,
}) {
  if (raw == null) {
    throw _error(source, '필수 좌표 필드 "$field"이(가) 누락되었습니다.');
  }
  final double? parsed = _parseFiniteDouble(raw);
  if (parsed == null) {
    throw _error(
      source,
      '좌표 필드 "$field"은(는) 유효한 숫자여야 하지만 '
      '$raw(${raw.runtimeType})을(를) 받았습니다.',
    );
  }
  if (parsed < min || parsed > max) {
    throw _error(
      source,
      '좌표 필드 "$field"의 값 $parsed이(가) 허용 범위 [$min, $max]를 벗어났습니다.',
    );
  }
  return parsed;
}

double? _parseFiniteDouble(Object? raw) {
  double? value;
  if (raw is num) {
    value = raw.toDouble();
  } else if (raw is String) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    value = double.tryParse(trimmed);
  } else {
    return null;
  }
  if (value == null || !value.isFinite) return null;
  return value;
}

bool _readBool(Object? raw, {required bool fallback}) {
  if (raw is bool) return raw;
  if (raw is num) {
    if (raw == 0) return false;
    if (raw == 1) return true;
    return fallback;
  }
  if (raw is String) {
    switch (raw.trim().toLowerCase()) {
      case 'true':
      case '1':
      case 'yes':
      case 'y':
      case 'on':
        return true;
      case 'false':
      case '0':
      case 'no':
      case 'n':
      case 'off':
        return false;
      default:
        return fallback;
    }
  }
  return fallback;
}

List<String> _readStringList(Object? raw) {
  if (raw is! List) return const <String>[];
  final List<String> result = raw
      .whereType<String>()
      .map((String item) => item.trim())
      .where((String item) => item.isNotEmpty)
      .toList(growable: false);
  return List<String>.unmodifiable(result);
}

List<Review> _readReviews(Object? raw) {
  if (raw is! List) return const <Review>[];
  final List<Review> result = <Review>[];
  for (final Object? item in raw) {
    final Review? review = Review.tryFromJson(item);
    if (review != null) {
      result.add(review);
    }
  }
  return List<Review>.unmodifiable(result);
}

double _parseRating(Object? raw) {
  if (raw is num) return raw.toDouble();
  if (raw is String) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) return 0.0;
    return double.tryParse(trimmed) ?? 0.0;
  }
  return 0.0;
}

int _parseLikes(Object? raw) {
  if (raw is num) return raw.toInt();
  if (raw is String) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) return 0;
    return int.tryParse(trimmed) ?? double.tryParse(trimmed)?.toInt() ?? 0;
  }
  return 0;
}

double _normalizeRating(double value) {
  if (value.isNaN || value <= 0.0) return 0.0;
  if (value >= 5.0) return 5.0;
  return value;
}

int _normalizeLikes(int value) => value < 0 ? 0 : value;
