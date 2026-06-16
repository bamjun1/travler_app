import 'package:app_for_traveler/core/core.dart';
import 'package:app_for_traveler/models/board_post.dart';
import 'package:app_for_traveler/widgets/async_state_view.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:intl/intl.dart';

/// 게시물 상세 화면.
///
/// 게시물 본문과 댓글/대댓글을 표시하고 댓글/대댓글을 작성할 수 있다.
/// 게시물 ID가 비어 있으면 Firestore를 조회하지 않고 오류 상태를 보여준다.
class PostDetailScreen extends StatefulWidget {
  /// 게시물 문서 ID.
  final String postId;

  /// 게시물 제목.
  final String title;

  /// 게시물 본문.
  final String content;

  /// 게시물 작성자 ID.
  final String authorId;

  /// 게시물 작성자 닉네임.
  final String authorNickname;

  /// 게시물 작성 시각.
  final DateTime createdAt;

  /// 현재 사용자 ID.
  final String currentUserId;

  /// 현재 사용자 닉네임(없으면 ID로 대체).
  final String? currentUserNickname;

  /// 한 번에 불러오는 댓글 수.
  final int commentLimit;

  /// 댓글당 한 번에 불러오는 대댓글 수.
  final int replyLimit;

  /// 기본 댓글 조회 상한.
  static const int defaultCommentLimit = 20;

  /// 기본 대댓글 조회 상한.
  static const int defaultReplyLimit = 10;

  const PostDetailScreen({
    super.key,
    required this.postId,
    required this.title,
    required this.content,
    required this.authorId,
    required this.authorNickname,
    required this.createdAt,
    required this.currentUserId,
    this.currentUserNickname,
    this.commentLimit = defaultCommentLimit,
    this.replyLimit = defaultReplyLimit,
  });

  @override
  State<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends State<PostDetailScreen> {
  /// Firestore 인스턴스(필요 시점에 조회해 테스트/초기화 순서에 안전하다).
  FirebaseFirestore get _firestore => FirebaseFirestore.instance;
  final TextEditingController _commentController = TextEditingController();
  final Map<String, TextEditingController> _replyControllers =
      <String, TextEditingController>{};

  AsyncState<List<PostComment>> _commentsState =
      const AsyncLoading<List<PostComment>>();
  bool _isSubmittingComment = false;
  final Set<String> _submittingReplies = <String>{};

  /// 게시물 ID가 비어 있으면 상세 조회/댓글 작성이 불가능하다.
  bool get _hasValidPostId => widget.postId.trim().isNotEmpty;

  /// 댓글 조회 상한(0 이하 방어).
  int get _commentLimit =>
      widget.commentLimit > 0 ? widget.commentLimit : PostDetailScreen.defaultCommentLimit;

  /// 대댓글 조회 상한(0 이하 방어).
  int get _replyLimit =>
      widget.replyLimit > 0 ? widget.replyLimit : PostDetailScreen.defaultReplyLimit;

  @override
  void initState() {
    super.initState();
    if (_hasValidPostId) {
      _fetchComments();
    } else {
      _commentsState = const AsyncFailure<List<PostComment>>(
        ValidationError(message: '게시물 ID가 비어 있습니다.', field: 'postId'),
      );
    }
  }

  @override
  void dispose() {
    _commentController.dispose();
    for (final TextEditingController controller in _replyControllers.values) {
      controller.dispose();
    }
    _replyControllers.clear();
    super.dispose();
  }

  void _showSnack(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  /// 사라진 댓글의 대댓글 입력 컨트롤러를 정리한다(메모리 누수 방지).
  void _pruneReplyControllers(Set<String> aliveCommentIds) {
    final List<String> staleIds = _replyControllers.keys
        .where((String id) => !aliveCommentIds.contains(id))
        .toList();
    for (final String id in staleIds) {
      _replyControllers.remove(id)?.dispose();
    }
  }

  /// 댓글/대댓글 목록을 불러온다.
  Future<void> _fetchComments() async {
    if (!mounted) {
      return;
    }
    if (!_hasValidPostId) {
      setState(() {
        _commentsState = const AsyncFailure<List<PostComment>>(
          ValidationError(message: '게시물 ID가 비어 있습니다.', field: 'postId'),
        );
      });
      return;
    }

    final AppLocalizations l10n = AppLocalizations.of(context)!;
    setState(() {
      _commentsState = const AsyncLoading<List<PostComment>>();
    });

    try {
      final QuerySnapshot<Map<String, dynamic>> commentSnapshot =
          await _firestore
              .collection('comments')
              .where('postId', isEqualTo: widget.postId.trim())
              .orderBy('createdAt', descending: true)
              .limit(_commentLimit)
              .get();

      final List<PostComment> comments = <PostComment>[];
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
          in commentSnapshot.docs) {
        final List<PostReply> replies = await _fetchReplies(doc.id, l10n);
        final PostComment? comment = PostComment.tryParse(
          id: doc.id,
          data: doc.data(),
          fallbackContent: l10n.noContent,
          fallbackAuthor: l10n.unknown,
          createdAtFallback: DateTime.now(),
          replies: replies,
        );
        if (comment != null) {
          comments.add(comment);
        }
      }

      if (!mounted) {
        return;
      }
      setState(() {
        _pruneReplyControllers(
          comments.map((PostComment comment) => comment.id).toSet(),
        );
        _commentsState = AsyncData<List<PostComment>>(
          List<PostComment>.unmodifiable(comments),
        );
      });
    } catch (e) {
      final AppError error = ErrorMapper.toAppError(e);
      AppLogger.app.error(
        '댓글을 불러오지 못했습니다: ${error.message}',
        e,
        error.stackTrace,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _commentsState = AsyncFailure<List<PostComment>>(error);
      });
      _showSnack(l10n.commentsLoadError(error.message));
    }
  }

