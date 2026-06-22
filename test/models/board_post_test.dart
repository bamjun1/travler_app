import 'package:app_for_traveler/models/board_post.dart';
import 'package:flutter_test/flutter_test.dart';

/// `toDate()`를 제공하는 Firestore `Timestamp` 유사 객체.
class _FakeTimestamp {
  const _FakeTimestamp(this._value);

  final DateTime _value;

  DateTime toDate() => _value;
}

void main() {
  const String fallbackTitle = 'TITLE_FALLBACK';
  const String fallbackContent = 'CONTENT_FALLBACK';
  const String fallbackAuthor = 'AUTHOR_FALLBACK';

  BoardPost? parsePost(String? id, Map<String, dynamic>? data) {
    return BoardPost.tryParse(
      id: id,
      data: data,
      fallbackTitle: fallbackTitle,
      fallbackContent: fallbackContent,
      fallbackAuthor: fallbackAuthor,
    );
  }

  group('BoardPost.tryParse', () {
    test('정상 문서는 모든 필드를 채워 변환한다', () {
      final DateTime created = DateTime(2026, 6, 24, 10, 30);
      final BoardPost? post = parsePost('post1', <String, dynamic>{
        'title': '  제목  ',
        'content': '  본문  ',
        'authorId': 'user1',
        'authorNickname': '탐험가',
        'createdAt': _FakeTimestamp(created),
      });

      expect(post, isNotNull);
      expect(post!.id, 'post1');
      expect(post.title, '제목');
      expect(post.content, '본문');
      expect(post.authorId, 'user1');
      expect(post.authorNickname, '탐험가');
      expect(post.createdAt, created);
      expect(post.hasValidId, isTrue);
    });

    test('문서 ID가 비어 있으면 null을 반환한다(상세 이동 불가)', () {
      expect(parsePost('', <String, dynamic>{'title': 't'}), isNull);
      expect(parsePost('   ', <String, dynamic>{'title': 't'}), isNull);
      expect(parsePost(null, <String, dynamic>{'title': 't'}), isNull);
    });

    test('데이터가 null이면 null을 반환한다', () {
      expect(parsePost('post1', null), isNull);
    });

    test('누락/타입 오류 필드는 대체 문구와 기본 시각으로 채운다', () {
      final DateTime now = DateTime(2026, 6, 24, 12, 0);
      final BoardPost? post = BoardPost.tryParse(
        id: 'post1',
        data: <String, dynamic>{
          'title': '   ',
          'content': 123,
          'authorId': null,
          'authorNickname': <String>[],
          'createdAt': 'not-a-timestamp',
        },
        fallbackTitle: fallbackTitle,
        fallbackContent: fallbackContent,
        fallbackAuthor: fallbackAuthor,
        now: now,
      );

      expect(post, isNotNull);
      expect(post!.title, fallbackTitle);
      expect(post.content, '123');
      expect(post.authorId, fallbackAuthor);
      expect(post.authorNickname, fallbackAuthor);
      expect(post.createdAt, now);
    });

    test('createdAt이 없으면 현재 시각을 사용한다', () {
      final DateTime before = DateTime.now();
      final BoardPost? post = parsePost('post2', <String, dynamic>{});
      final DateTime after = DateTime.now();

      expect(post, isNotNull);
      expect(
        post!.createdAt.isBefore(before) || post.createdAt.isAfter(after),
        isFalse,
      );
    });
  });

  group('PostReply.tryParse', () {
    test('정상 문서를 변환한다', () {
      final DateTime created = DateTime(2026, 6, 24);
      final PostReply? reply = PostReply.tryParse(
        id: 'reply1',
        data: <String, dynamic>{
          'content': '대댓글',
          'authorId': 'user2',
          'authorNickname': '친구',
          'createdAt': _FakeTimestamp(created),
        },
        fallbackContent: fallbackContent,
        fallbackAuthor: fallbackAuthor,
      );

      expect(reply, isNotNull);
      expect(reply!.id, 'reply1');
      expect(reply.content, '대댓글');
      expect(reply.authorId, 'user2');
      expect(reply.authorNickname, '친구');
      expect(reply.createdAt, created);
    });

    test('ID가 비어 있으면 null을 반환한다', () {
      expect(
        PostReply.tryParse(
          id: '  ',
          data: <String, dynamic>{'content': 'x'},
          fallbackContent: fallbackContent,
          fallbackAuthor: fallbackAuthor,
        ),
        isNull,
      );
    });
  });

  group('PostComment.tryParse', () {
    test('대댓글 목록을 수정 불가 목록으로 감싼다', () {
      final DateTime fallback = DateTime(2026, 6, 24, 9);
      final PostComment? comment = PostComment.tryParse(
        id: 'comment1',
        data: <String, dynamic>{
          'content': '댓글',
          'authorId': 'user1',
          'authorNickname': '나',
          'createdAt': null,
        },
        fallbackContent: fallbackContent,
        fallbackAuthor: fallbackAuthor,
        createdAtFallback: fallback,
        replies: <PostReply>[
          PostReply(
            id: 'reply1',
            content: '대댓글',
            authorId: 'user2',
            authorNickname: '친구',
            createdAt: DateTime(2026, 6, 24),
          ),
        ],
      );

      expect(comment, isNotNull);
      expect(comment!.createdAt, fallback);
      expect(comment.hasReplies, isTrue);
      expect(comment.replies, hasLength(1));
      expect(
        () => comment.replies.add(
          PostReply(
            id: 'reply2',
            content: 'x',
            authorId: 'u',
            authorNickname: 'u',
            createdAt: DateTime(2026),
          ),
        ),
        throwsUnsupportedError,
      );
    });

    test('대댓글이 없으면 hasReplies는 false다', () {
      final PostComment? comment = PostComment.tryParse(
        id: 'comment1',
        data: <String, dynamic>{'content': '댓글'},
        fallbackContent: fallbackContent,
        fallbackAuthor: fallbackAuthor,
        createdAtFallback: DateTime(2026, 6, 24),
      );

      expect(comment, isNotNull);
      expect(comment!.hasReplies, isFalse);
      expect(comment.replies, isEmpty);
    });

    test('ID 또는 데이터가 없으면 null을 반환한다', () {
      expect(
        PostComment.tryParse(
          id: '',
          data: <String, dynamic>{'content': '댓글'},
          fallbackContent: fallbackContent,
          fallbackAuthor: fallbackAuthor,
          createdAtFallback: DateTime(2026),
        ),
        isNull,
      );
      expect(
        PostComment.tryParse(
          id: 'comment1',
          data: null,
          fallbackContent: fallbackContent,
          fallbackAuthor: fallbackAuthor,
          createdAtFallback: DateTime(2026),
        ),
        isNull,
      );
    });
  });
}
