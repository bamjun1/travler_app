import 'package:app_for_traveler/models/notification_item.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeTimestamp {
  const _FakeTimestamp(this._value);

  final DateTime _value;

  DateTime toDate() => _value;
}

void main() {
  group('NotificationItem.tryParse', () {
    test('명시적 ID가 있으면 종류와 ID로 중복 키를 만든다', () {
      final NotificationItem? item = NotificationItem.tryParse(
        type: NotificationType.disaster,
        raw: <String, dynamic>{
          'id': ' alert-1 ',
          'message': '  태풍 경보  ',
          'timestamp': DateTime(2026, 6, 24, 12),
        },
      );

      expect(item, isNotNull);
      expect(item!.type, NotificationType.disaster);
      expect(item.isDisaster, isTrue);
      expect(item.isComment, isFalse);
      expect(item.dedupeKey, 'disaster:alert-1');
      expect(item.message, '태풍 경보');
      expect(item.timestamp, DateTime(2026, 6, 24, 12));
      expect(item.canOpenPost, isFalse);
    });

    test('notificationId도 명시적 ID로 인정한다', () {
      final NotificationItem? item = NotificationItem.tryParse(
        type: NotificationType.comment,
        raw: <String, dynamic>{
          'notificationId': 'n-9',
          'nickname': 'Alice',
          'postId': 'post1',
        },
      );

      expect(item, isNotNull);
      expect(item!.dedupeKey, 'comment:n-9');
      expect(item.postId, 'post1');
      expect(item.canOpenPost, isTrue);
    });

    test('명시적 ID가 없으면 내용/대상/시각 조합으로 중복 키를 만든다', () {
      final DateTime time = DateTime.utc(2026, 6, 24, 3, 0);
      Map<String, dynamic> raw() => <String, dynamic>{
            'nickname': 'Alice',
            'commentId': 'c1',
            'postId': 'p1',
            'timestamp': time,
          };

      final NotificationItem? first = NotificationItem.tryParse(
        type: NotificationType.comment,
        raw: raw(),
      );
      final NotificationItem? second = NotificationItem.tryParse(
        type: NotificationType.comment,
        raw: raw(),
      );

      expect(first, isNotNull);
      expect(second, isNotNull);
      expect(first!.dedupeKey, second!.dedupeKey);
      expect(first.dedupeKey, contains('comment'));
      expect(first.dedupeKey, contains('c1'));
      expect(
        first.dedupeKey,
        'comment|p1|c1||Alice|${time.millisecondsSinceEpoch}',
      );
    });

    test('timestamp가 없으면 createdAt을 사용한다', () {
      final DateTime created = DateTime(2026, 6, 24, 8);
      final NotificationItem? item = NotificationItem.tryParse(
        type: NotificationType.disaster,
        raw: <String, dynamic>{
          'message': '호우 주의',
          'createdAt': _FakeTimestamp(created),
        },
      );

      expect(item, isNotNull);
      expect(item!.timestamp, created);
    });

    test('게시물 메타데이터를 함께 변환한다', () {
      final DateTime postCreated = DateTime(2026, 6, 23);
      final NotificationItem? item = NotificationItem.tryParse(
        type: NotificationType.comment,
        raw: <String, dynamic>{
          'nickname': 'Bob',
          'postId': ' post1 ',
          'postTitle': ' 제목 ',
          'postContent': ' 내용 ',
          'postAuthorId': 'author1',
          'postAuthorNickname': '작성자',
          'postCreatedAt': postCreated,
        },
      );

      expect(item, isNotNull);
      expect(item!.postId, 'post1');
      expect(item.postTitle, '제목');
      expect(item.postContent, '내용');
      expect(item.postAuthorId, 'author1');
      expect(item.postAuthorNickname, '작성자');
      expect(item.postCreatedAt, postCreated);
      expect(item.canOpenPost, isTrue);
    });

    test('내용이 전혀 없는 항목은 null을 반환한다', () {
      expect(
        NotificationItem.tryParse(
          type: NotificationType.disaster,
          raw: <String, dynamic>{'timestamp': DateTime(2026)},
        ),
        isNull,
      );
      expect(
        NotificationItem.tryParse(
          type: NotificationType.disaster,
          raw: <String, dynamic>{'message': '   ', 'postId': ''},
        ),
        isNull,
      );
      expect(
        NotificationItem.tryParse(
          type: NotificationType.disaster,
          raw: null,
        ),
        isNull,
      );
    });

    test('댓글 알림에 게시물 ID가 없으면 상세 이동이 불가능하다', () {
      final NotificationItem? item = NotificationItem.tryParse(
        type: NotificationType.comment,
        raw: <String, dynamic>{'nickname': 'Alice', 'postId': '  '},
      );

      expect(item, isNotNull);
      expect(item!.postId, isNull);
      expect(item.canOpenPost, isFalse);
    });

    test('재난 알림은 게시물 ID가 있어도 상세 이동 대상이 아니다', () {
      final NotificationItem? item = NotificationItem.tryParse(
        type: NotificationType.disaster,
        raw: <String, dynamic>{'message': '경보', 'postId': 'post1'},
      );

      expect(item, isNotNull);
      expect(item!.canOpenPost, isFalse);
    });
  });
}