  /// 특정 댓글의 대댓글을 불러온다.
  ///
  /// 대댓글 조회 실패는 해당 댓글의 대댓글만 비워 두고 화면 전체는 유지한다.
  Future<List<PostReply>> _fetchReplies(
    String commentId,
    AppLocalizations l10n,
  ) async {
    if (commentId.trim().isEmpty) {
      return const <PostReply>[];
    }
    try {
      final QuerySnapshot<Map<String, dynamic>> replySnapshot =
          await _firestore
              .collection('replies')
              .where('commentId', isEqualTo: commentId)
              .orderBy('createdAt', descending: true)
              .limit(_replyLimit)
              .get();

      final List<PostReply> replies = <PostReply>[];
      for (final QueryDocumentSnapshot<Map<String, dynamic>> replyDoc
          in replySnapshot.docs) {
        final PostReply? reply = PostReply.tryParse(
          id: replyDoc.id,
          data: replyDoc.data(),
          fallbackContent: l10n.noContent,
          fallbackAuthor: l10n.unknown,
        );
        if (reply != null) {
          replies.add(reply);
        }
      }
      return replies;
    } catch (e) {
      AppLogger.app.error('대댓글을 불러오지 못했습니다: $e', e);
      return const <PostReply>[];
    }
  }

  /// 새 댓글을 저장한다.
  ///
  /// 공백만 입력된 경우/이미 저장 중인 경우/게시물 ID가 없는 경우는 저장하지 않는다.
  Future<void> _addComment() async {
    if (_isSubmittingComment) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    final String content = _commentController.text.trim();
    if (!_hasValidPostId) {
      _showSnack(l10n.commentsLoadError(l10n.unknown));
      return;
    }
    if (content.isEmpty) {
      _showSnack(l10n.enterCommentContentPrompt);
      return;
    }

    setState(() {
      _isSubmittingComment = true;
    });
    try {
      await _firestore.collection('comments').add(<String, dynamic>{
        'postId': widget.postId.trim(),
        'content': content,
        'authorId': widget.currentUserId,
        'authorNickname': widget.currentUserNickname ?? widget.currentUserId,
        'createdAt': Timestamp.now(),
      });
      _commentController.clear();
      if (!mounted) {
        return;
      }
      setState(() {
        _isSubmittingComment = false;
      });
      await _fetchComments();
    } catch (e) {
      final AppError error = ErrorMapper.toAppError(e);
      AppLogger.app.error(
        '댓글을 저장하지 못했습니다: ${error.message}',
        e,
        error.stackTrace,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _isSubmittingComment = false;
      });
      _showSnack(l10n.commentSaveError(error.message));
    }
  }

  /// 특정 댓글의 대댓글을 저장한다.
  Future<void> _addReply(String commentId) async {
    if (_submittingReplies.contains(commentId)) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    final TextEditingController? replyController =
        _replyControllers[commentId];
    final String content = replyController?.text.trim() ?? '';
    if (commentId.trim().isEmpty) {
      _showSnack(l10n.commentsLoadError(l10n.unknown));
      return;
    }
    if (replyController == null || content.isEmpty) {
      _showSnack(l10n.enterReplyContentPrompt);
      return;
    }

    setState(() {
      _submittingReplies.add(commentId);
    });
    try {
      await _firestore.collection('replies').add(<String, dynamic>{
        'commentId': commentId,
        'content': content,
        'authorId': widget.currentUserId,
        'authorNickname': widget.currentUserNickname ?? widget.currentUserId,
        'createdAt': Timestamp.now(),
      });
      replyController.clear();
      if (!mounted) {
        return;
      }
      setState(() {
        _submittingReplies.remove(commentId);
      });
      await _fetchComments();
    } catch (e) {
      final AppError error = ErrorMapper.toAppError(e);
      AppLogger.app.error(
        '대댓글을 저장하지 못했습니다: ${error.message}',
        e,
        error.stackTrace,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _submittingReplies.remove(commentId);
      });
      _showSnack(l10n.replySaveError(error.message));
    }
  }

  /// 댓글 영역 오류 문구를 만든다.
  String _commentsErrorMessage(AppLocalizations l10n, AppError error) {
    if (error is ValidationError && error.field == 'postId') {
      return l10n.commentsLoadError(l10n.unknown);
    }
    return l10n.commentsLoadError(error.message);
  }

  Widget _buildReplyTile(
    BuildContext context,
    AppLocalizations l10n,
    PostReply reply,
  ) {
    return Padding(
      key: Key('reply_${reply.id}'),
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const CircleAvatar(
            radius: 12,
            backgroundColor: Colors.grey,
            child: Icon(Icons.person, color: Colors.white, size: 16),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        reply.authorNickname,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      DateFormat('yyyy-MM-dd HH:mm').format(reply.createdAt),
                      style: const TextStyle(fontSize: 10, color: Colors.grey),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  reply.content,
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCommentTile(
    BuildContext context,
    AppLocalizations l10n,
    PostComment comment,
  ) {
    final TextEditingController replyController = _replyControllers
        .putIfAbsent(comment.id, () => TextEditingController());
    final bool isSubmittingReply = _submittingReplies.contains(comment.id);

    return Padding(
      key: Key('comment_${comment.id}'),
      padding: const EdgeInsets.only(bottom: 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const CircleAvatar(
                radius: 16,
                backgroundColor: Colors.grey,
                child: Icon(Icons.person, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            comment.authorNickname,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          DateFormat('yyyy-MM-dd HH:mm')
                              .format(comment.createdAt),
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      comment.content,
                      style: const TextStyle(fontSize: 14),
                    ),
                    const SizedBox(height: 8),
                    // 대댓글 입력 필드
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: TextField(
                            controller: replyController,
                            enabled: !isSubmittingReply,
                            decoration: InputDecoration(
                              hintText: l10n.replyHint,
                              hintStyle: const TextStyle(color: Colors.grey),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(20),
                                borderSide:
                                    const BorderSide(color: Colors.grey),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          key: Key('reply_submit_${comment.id}'),
                          onPressed: isSubmittingReply
                              ? null
                              : () => _addReply(comment.id),
                          child: Text(
                            l10n.writeButton,
                            style: const TextStyle(color: Colors.blue),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          // 대댓글 목록
          Padding(
            padding: const EdgeInsets.only(left: 44.0),
            child: comment.hasReplies
                ? ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: comment.replies.length,
                    itemBuilder: (BuildContext context, int replyIndex) =>
                        _buildReplyTile(
                      context,
                      l10n,
                      comment.replies[replyIndex],
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8.0),
                    child: Text(
                      l10n.noRepliesMessage,
                      style: const TextStyle(color: Colors.grey),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCommentInputBar(AppLocalizations l10n) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.grey.withOpacity(0.2),
            blurRadius: 5,
            offset: const Offset(0, -1),
          ),
        ],
      ),
      child: SafeArea(
        child: Row(
          children: <Widget>[
            const CircleAvatar(
              radius: 16,
              backgroundColor: Colors.grey,
              child: Icon(Icons.person, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                key: const Key('post_detail_comment_field'),
                controller: _commentController,
                enabled: !_isSubmittingComment && _hasValidPostId,
                decoration: InputDecoration(
                  hintText: l10n.commentHint,
                  hintStyle: const TextStyle(color: Colors.grey),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                    borderSide: const BorderSide(color: Colors.grey),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              key: const Key('post_detail_comment_submit'),
              onPressed:
                  _isSubmittingComment || !_hasValidPostId ? null : _addComment,
              child: Text(
                l10n.writeButton,
                style: const TextStyle(color: Colors.blue),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    final String title =
        widget.title.trim().isEmpty ? l10n.noTitle : widget.title.trim();
    final String content =
        widget.content.trim().isEmpty ? l10n.noContent : widget.content.trim();
    final String authorNickname = widget.authorNickname.trim().isEmpty
        ? l10n.unknown
        : widget.authorNickname.trim();

    return Scaffold(
      key: const Key('post_detail_screen'),
      appBar: AppBar(
        title: Text(l10n.postDetailTitle),
        elevation: 0,
        backgroundColor: Colors.white,
        titleTextStyle: const TextStyle(
          color: Colors.black,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
        iconTheme: const IconThemeData(color: Colors.black),
      ),
      body: Column(
        children: <Widget>[
          Expanded(
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      key: const Key('post_detail_title'),
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: <Widget>[
                        const CircleAvatar(
                          radius: 16,
                          backgroundColor: Colors.grey,
                          child: Icon(Icons.person, color: Colors.white, size: 20),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                authorNickname,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              Text(
                                DateFormat('yyyy-MM-dd HH:mm')
                                    .format(widget.createdAt),
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: Colors.grey,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      content,
                      key: const Key('post_detail_content'),
                      style: const TextStyle(fontSize: 16, height: 1.5),
                    ),
                    const SizedBox(height: 24),
                    const Divider(),
                    // 댓글 섹션 제목
                    Text(
                      l10n.commentsSectionTitle, // 다국어 적용
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    // 댓글 목록
                    _comments.isEmpty
                        ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16.0),
                      child: Center(child: Text(l10n.noCommentsMessage, style: const TextStyle(color: Colors.grey))), // 다국어 적용
                    )
                        : ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _comments.length,
                      itemBuilder: (context, index) {
                        final comment = _comments[index];
                        final commentId = comment['id'] as String;
                        if (!_replyControllers.containsKey(commentId)) {
                          _replyControllers[commentId] = TextEditingController();
                        }
                        final replies = comment['replies'] as List<dynamic>;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 16.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // 댓글 정보
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const CircleAvatar(
                                    radius: 16,
                                    backgroundColor: Colors.grey,
                                    child: Icon(Icons.person, color: Colors.white, size: 20),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(
                                              comment['authorNickname'] ?? l10n.unknown, // 다국어 적용
                                              style: const TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              DateFormat('yyyy-MM-dd HH:mm').format(comment['createdAt'] as DateTime),
                                              style: const TextStyle(fontSize: 12, color: Colors.grey),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          comment['content'] ?? l10n.noContent, // 다국어 적용
                                          style: const TextStyle(fontSize: 14),
                                        ),
                                        const SizedBox(height: 8),
                                        // 대댓글 입력 필드
                                        Row(
                                          children: [
                                            Expanded(
                                              child: TextField(
                                                controller: _replyControllers[commentId],
                                                decoration: InputDecoration(
                                                  hintText: l10n.replyHint, // 다국어 적용
                                                  hintStyle: const TextStyle(color: Colors.grey),
                                                  border: OutlineInputBorder(
                                                    borderRadius: BorderRadius.circular(20),
                                                    borderSide: const BorderSide(color: Colors.grey),
                                                  ),
                                                  contentPadding: const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                    vertical: 8,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            TextButton(
                                              onPressed: () => _addReply(commentId),
                                              child: Text(l10n.writeButton, style: const TextStyle(color: Colors.blue)), // 다국어 적용
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              // 대댓글 목록
                              Padding(
                                padding: const EdgeInsets.only(left: 44.0),
                                child: replies.isEmpty
                                    ? Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                                  child: Text(l10n.noRepliesMessage, style: const TextStyle(color: Colors.grey)), // 다국어 적용
                                )
                                    : ListView.builder(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  itemCount: replies.length,
                                  itemBuilder: (context, replyIndex) {
                                    final reply = replies[replyIndex];
                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 8.0),
                                      child: Row(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const CircleAvatar(
                                            radius: 12,
                                            backgroundColor: Colors.grey,
                                            child: Icon(Icons.person, color: Colors.white, size: 16),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Text(
                                                      reply['authorNickname'] ?? l10n.unknown, // 다국어 적용
                                                      style: const TextStyle(
                                                        fontSize: 12,
                                                        fontWeight: FontWeight.bold,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Text(
                                                      DateFormat('yyyy-MM-dd HH:mm').format(reply['createdAt'] as DateTime),
                                                      style: const TextStyle(fontSize: 10, color: Colors.grey),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  reply['content'] ?? l10n.noContent, // 다국어 적용
                                                  style: const TextStyle(fontSize: 12),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
          // 댓글 입력 필드
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.grey.withOpacity(0.2),
                  blurRadius: 5,
                  offset: const Offset(0, -1),
                ),
              ],
            ),
            child: SafeArea(
              child: Row(
                children: [
                  const CircleAvatar(
                    radius: 16,
                    backgroundColor: Colors.grey,
                    child: Icon(Icons.person, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _commentController,
                      decoration: InputDecoration(
                        hintText: l10n.commentHint, // 다국어 적용
                        hintStyle: const TextStyle(color: Colors.grey),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: const BorderSide(color: Colors.grey),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: _addComment,
                    child: Text(l10n.writeButton, style: const TextStyle(color: Colors.blue)), // 다국어 적용
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}