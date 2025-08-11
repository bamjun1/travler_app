import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'package:app_for_traveler/core/errors/app_error.dart';

/// 지도에 표시되는 장소 도메인 모델.
///
/// Firestore 문서나 외부 API 응답을 그대로 신뢰하지 않는다.
/// [Place.fromJson]은 필수 필드/좌표 범위/타입을 검증하고,
/// 선택 필드는 기본값으로 정규화해 UI가 예외 없이 동작하도록 돕는다.
class Place {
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
    this.reviews = const [],
    this.reports = const [],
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