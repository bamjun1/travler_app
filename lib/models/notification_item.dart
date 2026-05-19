// lib/models/notification_item.dart
import 'package:app_for_traveler/models/document_parsing.dart';

/// 알림 종류.
enum NotificationType {
  /// 재난/재해 경보 알림.
  disaster,

  /// 댓글 알림.
  comment,
}

/// 화면에 노출할 알림 한 건.
///
/// 원본 데이터는 `Map<String, dynamic>`이지만, 화면은 이 모델만 사용해
/// 필드 누락/타입 오류에 안전하게 동작한다.
final class NotificationItem {
  const NotificationItem({
    required this.type,
    required this.dedupeKey,
    this.message,
    this.nickname,
    this.timestamp,
    this.postId,
    this.postTitle,
    this.postContent,
    this.postAuthorId,
    this.postAuthorNickname,
    this.postCreatedAt,
  });

  /// 알림 종류.
  final NotificationType type;

  /// 중복 제거용 키(같은 키의 알림은 한 건만 노출).
  final String dedupeKey;

  /// 재난 알림 메시지.
  final String? message;

  /// 댓글 작성자 닉네임.
  final String? nickname;

  /// 알림 발생 시각.
  final DateTime? timestamp;

  /// 이동 대상 게시물 ID.
  final String? postId;

  /// 이동 대상 게시물 제목.
  final String? postTitle;

  /// 이동 대상 게시물 내용.
  final String? postContent;

  /// 이동 대상 게시물 작성자 ID.
  final String? postAuthorId;

  /// 이동 대상 게시물 작성자 닉네임.
  final String? postAuthorNickname;

  /// 이동 대상 게시물 작성 시각.
  final DateTime? postCreatedAt;

  /// 재난 알림 여부.
  bool get isDisaster => type == NotificationType.disaster;

  /// 댓글 알림 여부.
  bool get isComment => type == NotificationType.comment;

  /// 댓글 알림이 게시물 상세로 이동할 수 있는지 여부.
  ///
  /// 게시물 ID가 비어 있으면 이동 대신 오류 안내를 보여준다.
  bool get canOpenPost => isComment && postId != null && postId!.trim().isNotEmpty;

  /// 원본 맵을 [NotificationItem]으로 변환한다. 변환할 수 없으면 `null`.
  ///
  /// [now]는 timestamp가 없을 때 대체 키 생성에만 사용한다(정렬에는 사용하지 않음).
  static NotificationItem? tryParse({
    required NotificationType type,
    required Map<String, dynamic>? raw,
    DateTime? now,
  }) {
    if (raw == null) {
      return null;
    }

    final String? explicitId = DocumentParsing.readId(
      raw['id'] ?? raw['notificationId'],
    );
    final String? message = DocumentParsing.readOptionalText(raw['message']);
    final String? nickname = DocumentParsing.readOptionalText(raw['nickname']);
    final String? postId = DocumentParsing.readOptionalText(raw['postId']);
    final String? commentId = DocumentParsing.readOptionalText(raw['commentId']);

    final DateTime? timestamp = DocumentParsing.readTimestamp(raw['timestamp']) ??
        DocumentParsing.readTimestamp(raw['createdAt']);

    // 노출할 내용이 전혀 없는 항목은 목록에서 제외한다.
    if (explicitId == null &&
        message == null &&
        nickname == null &&
        postId == null) {
      return null;
    }

    final String dedupeKey = explicitId != null
        ? '${type.name}:$explicitId'
        : _buildFallbackKey(
            type: type,
            message: message,
            nickname: nickname,
            postId: postId,
            commentId: commentId,
            timestamp: timestamp,
          );

    return NotificationItem(
      type: type,
      dedupeKey: dedupeKey,
      message: message,
      nickname: nickname,
      timestamp: timestamp,
      postId: postId,
      postTitle: DocumentParsing.readOptionalText(raw['postTitle']),
      postContent: DocumentParsing.readOptionalText(raw['postContent']),
      postAuthorId: DocumentParsing.readOptionalText(raw['postAuthorId']),
      postAuthorNickname:
          DocumentParsing.readOptionalText(raw['postAuthorNickname']),
      postCreatedAt: DocumentParsing.readTimestamp(raw['postCreatedAt']),
    );
  }

  /// 명시적 ID가 없는 알림의 중복 판별 키를 만든다.
  ///
  /// 같은 재난 메시지/같은 댓글 알림이 여러 경로로 중복 수집되는 경우를
  /// 잡아내기 위해 종류·대상·내용·시각을 조합한다.
  static String _buildFallbackKey({
    required NotificationType type,
    required String? message,
    required String? nickname,
    required String? postId,
    required String? commentId,
    required DateTime? timestamp,
  }) {
    final String timeKey = timestamp == null
        ? 'none'
        : timestamp.toUtc().millisecondsSinceEpoch.toString();
    return <String>[
      type.name,
      postId ?? '',
      commentId ?? '',
      message ?? '',
      nickname ?? '',
      timeKey,
    ].join('|');
  }

  @override
  String toString() => 'NotificationItem($type, $dedupeKey)';
}
