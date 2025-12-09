import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';

// 인기 장소 카드를 표시하는 StatelessWidget
// 역할: 장소 정보(제목, 설명, 별점, 최근 리뷰)를 카드 형태로 보여줌
// 분류: 디자인
class HotspotCard extends StatelessWidget {
  /// 카드 기본 너비.
  static const double cardWidth = 200;

  /// 제목/설명/리뷰가 비었을 때 사용하는 대체 문구(로컬라이제이션이 없을 때).
  static const String fallbackTitle = 'No Title';
  static const String fallbackDescription = 'No description';
  static const String fallbackReview = 'No reviews yet';

  /// 별점 허용 범위.
  static const double minRating = 0.0;
  static const double maxRating = 5.0;

  /// 텍스트 최대 줄 수(길어지면 말줄임 처리).
  static const int maxTitleLines = 1;
  static const int maxDescriptionLines = 2;
  static const int maxReviewLines = 2;

  final String? title; // 장소 제목 (비어 있을 수 있음)
  final String? description; // 장소 설명 (비어 있을 수 있음)
  final double averageRating; // 평균 별점 (범위 밖 값은 보정)
  final String? latestReview; // 가장 최근 리뷰 (비어 있을 수 있음)
  final VoidCallback onTap; // 카드 클릭 시 호출되는 콜백

  const HotspotCard({
    super.key,
    required this.title,
    this.description,
    this.averageRating = 0.0,
    this.latestReview,
    required this.onTap,
  });

  /// 별점을 `[minRating]`~`[maxRating]` 범위로 보정한다.
  ///
  /// `NaN`은 `0.0`, 무한대/범위 초과 값은 경계값으로 처리한다.
  static double normalizeRating(double? rating) {
    if (rating == null || rating.isNaN) {
      return minRating;
    }
    return rating.clamp(minRating, maxRating).toDouble();
  }

  /// 공백만 있는 문자열이나 `null`을 대체 문구로 치환한다.
  static String resolveText(String? value, String fallback) {
    final String trimmed = value?.trim() ?? '';
    return trimmed.isEmpty ? fallback : trimmed;
  }

  // build: 장소 정보 카드 UI 렌더링
  // 역할: 제목, 설명, 별점, 리뷰를 포함한 카드 UI 구성
  @override
  Widget build(BuildContext context) {
    final AppLocalizations? l10n = AppLocalizations.of(context);

    final String displayTitle = resolveText(
      title,
      l10n?.noTitle ?? fallbackTitle,
    );
    final String displayDescription = resolveText(
      description,
      l10n?.noDescription ?? fallbackDescription,
    );
    final String displayReview = resolveText(
      latestReview,
      l10n?.noReview ?? fallbackReview,
    );
    final double rating = normalizeRating(averageRating);

    return Semantics(
      button: true,
      label: '$displayTitle, $displayReview',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap, // 카드 클릭 시 콜백 실행
        child: Container(
          width: cardWidth,
          margin: const EdgeInsets.symmetric(horizontal: 8.0),
          padding: const EdgeInsets.all(12.0),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12.0),
            boxShadow: [
              BoxShadow(
                color: Colors.grey.withOpacity(0.3),
                spreadRadius: 2,
                blurRadius: 5,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 장소 제목
              Text(
                displayTitle,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
                maxLines: maxTitleLines,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              // 장소 설명
              Text(
                displayDescription,
                style: const TextStyle(fontSize: 14, color: Colors.grey),
                maxLines: maxDescriptionLines,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 8),
              // 평균 별점 표시
              Row(
                children: [
                  RatingBarIndicator(
                    rating: rating,
                    itemBuilder: (context, index) => const Icon(
                      Icons.star,
                      color: Colors.amber,
                    ),
                    itemCount: maxRating.toInt(),
                    itemSize: 16.0,
                    direction: Axis.horizontal,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    rating.toStringAsFixed(1),
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.black87,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // 가장 최근 리뷰
              Text(
                displayReview,
                style: const TextStyle(fontSize: 12, color: Colors.black54),
                maxLines: maxReviewLines,
                overflow: TextOverflow.ellipsis,
              ),
              itemCount: 5,
              itemSize: 16.0,
              direction: Axis.horizontal,
            ),
            const SizedBox(height: 8),
            // 가장 최근 리뷰
            Text(
              latestReview != null ? latestReview! : '리뷰 없음',
              style: const TextStyle(fontSize: 12, color: Colors.black54),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}