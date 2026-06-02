import 'package:app_for_traveler/models/notification_item.dart';
import 'package:app_for_traveler/screens/postDetailScreen.dart';
import 'package:app_for_traveler/utils/notification_feed.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:intl/intl.dart';

/// 알림 목록 화면.
///
/// 재난 알림과 댓글 알림을 하나로 합쳐 중복 제거·최신순 정렬 후 페이지 단위로
/// 노출한다. 댓글 알림은 게시물 상세로 이동하되, 게시물 ID가 비어 있으면
/// 이동하지 않고 오류 안내를 보여준다.
class NotificationScreen extends StatefulWidget {
  /// 재난/재해 경보 알림 원본 목록.
  final List<Map<String, dynamic>> disasterAlerts;

  /// 댓글 알림 원본 목록.
  final List<Map<String, dynamic>> commentAlerts;

  /// 현재 사용자 ID(게시물 상세 화면으로 전달).
  final String currentUserId;

  /// 현재 사용자 닉네임(게시물 상세 화면으로 전달).
  final String? currentUserNickname;

  /// 한 페이지에 노출할 알림 수.
  final int pageSize;

  const NotificationScreen({
    super.key,
    required this.disasterAlerts,
    required this.commentAlerts,
    required this.currentUserId,
    required this.currentUserNickname,
    this.pageSize = NotificationFeed.defaultPageSize,
  });

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  /// 현재까지 노출 중인 알림 수(페이지 누적).
  late int _visibleCount;

  @override
  void initState() {
    super.initState();
    _visibleCount = NotificationFeed.clampPageSize(widget.pageSize);
  }

  @override
  void didUpdateWidget(covariant NotificationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pageSize != widget.pageSize) {
      _visibleCount = NotificationFeed.clampPageSize(widget.pageSize);
    }
  }

  /// 알림 시각을 상대 시간(방금 전/N분 전/N시간 전/날짜)으로 변환한다.
  String _formatTimestamp(DateTime? time, AppLocalizations l10n) {
    if (time == null) {
      return '';
    }
    final DateTime now = DateTime.now();
    final Duration diff = now.difference(time);
    // 미래 시각(기기 시계 오차 등)은 방금 전으로 처리한다.
    if (diff.isNegative || diff.inMinutes < 1) {
      return l10n.justNow;
    }
    if (diff.inMinutes < 60) {
      return l10n.minutesAgo(diff.inMinutes);
    }
    if (diff.inHours < 24) {
      return l10n.hoursAgo(diff.inHours);
    }
    return DateFormat('yyyy-MM-dd HH:mm').format(time.toLocal());
  }

  /// 다음 페이지를 노출 목록에 추가한다.
  void _loadMore(int total) {
    setState(() {
      final int pageSize = NotificationFeed.clampPageSize(widget.pageSize);
      final int next = _visibleCount + pageSize;
      _visibleCount = next > total ? total : next;
    });
  }

  void _showNavigationError(AppLocalizations l10n) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.postDetailNavigationError)),
    );
  }

  /// 댓글 알림에서 게시물 상세로 이동한다.
  ///
  /// 게시물 ID가 없거나 이동 중 예외가 발생하면 화면 전환 대신 오류 안내를 보여준다.
  void _openPostDetail(NotificationItem notif, AppLocalizations l10n) {
    if (!notif.canOpenPost) {
      _showNavigationError(l10n);
      return;
    }
    try {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PostDetailScreen(
            postId: notif.postId!.trim(),
            title: notif.postTitle ?? l10n.noTitle,
            content: notif.postContent ?? l10n.noContent,
            authorId: notif.postAuthorId ?? l10n.unknown,
            authorNickname: notif.postAuthorNickname ?? l10n.unknown,
            createdAt: notif.postCreatedAt ?? DateTime.now(),
            currentUserId: widget.currentUserId,
            currentUserNickname: widget.currentUserNickname,
          ),
        ),
      );
    } catch (e) {
      _showNavigationError(l10n);
    }
  }

  Widget _buildTile(
    BuildContext context,
    AppLocalizations l10n,
    NotificationItem notif,
  ) {
    final bool isDisaster = notif.isDisaster;
    return ListTile(
      leading: Icon(
        isDisaster ? Icons.warning : Icons.comment,
        color: isDisaster ? Colors.red : Colors.blue,
      ),
      title: Text(
        isDisaster
            ? (notif.message ?? l10n.unknownDisasterMessage)
            : l10n.commentNotification(notif.nickname ?? l10n.someone),
      ),
      subtitle: Text(
        _formatTimestamp(notif.timestamp, l10n),
        style: const TextStyle(fontSize: 12, color: Colors.grey),
      ),
      onTap: isDisaster ? null : () => _openPostDetail(notif, l10n),
    );
  }

  Widget _buildLoadMoreButton(AppLocalizations l10n, int total) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Center(
        child: TextButton(
          key: const Key('notification_load_more_button'),
          onPressed: () => _loadMore(total),
          child: Text(l10n.loadMore),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    // 병합 + 중복 제거 + 최신순 정렬(원본 데이터의 중복 수집을 방어한다).
    final List<NotificationItem> allNotifications = NotificationFeed.merge(
      disasterAlerts: widget.disasterAlerts,
      commentAlerts: widget.commentAlerts,
    );
    final int pageSize = NotificationFeed.clampPageSize(widget.pageSize);
    final int visibleCount = allNotifications.length > _visibleCount
        ? _visibleCount
        : allNotifications.length;
    final List<NotificationItem> visibleNotifications =
        visibleCount <= 0
            ? const <NotificationItem>[]
            : allNotifications.sublist(0, visibleCount);
    final bool hasMore = allNotifications.length > visibleNotifications.length;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.notificationsTitle)),
      body: allNotifications.isEmpty
          ? Center(child: Text(l10n.noNotificationsMessage)) // '알림이 없습니다.'
          : ListView.builder(
        itemCount: allNotifications.length,
        itemBuilder: (context, index) {
          final notif = allNotifications[index];
          final isDisaster = notif['type'] == 'disaster';
          final timestamp = notif['timestamp'] as DateTime?;

          return ListTile(
            leading: Icon(
              isDisaster ? Icons.warning : Icons.comment,
              color: isDisaster ? Colors.red : Colors.blue,
            ),
            title: Text(
              isDisaster
                  ? (notif['message'] ?? l10n.unknownDisasterMessage) // '알 수 없는 재난 메시지'
                  : l10n.commentNotification(notif['nickname'] ?? l10n.someone), // '{nickname}님이 댓글을 남겼습니다'
            ),
            subtitle: Text(
              _formatTimestamp(timestamp, context), // context 전달
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
            onTap: isDisaster
                ? null
                : () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PostDetailScreen(
                    postId: notif['postId'],
                    title: notif['postTitle'],
                    content: notif['postContent'],
                    authorId: notif['postAuthorId'],
                    authorNickname: notif['postAuthorNickname'],
                    createdAt: notif['postCreatedAt'],
                    currentUserId: currentUserId,
                    currentUserNickname: currentUserNickname,
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}