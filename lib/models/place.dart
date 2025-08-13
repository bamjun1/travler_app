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
  });
}

class Review {
  final String userId;
  final double rating;
  final String comment;
  int likes;

  Review({
    required this.userId,
    required this.rating,
    required this.comment,
    this.likes = 0,
  });
}