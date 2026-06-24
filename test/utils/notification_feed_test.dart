import 'package:app_for_traveler/models/notification_item.dart';
import 'package:app_for_traveler/utils/notification_feed.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> disaster({
  String? id,
  String? message,
  DateTime? timestamp,
}) {
  return <String, dynamic>{
    if (id != null) 'id': id,
    if (message != null) 'message': message,
    if (timestamp != null) 'timestamp': timestamp,
  };
}

Map<String, dynamic> comment({
  String? id,
  String? nickname,
  String? postId,
  DateTime? timestamp,
}) {
  return <String, dynamic>{
    if (id != null) 'id': id,
    if (nickname != null) 'nickname': nickname,
    if (postId != null) 'postId': postId,
    if (timestamp != null) 'timestamp': timestamp,
  };
}

void main() {
  final DateTime base = DateTime(2026, 6, 24, 12);

  group('NotificationFeed.merge', () {
    test('입력이 비어 있으면 빈 목록을 반환한다', () {
      final List<NotificationItem> merged = NotificationFeed.merge(
        disasterAlerts: const <Map<String, dynamic>>[],
        commentAlerts: const <Map<String, dynamic>>[],
      );

      expect(merged, isEmpty);
    });

    test('재난/댓글 알림을 하나로 합치고 최신순으로 정렬한다', () {
      final List<NotificationItem> merged = NotificationFeed.merge(
        disasterAlerts: <Map<String, dynamic>>[
          disaster(
            id: 'd1',
            message: '오래된 경보',
            timestamp: base.subtract(const Duration(hours: 3)),
          ),
        ],
        commentAlerts: <Map<String, dynamic>>[
          comment(
            id: 'c1',
            nickname: 'Alice',
            postId: 'p1',
            timestamp: base.subtract(const Duration(minutes: 5)),
          ),
        ],
      );

      expect(merged, hasLength(2));
      expect(merged.first.type, NotificationType.comment);
      expect(merged.first.nickname, 'Alice');
      expect(merged.last.message, '오래된 경보');
    });

    test('같은 키의 알림은 한 번만 노출한다', () {
      final List<NotificationItem> merged = NotificationFeed.merge(
        disasterAlerts: <Map<String, dynamic>>[
          disaster(id: 'd1', message: '태풍 경보', timestamp: base),
          disaster(id: 'd1', message: '태풍 경보', timestamp: base),
        ],
        commentAlerts: <Map<String, dynamic>>[
          comment(
            nickname: 'Alice',
            postId: 'p1',
            timestamp: base,
          ),
          comment(
            nickname: 'Alice',
            postId: 'p1',
            timestamp: base,
          ),
        ],
      );

      expect(merged, hasLength(2));
      expect(
        merged.map((NotificationItem item) => item.dedupeKey).toSet(),
        hasLength(2),
      );
    });

    test('같은 키가 다시 들어오면 더 최신 시각의 항목을 유지한다', () {
      final List<NotificationItem> merged = NotificationFeed.merge(
        disasterAlerts: <Map<String, dynamic>>[
          disaster(
            id: 'd1',
            message: '이전 메시지',
            timestamp: base.subtract(const Duration(minutes: 30)),
          ),
          disaster(id: 'd1', message: '최신 메시지', timestamp: base),
        ],
        commentAlerts: const <Map<String, dynamic>>[],
      );

      expect(merged, hasLength(1));
      expect(merged.single.message, '최신 메시지');
      expect(merged.single.timestamp, base);
    });

    test('시각이 없는 항목은 목록 뒤쪽에 배치한다', () {
      final List<NotificationItem> merged = NotificationFeed.merge(
        disasterAlerts: <Map<String, dynamic>>[
          disaster(id: 'd-no-time', message: '시각 없음'),
          disaster(id: 'd-with-time', message: '시각 있음', timestamp: base),
        ],
        commentAlerts: const <Map<String, dynamic>>[],
      );

      expect(merged, hasLength(2));
      expect(merged.first.message, '시각 있음');
      expect(merged.last.message, '시각 없음');
    });

    test('변환할 수 없는 항목은 건너뛴다', () {
      final List<NotificationItem> merged = NotificationFeed.merge(
        disasterAlerts: <Map<String, dynamic>>[
          <String, dynamic>{'timestamp': base},
          disaster(id: 'd1', message: '정상', timestamp: base),
        ],
        commentAlerts: <Map<String, dynamic>>[
          <String, dynamic>{'nickname': '  ', 'postId': ''},
        ],
      );

      expect(merged, hasLength(1));
      expect(merged.single.dedupeKey, 'disaster:d1');
    });

    test('maxItems로 노출 건수를 제한한다', () {
      final List<Map<String, dynamic>> alerts = <Map<String, dynamic>>[
        for (int i = 0; i < 5; i++)
          disaster(
            id: 'd$i',
            message: '경보 $i',
            timestamp: base.subtract(Duration(minutes: i)),
          ),
      ];

      final List<NotificationItem> limited = NotificationFeed.merge(
        disasterAlerts: alerts,
        commentAlerts: const <Map<String, dynamic>>[],
        maxItems: 2,
      );

      expect(limited, hasLength(2));
      expect(limited.first.message, '경보 0');
      expect(limited.last.message, '경보 1');
    });

    test('maxItems가 0 이하면 빈 목록을 반환한다', () {
      final List<NotificationItem> merged = NotificationFeed.merge(
        disasterAlerts: <Map<String, dynamic>>[
          disaster(id: 'd1', message: '경보', timestamp: base),
        ],
        commentAlerts: const <Map<String, dynamic>>[],
        maxItems: 0,
      );

      expect(merged, isEmpty);
    });

    test('반환 목록은 수정할 수 없다', () {
      final List<NotificationItem> merged = NotificationFeed.merge(
        disasterAlerts: <Map<String, dynamic>>[
          disaster(id: 'd1', message: '경보', timestamp: base),
        ],
        commentAlerts: const <Map<String, dynamic>>[],
      );

      expect(
        () => merged.add(
          const NotificationItem(
            type: NotificationType.disaster,
            dedupeKey: 'disaster:d2',
          ),
        ),
        throwsUnsupportedError,
      );
    });
  });

  group('NotificationFeed.clampPageSize', () {
    test('null/0 이하는 기본 페이지 크기를 사용한다', () {
      expect(NotificationFeed.clampPageSize(null), NotificationFeed.defaultPageSize);
      expect(NotificationFeed.clampPageSize(0), NotificationFeed.defaultPageSize);
      expect(NotificationFeed.clampPageSize(-10), NotificationFeed.defaultPageSize);
    });

    test('허용 범위 안의 값은 그대로 사용한다', () {
      expect(NotificationFeed.clampPageSize(1), 1);
      expect(NotificationFeed.clampPageSize(30), 30);
      expect(NotificationFeed.clampPageSize(NotificationFeed.maxPageSize),
          NotificationFeed.maxPageSize);
    });

    test('최대 페이지 크기를 넘으면 상한으로 보정한다', () {
      expect(
        NotificationFeed.clampPageSize(NotificationFeed.maxPageSize + 50),
        NotificationFeed.maxPageSize,
      );
    });
  });

  group('NotificationFeed.pageCount', () {
    test('항목이 없으면 페이지 수는 0이다', () {
      expect(NotificationFeed.pageCount(0), 0);
      expect(NotificationFeed.pageCount(-3), 0);
    });

    test('나누어 떨어지지 않으면 마지막 페이지를 포함한다', () {
      expect(NotificationFeed.pageCount(20, pageSize: 20), 1);
      expect(NotificationFeed.pageCount(21, pageSize: 20), 2);
      expect(NotificationFeed.pageCount(100, pageSize: 30), 4);
    });

    test('페이지 크기가 비정상이면 기본값으로 계산한다', () {
      expect(NotificationFeed.pageCount(45, pageSize: 0), 3);
    });
  });

  group('NotificationFeed.clampPage', () {
    test('음수 페이지는 0으로 보정한다', () {
      expect(
        NotificationFeed.clampPage(-1, totalItems: 30, pageSize: 10),
        0,
      );
    });

    test('마지막 페이지를 넘으면 마지막 페이지로 보정한다', () {
      expect(
        NotificationFeed.clampPage(5, totalItems: 25, pageSize: 10),
        2,
      );
    });

    test('항목이 없으면 항상 0을 반환한다', () {
      expect(NotificationFeed.clampPage(3, totalItems: 0), 0);
    });
  });

  group('NotificationFeed.pageSlice', () {
    final List<int> items = <int>[0, 1, 2, 3, 4];

    test('페이지 크기만큼 잘라 반환한다', () {
      expect(NotificationFeed.pageSlice(items, page: 0, pageSize: 2), <int>[0, 1]);
      expect(NotificationFeed.pageSlice(items, page: 1, pageSize: 2), <int>[2, 3]);
      expect(NotificationFeed.pageSlice(items, page: 2, pageSize: 2), <int>[4]);
    });

    test('범위를 벗어난 페이지/음수 페이지는 빈 목록이다', () {
      expect(NotificationFeed.pageSlice(items, page: 3, pageSize: 2), isEmpty);
      expect(NotificationFeed.pageSlice(items, page: -1, pageSize: 2), isEmpty);
      expect(NotificationFeed.pageSlice(<int>[], pageSize: 2), isEmpty);
    });

    test('페이지 크기가 비정상이면 기본 페이지 크기로 잘라낸다', () {
      final List<int> large = List<int>.generate(45, (int index) => index);
      expect(
        NotificationFeed.pageSlice(large, pageSize: 0),
        hasLength(NotificationFeed.defaultPageSize),
      );
    });

    test('페이지 크기가 상한을 넘으면 최대 크기로 잘라낸다', () {
      final List<int> large = List<int>.generate(
        NotificationFeed.maxPageSize + 20,
        (int index) => index,
      );
      expect(
        NotificationFeed.pageSlice(large, pageSize: 9999),
        hasLength(NotificationFeed.maxPageSize),
      );
    });
  });
}
