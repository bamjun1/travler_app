// lib/utils/notification_feed.dart
import 'package:app_for_traveler/models/notification_item.dart';

/// 알림 목록 병합·중복 제거·정렬·페이지 보호를 담당하는 순수 로직.
///
/// 위젯과 분리해 두어 화면 코드는 렌더링만 신경 쓰고, 중복/정렬/페이지
/// 경계 규칙은 단위 테스트로 검증한다.
abstract final class NotificationFeed {
  /// 기본 페이지 크기.
  static const int defaultPageSize = 20;

  /// 허용되는 최소 페이지 크기.
  static const int minPageSize = 1;

  /// 허용되는 최대 페이지 크기(과도한 렌더링 방지).
  static const int maxPageSize = 100;

  /// 재난/댓글 알림을 하나의 목록으로 합치고 중복을 제거한 뒤 최신순 정렬한다.
  ///
  /// - 변환할 수 없는 항목(맵이 아니거나 내용이 비어 있는 항목)은 건너뛴다.
  /// - [NotificationItem.dedupeKey]가 같은 항목은 한 건만 남기고,
  ///   더 최신 [NotificationItem.timestamp]를 가진 항목을 유지한다.
  /// - [maxItems]가 지정되면 앞에서부터 최대 [maxItems]건만 남긴다.
  ///   (`0` 이하면 빈 목록)
  static List<NotificationItem> merge({
    required List<Map<String, dynamic>> disasterAlerts,
    required List<Map<String, dynamic>> commentAlerts,
    int? maxItems,
  }) {
    final Map<String, NotificationItem> deduped = <String, NotificationItem>{};

    void collect(
      List<Map<String, dynamic>> source,
      NotificationType type,
    ) {
      for (final Map<String, dynamic> raw in source) {
        final NotificationItem? item = NotificationItem.tryParse(
          type: type,
          raw: raw,
        );
        if (item == null) {
          continue;
        }
        final NotificationItem? existing = deduped[item.dedupeKey];
        if (existing == null) {
          deduped[item.dedupeKey] = item;
          continue;
        }
        final DateTime? existingTime = existing.timestamp;
        final DateTime? itemTime = item.timestamp;
        // 기존 항목에 시각이 없거나 새 항목이 더 최신이면 교체한다.
        if (existingTime == null ||
            (itemTime != null && itemTime.isAfter(existingTime))) {
          deduped[item.dedupeKey] = item;
        }
      }
    }

    collect(disasterAlerts, NotificationType.disaster);
    collect(commentAlerts, NotificationType.comment);

    final List<NotificationItem> merged = deduped.values.toList();
    merged.sort((NotificationItem a, NotificationItem b) {
      final int byTime = (b.timestamp ?? _epoch).compareTo(a.timestamp ?? _epoch);
      if (byTime != 0) {
        return byTime;
      }
      // 시각이 같으면 키로 정렬해 목록 순서를 안정적으로 유지한다.
      return a.dedupeKey.compareTo(b.dedupeKey);
    });

    if (maxItems != null) {
      if (maxItems <= 0) {
        return const <NotificationItem>[];
      }
      if (merged.length > maxItems) {
        return List<NotificationItem>.unmodifiable(merged.sublist(0, maxItems));
      }
    }
    return List<NotificationItem>.unmodifiable(merged);
  }

  /// 페이지 크기를 안전한 범위([minPageSize]~[maxPageSize])로 보정한다.
  ///
  /// `null` 또는 `0` 이하는 [defaultPageSize]를 사용한다.
  static int clampPageSize(int? pageSize) {
    if (pageSize == null || pageSize <= 0) {
      return defaultPageSize;
    }
    if (pageSize < minPageSize) {
      return minPageSize;
    }
    if (pageSize > maxPageSize) {
      return maxPageSize;
    }
    return pageSize;
  }

  /// 전체 항목 수에 대한 페이지 수. 항목이 없으면 `0`.
  static int pageCount(int totalItems, {int? pageSize}) {
    if (totalItems <= 0) {
      return 0;
    }
    final int size = clampPageSize(pageSize);
    return (totalItems + size - 1) ~/ size;
  }

  /// 페이지 번호를 `0 ~ pageCount - 1` 범위로 보정한다.
  static int clampPage(int page, {required int totalItems, int? pageSize}) {
    final int count = pageCount(totalItems, pageSize: pageSize);
    if (count == 0) {
      return 0;
    }
    if (page < 0) {
      return 0;
    }
    if (page >= count) {
      return count - 1;
    }
    return page;
  }

  /// [page]번째(0부터) 페이지에 해당하는 항목만 잘라 반환한다.
  ///
  /// 페이지 크기는 [clampPageSize]로 보정되며, 범위를 벗어나면 빈 목록을 반환한다.
  static List<T> pageSlice<T>(List<T> items, {int page = 0, int? pageSize}) {
    final int size = clampPageSize(pageSize);
    if (items.isEmpty || page < 0) {
      return <T>[];
    }
    final int start = page * size;
    if (start >= items.length) {
      return <T>[];
    }
    final int end = start + size;
    return items.sublist(start, end > items.length ? items.length : end);
  }

  static final DateTime _epoch = DateTime.fromMillisecondsSinceEpoch(0);
}
