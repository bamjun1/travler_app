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
      _isLoading = true;
    });

    try {
      QuerySnapshot commentSnapshot = await _firestore
          .collection('comments')
          .where('postId', isEqualTo: widget.postId)
          .orderBy('createdAt', descending: true)
          .limit(20)
          .get();

      List<Map<String, dynamic>> comments = [];
      for (var doc in commentSnapshot.docs) {
        final data = doc.data() as Map<String, dynamic>;
        final l10n = AppLocalizations.of(context)!; // 컨텍스트를 사용하여 l10n 인스턴스 가져오기

        QuerySnapshot replySnapshot = await _firestore
            .collection('replies')
            .where('commentId', isEqualTo: doc.id)
            .orderBy('createdAt', descending: true)
            .limit(10)
            .get();

        List<Map<String, dynamic>> replies = replySnapshot.docs.map((replyDoc) {
          final replyData = replyDoc.data() as Map<String, dynamic>;
          return {
            'id': replyDoc.id,
            'content': replyData['content'] as String? ?? l10n.noContent, // 다국어 적용
            'authorId': replyData['authorId'] as String? ?? l10n.unknown, // 다국어 적용
            'authorNickname': replyData['authorNickname'] as String? ?? l10n.unknown, // 다국어 적용
            'createdAt': (replyData['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
          };
        }).toList();

        comments.add({
          'id': doc.id,
          'content': data['content'] as String? ?? l10n.noContent, // 다국어 적용
          'authorId': data['authorId'] as String? ?? l10n.unknown, // 다국어 적용
          'authorNickname': data['authorNickname'] as String? ?? l10n.unknown, // 다국어 적용
          'createdAt': (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
          'replies': replies,
        });
      }

      setState(() {
        _comments = comments;
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context)!.commentsLoadError(e.toString()))), // 다국어 적용
        );
      }
      setState(() {
        _isLoading = false;
      });
    }
  }

  // _addComment: Firestore에 새 댓글 추가
  // 역할: 댓글 입력 처리 및 저장
  // 분류: 로직
  Future<void> _addComment() async {
    final l10n = AppLocalizations.of(context)!; // 컨텍스트를 사용하여 l10n 인스턴스 가져오기
    if (_commentController.text.isNotEmpty) {
      try {
        await _firestore.collection('comments').add({
          'postId': widget.postId,
          'content': _commentController.text,
          'authorId': widget.currentUserId,
          'authorNickname': widget.currentUserNickname ?? widget.currentUserId,
          'createdAt': Timestamp.now(),
        });
        _commentController.clear();
        _fetchComments();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.commentSaveError(e.toString()))), // 다국어 적용
          );
        }
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.enterCommentContentPrompt)), // 다국어 적용
        );
      }
    }
  }

  // _addReply: Firestore에 대댓글 추가
  // 역할: 대댓글 입력 처리 및 저장
  // 분류: 로직
  Future<void> _addReply(String commentId) async {
    final l10n = AppLocalizations.of(context)!; // 컨텍스트를 사용하여 l10n 인스턴스 가져오기
    final replyController = _replyControllers[commentId];
    if (replyController != null && replyController.text.isNotEmpty) {
      try {
        await _firestore.collection('replies').add({
          'commentId': commentId,
          'content': replyController.text,
          'authorId': widget.currentUserId,
          'authorNickname': widget.currentUserNickname ?? widget.currentUserId,
          'createdAt': Timestamp.now(),
        });
        replyController.clear();
        _fetchComments();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.replySaveError(e.toString()))), // 다국어 적용
          );
        }
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.enterReplyContentPrompt)), // 다국어 적용
        );
      }
    }
  }

  // build: 게시물 상세 및 댓글 UI 렌더링
  // 역할: 게시물 정보, 댓글 목록, 입력 필드 표시
  // 분류: 디자인
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!; // AppLocalizations 인스턴스 가져오기

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.postDetailTitle), // 다국어 적용
        elevation: 0,
        backgroundColor: Colors.white,
        titleTextStyle: const TextStyle(color: Colors.black, fontSize: 20, fontWeight: FontWeight.bold),
        iconTheme: const IconThemeData(color: Colors.black),
      ),
      body: Column(
        children: [
          // 게시물 및 댓글 목록 영역
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 게시물 제목
                    Text(
                      widget.title,
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    // 작성자 정보
                    Row(
                      children: [
                        const CircleAvatar(
                          radius: 16,
                          backgroundColor: Colors.grey,
                          child: Icon(Icons.person, color: Colors.white, size: 20),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.authorNickname,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                            ),
                            Text(
                              DateFormat('yyyy-MM-dd HH:mm').format(widget.createdAt),
                              style: const TextStyle(fontSize: 14, color: Colors.grey),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // 게시물 내용
                    Text(
                      widget.content,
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