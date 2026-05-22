import 'package:app_for_traveler/core/core.dart';
import 'package:app_for_traveler/models/board_post.dart';
import 'package:app_for_traveler/screens/postDetailScreen.dart';
import 'package:app_for_traveler/widgets/async_state_view.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:intl/intl.dart';

/// 게시판 화면.
///
/// 게시물 목록을 페이지 단위로 불러오고, 로딩/빈 목록/오류 상태를
/// [AsyncStateView]로 분기한다. 문서 ID가 비어 있는 게시물은 목록에서 제외한다.
class BoardScreen extends StatefulWidget {
  /// 현재 사용자 ID(새 글 작성자로 저장된다).
  final String currentUserId;

  /// 현재 사용자 닉네임(없으면 ID로 대체).
  final String? currentUserNickname;

  /// 한 번에 불러오는 게시물 수.
  final int pageSize;

  /// 기본 페이지 크기.
  static const int defaultPageSize = 20;

  /// 최대 페이지 크기(과도한 쿼리 방지).
  static const int maxPageSize = 50;

  const BoardScreen({
    super.key,
    required this.currentUserId,
    this.currentUserNickname,
    this.pageSize = defaultPageSize,
  });

  @override
  State<BoardScreen> createState() => _BoardScreenState();
}

class _BoardScreenState extends State<BoardScreen> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  AsyncState<List<BoardPost>> _state = const AsyncLoading<List<BoardPost>>();
  final List<BoardPost> _posts = <BoardPost>[];
  DocumentSnapshot<Map<String, dynamic>>? _lastDocument;
  bool _hasMore = false;
  bool _isLoadingMore = false;
  bool _isSavingPost = false;

  /// 보정된 페이지 크기(0 이하/과도한 값 방어).
  int get _pageSize {
    final int size = widget.pageSize;
    if (size <= 0) {
      return BoardScreen.defaultPageSize;
    }
    if (size > BoardScreen.maxPageSize) {
      return BoardScreen.maxPageSize;
    }
    return size;
  }

  @override
  void initState() {
    super.initState();
    _loadPosts();
  }

  void _showSnack(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  List<BoardPost> _parsePosts(
    QuerySnapshot<Map<String, dynamic>> snapshot,
    AppLocalizations l10n,
  ) {
    final List<BoardPost> posts = <BoardPost>[];
    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in snapshot.docs) {
      final BoardPost? post = BoardPost.tryParse(
        id: doc.id,
        data: doc.data(),
        fallbackTitle: l10n.noTitle,
        fallbackContent: l10n.noContent,
        fallbackAuthor: l10n.unknown,
      );
      if (post != null) {
        posts.add(post);
      }
    }
    return posts;
  }

  /// 첫 페이지를 불러온다(최초 진입/새로고침/글 작성 후 호출).
  Future<void> _loadPosts() async {
    if (!mounted) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    setState(() {
      _state = const AsyncLoading<List<BoardPost>>();
      _hasMore = false;
      _isLoadingMore = false;
      _lastDocument = null;
    });

    try {
      final QuerySnapshot<Map<String, dynamic>> snapshot = await _firestore
          .collection('posts')
          .orderBy('createdAt', descending: true)
          .limit(_pageSize)
          .get();

      final List<BoardPost> posts = _parsePosts(snapshot, l10n);
      if (!mounted) {
        return;
      }
      setState(() {
        _posts
          ..clear()
          ..addAll(posts);
        _lastDocument = snapshot.docs.isNotEmpty ? snapshot.docs.last : null;
        _hasMore = snapshot.docs.length == _pageSize;
        _state = AsyncData<List<BoardPost>>(
          List<BoardPost>.unmodifiable(_posts),
        );
      });
    } catch (e) {
      final AppError error = ErrorMapper.toAppError(e);
      AppLogger.app.error(
        '게시물 목록을 불러오지 못했습니다: ${error.message}',
        e,
        error.stackTrace,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _posts.clear();
        _lastDocument = null;
        _hasMore = false;
        _state = AsyncFailure<List<BoardPost>>(error);
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context)!.fetchPostsFailed)),
        );
      }
    }
  }

  void _showAddPostDialog() {
    final TextEditingController titleController = TextEditingController();
    final TextEditingController contentController = TextEditingController();

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(AppLocalizations.of(context)!.newPost),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleController,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context)!.title,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: contentController,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context)!.content,
                    border: const OutlineInputBorder(),
                  ),
                  maxLines: 5,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              child: Text(AppLocalizations.of(context)!.cancel),
            ),
            TextButton(
              onPressed: () async {
                if (titleController.text.isNotEmpty && contentController.text.isNotEmpty) {
                  try {
                    await _firestore.collection('posts').add({
                      'title': titleController.text,
                      'content': contentController.text,
                      'authorId': widget.currentUserId,
                      'authorNickname': widget.currentUserNickname ?? widget.currentUserId,
                      'createdAt': Timestamp.now(),
                    });
                    Navigator.pop(dialogContext);
                    _fetchPosts();
                  } catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(AppLocalizations.of(context)!.savePostError)),
                      );
                    }
                  }
                } else {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(AppLocalizations.of(context)!.enterTitleAndContent)),
                    );
                  }
                }
              },
              child: Text(AppLocalizations.of(context)!.submit),
            ),
          ],
        );
      },
    ).catchError((e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context)!.showDialogError)),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context)!.board),
        elevation: 0,
        backgroundColor: Colors.white,
        titleTextStyle: const TextStyle(color: Colors.black, fontSize: 20, fontWeight: FontWeight.bold),
        iconTheme: const IconThemeData(color: Colors.black),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _posts.isEmpty
          ? Center(
        child: Text(
          AppLocalizations.of(context)!.noPosts,
          style: const TextStyle(color: Colors.grey),
        ),
      )
          : ListView.separated(
        padding: const EdgeInsets.symmetric(vertical: 8.0),
        itemCount: _posts.length,
        itemBuilder: (context, index) {
          final post = _posts[index];
          return ListTile(
            leading: const CircleAvatar(
              radius: 20,
              backgroundColor: Colors.grey,
              child: Icon(Icons.person, color: Colors.white, size: 24),
            ),
            title: Row(
              children: [
                Text(
                  post['authorNickname'] ?? AppLocalizations.of(context)!.unknown,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: 8),
                Text(
                  DateFormat('yyyy-MM-dd HH:mm').format(post['createdAt']),
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 8.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    post['title'] ?? AppLocalizations.of(context)!.noTitle,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.black),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    post['content'] ?? AppLocalizations.of(context)!.noContent,
                    style: const TextStyle(fontSize: 14, color: Colors.black87),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            onTap: () async {
              try {
                if (mounted) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => PostDetailScreen(
                        postId: post['id'],
                        title: post['title'],
                        content: post['content'],
                        authorId: post['authorId'],
                        authorNickname: post['authorNickname'],
                        createdAt: post['createdAt'],
                        currentUserId: widget.currentUserId,
                        currentUserNickname: widget.currentUserNickname,
                      ),
                    ),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(AppLocalizations.of(context)!.postDetailNavigationError)),
                  );
                }
              }
            },
          );
        },
        separatorBuilder: (context, index) => const Divider(height: 1, color: Colors.grey),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddPostDialog,
        child: const Icon(Icons.add),
        tooltip: AppLocalizations.of(context)!.addPost,
        backgroundColor: Colors.blue,
      ),
    );
  }
}
