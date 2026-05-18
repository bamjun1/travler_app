// lib/models/board_post.dart
import 'package:app_for_traveler/models/document_parsing.dart';

/// 게시판 글 모델.
///
/// 문서 ID가 비어 있거나 데이터가 없으면 [tryParse]가 `null`을 반환해
/// 목록에서 안전하게 제외된다(상세 화면으로 이동할 수 없는 글).
final class BoardPost {
  const BoardPost({
    required this.id,
    required this.title,
    required this.content,
    required this.authorId,
    required this.authorNickname,
    required this.createdAt,
  });

  /// Firestore 문서 ID.
  final String id;

  /// 제목(비어 있으면 대체 문구).
  final String title;

  /// 본문(비어 있으면 대체 문구).
  final String content;

  /// 작성자 ID.
  final String authorId;

  /// 작성자 닉네임.
  final String authorNickname;

  /// 작성 시각.
  final DateTime createdAt;

  /// 상세 화면으로 이동할 수 있는 유효한 문서 ID인지 여부.
  bool get hasValidId => id.trim().isNotEmpty;

  /// 문서 데이터를 [BoardPost]로 변환한다. 변환할 수 없으면 `null`.
  ///
  /// [fallbackTitle]/[fallbackContent]/[fallbackAuthor]는 지역화된 대체 문구를
  /// 주입하기 위한 값이다. [now]는 `createdAt`이 없을 때 사용할 시각이며,
  /// 지정하지 않으면 현재 시각을 사용한다.
  static BoardPost? tryParse({
    required String? id,
    required Map<String, dynamic>? data,
    required String fallbackTitle,
    required String fallbackContent,
    required String fallbackAuthor,
    DateTime? now,
  }) {
    final String? documentId = DocumentParsing.readId(id);
    if (documentId == null || data == null) {
      return null;
    }
    return BoardPost(
      id: documentId,
      title: DocumentParsing.readText(data['title'], fallback: fallbackTitle),
      content: DocumentParsing.readText(data['content'], fallback: fallbackContent),
      authorId: DocumentParsing.readText(
        data['authorId'],
        fallback: fallbackAuthor,
      ),
      authorNickname: DocumentParsing.readText(
        data['authorNickname'],
        fallback: fallbackAuthor,
      ),
      createdAt:
          DocumentParsing.readTimestamp(data['createdAt']) ?? (now ?? DateTime.now()),
    );
  }

  @override
  String toString() => 'BoardPost($id: $title)';
}

/// 게시물 댓글의 대댓글 모델.
final class PostReply {
  const PostReply({
    required this.id,
    required this.content,
    required this.authorId,
    required this.authorNickname,
    required this.createdAt,
  });

  /// 대댓글 문서 ID.
  final String id;

  /// 내용(비어 있으면 대체 문구).
  final String content;

  /// 작성자 ID.
  final String authorId;

  /// 작성자 닉네임.
  final String authorNickname;

  /// 작성 시각.
  final DateTime createdAt;

  /// 문서 데이터를 [PostReply]로 변환한다. 변환할 수 없으면 `null`.
  static PostReply? tryParse({
    required String? id,
    required Map<String, dynamic>? data,
    required String fallbackContent,
    required String fallbackAuthor,
    DateTime? now,
  }) {
    final String? documentId = DocumentParsing.readId(id);
    if (documentId == null || data == null) {
      return null;
    }
    return PostReply(
      id: documentId,
      content: DocumentParsing.readText(data['content'], fallback: fallbackContent),
      authorId: DocumentParsing.readText(
        data['authorId'],
        fallback: fallbackAuthor,
      ),
      authorNickname: DocumentParsing.readText(
        data['authorNickname'],
        fallback: fallbackAuthor,
      ),
      createdAt:
          DocumentParsing.readTimestamp(data['createdAt']) ?? (now ?? DateTime.now()),
    );
  }

  @override
  String toString() => 'PostReply($id)';
}

/// 게시물 댓글 모델(대댓글 목록 포함).
final class PostComment {
  const PostComment({
    required this.id,
    required this.content,
    required this.authorId,
    required this.authorNickname,
    required this.createdAt,
    required this.replies,
  });

  /// 댓글 문서 ID.
  final String id;

  /// 내용(비어 있으면 대체 문구).
  final String content;

  /// 작성자 ID.
  final String authorId;

  /// 작성자 닉네임.
  final String authorNickname;

  /// 작성 시각.
  final DateTime createdAt;

  /// 대댓글 목록(수정 불가).
  final List<PostReply> replies;

  /// 대댓글 보유 여부.
  bool get hasReplies => replies.isNotEmpty;

  /// 문서 데이터를 [PostComment]로 변환한다. 변환할 수 없으면 `null`.
  static PostComment? tryParse({
    required String? id,
    required Map<String, dynamic>? data,
    required String fallbackContent,
    required String fallbackAuthor,
    required DateTime createdAtFallback,
    List<PostReply> replies = const <PostReply>[],
  }) {
    final String? documentId = DocumentParsing.readId(id);
    if (documentId == null || data == null) {
      return null;
    }
    return PostComment(
      id: documentId,
      content: DocumentParsing.readText(data['content'], fallback: fallbackContent),
      authorId: DocumentParsing.readText(
        data['authorId'],
        fallback: fallbackAuthor,
      ),
      authorNickname: DocumentParsing.readText(
        data['authorNickname'],
        fallback: fallbackAuthor,
      ),
      createdAt:
          DocumentParsing.readTimestamp(data['createdAt']) ?? createdAtFallback,
      replies: List<PostReply>.unmodifiable(replies),
    );
  }

  @override
  String toString() => 'PostComment($id, replies: ${replies.length})';
}
