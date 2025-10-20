import 'package:flutter/material.dart';
import 'package:app_for_traveler/screens/mapScreen.dart';
import 'package:app_for_traveler/hotspotCard.dart';
import 'package:app_for_traveler/screens/myPageScreen.dart';
import 'package:app_for_traveler/screens/boardScreen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:app_for_traveler/models/place.dart';
import 'dart:async';
import 'package:app_for_traveler/core/core.dart';
import 'package:app_for_traveler/services/disaster_api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:intl/intl.dart';
import 'notificationScreen.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart'; // 이 부분은 이미 추가되어 있습니다.
import 'package:app_for_traveler/main.dart'; // MyApp을 임포트

class HomeScreen extends StatefulWidget {
  final String currentUserId;
  final Function(String?) onLogout;

  const HomeScreen({
    super.key,
    required this.currentUserId,
    required this.onLogout,
  });

  @override
  _HomeScreenState createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  String? _selectedPlaceId;
  String? _currentUserNickname;
  Timer? _disasterCheckTimer;
  Set<int> _shownDisasterSNs = {};
  List<Map<String, dynamic>> _disasterAlerts = [];
  List<Map<String, dynamic>> _commentAlerts = [];

  @override
  void initState() {
    super.initState();
    _fetchCurrentUserNickname();
    _checkAndResetSNsIfNewDay();
    _startDisasterCheckTimer();
    _loadAllAlerts();
  }

  Future<void> _loadAllAlerts() async {
    final disasters = await _loadDisasterAlerts();
    final comments = await _loadCommentAlerts(widget.currentUserId);
    setState(() {
      _disasterAlerts = disasters;
      _commentAlerts = comments;
    });
  }

  Future<void> _checkAndResetSNsIfNewDay() async {
    final prefs = await SharedPreferences.getInstance();
    final today = _generateTodayKey();
    final lastSeenDate = prefs.getString('last_seen_date');

    if (lastSeenDate != today) {
      await prefs.remove('shown_sn_list');
      await prefs.remove('sn_time_map');
      await prefs.setString('last_seen_date', today);
    }

    final savedSnList = prefs.getStringList('shown_sn_list') ?? [];
    setState(() {
      _shownDisasterSNs = savedSnList.map(int.parse).toSet();
    });
  }

  String _generateTodayKey() {
    final now = DateTime.now();
    return '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
  }

  Future<void> _saveShownDisasterSNs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      'shown_sn_list',
      _shownDisasterSNs.map((e) => e.toString()).toList(),
    );
  }

  void _startDisasterCheckTimer() {
    _disasterCheckTimer = Timer.periodic(const Duration(seconds: 30), (_) async {
      final Result<List<Map<String, dynamic>>> result =
          await DisasterApiService().fetchTodayDisasterMessages();
      final List<Map<String, dynamic>> disasters = result.getOrElse((error) {
        AppLogger.forTag('HomeScreen').warning('재난 문자 확인 실패', error);
        return <Map<String, dynamic>>[];
      });

      for (final item in disasters) {
        final int sn = item['sn'];
        final String msg = item['msg'];

        if (!_shownDisasterSNs.contains(sn)) {
          _shownDisasterSNs.add(sn);
          await _saveShownDisasterSNs();
          if (mounted) _showDisasterAlert(msg);
        }
      }
    });
  }

  void _showDisasterAlert(String message) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.newDisasterAlertTitle), // 다국어 적용
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(AppLocalizations.of(context)!.confirm), // 다국어 적용
          ),
        ],
      ),
    );
  }

  Future<List<Map<String, dynamic>>> _loadDisasterAlerts() async {
    final prefs = await SharedPreferences.getInstance();
    final savedSnList = prefs.getStringList('shown_sn_list') ?? [];
    final savedTimeMap = prefs.getString('sn_time_map');
    final timeMap = savedTimeMap != null ? jsonDecode(savedTimeMap) as Map<String, dynamic> : {};

    final Result<List<Map<String, dynamic>>> result =
        await DisasterApiService().fetchTodayDisasterMessages();
    final List<Map<String, dynamic>> disasters = result.getOrElse((error) {
      AppLogger.forTag('HomeScreen').warning('재난 문자 목록 로드 실패', error);
      return <Map<String, dynamic>>[];
    });

    for (var d in disasters) {
      final snStr = d['sn'].toString();
      if (!timeMap.containsKey(snStr)) {
        timeMap[snStr] = (d['timestamp'] as DateTime).toIso8601String();
      }
    }

    await prefs.setString('sn_time_map', jsonEncode(timeMap));

    return disasters
        .where((d) => savedSnList.contains(d['sn'].toString()))
        .map((d) {
      final snStr = d['sn'].toString();
      final t = DateTime.tryParse(timeMap[snStr] ?? '') ?? d['timestamp'];
      return {
        'sn': d['sn'],
        'message': d['msg'],
        'timestamp': t,
      };
    })
        .toList();
  }

  Future<List<Map<String, dynamic>>> _loadCommentAlerts(String currentUserId) async {
    final firestore = FirebaseFirestore.instance;

    final myPostsSnapshot = await firestore
        .collection('posts')
        .where('authorId', isEqualTo: currentUserId)
        .get();

    List<Map<String, dynamic>> alerts = [];

    for (var postDoc in myPostsSnapshot.docs) {
      final postId = postDoc.id;
      final postData = postDoc.data();
      final postTitle = postData['title'] ?? '';
      final postContent = postData['content'] ?? '';
      final postCreatedAt = (postData['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now();
      final postAuthorNickname = postData['authorNickname'] ?? '알 수 없음';

      final commentSnapshot = await firestore
          .collection('comments')
          .where('postId', isEqualTo: postId)
          .orderBy('createdAt', descending: true)
          .limit(10)
          .get();

      for (var commentDoc in commentSnapshot.docs) {
        final commentData = commentDoc.data();
        if (commentData['authorId'] != currentUserId) {
          alerts.add({
            'nickname': commentData['authorNickname'] ?? '알 수 없음',
            'postId': postId,
            'postTitle': postTitle,
            'postContent': postContent,
            'postAuthorId': currentUserId,
            'postAuthorNickname': postAuthorNickname,
            'postCreatedAt': postCreatedAt,
            'timestamp': (commentData['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
          });
        }
      }
    }

    return alerts;
  }

  @override
  void dispose() {
    _disasterCheckTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetchCurrentUserNickname() async {
    try {
      DocumentSnapshot userDoc = await FirebaseFirestore.instance.collection('users').doc(widget.currentUserId).get();
      if (userDoc.exists) {
        setState(() {
          _currentUserNickname = (userDoc.data() as Map<String, dynamic>)['nickname'] as String? ?? widget.currentUserId;
        });
      } else {
        setState(() {
          _currentUserNickname = widget.currentUserId;
        });
      }
    } catch (e) {
      setState(() {
        _currentUserNickname = widget.currentUserId;
      });
    }
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
      if (index != 1) {
        _selectedPlaceId = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!; // AppLocalizations 인스턴스 가져오기

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.appName), // 다국어 적용
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        actions: [
          // 기존 알림 버튼
          IconButton(
            icon: const Icon(Icons.notifications),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => NotificationScreen(
                    disasterAlerts: _disasterAlerts,
                    commentAlerts: _commentAlerts,
                    currentUserId: widget.currentUserId,
                    currentUserNickname: _currentUserNickname,
                  ),
                ),
              );
            },
          ),
          // --- 언어 선택 버튼 추가 ---
          PopupMenuButton<Locale>(
            onSelected: (Locale newLocale) {
              // main.dart에 정의된 MyApp의 setLocale 메서드 호출
              MyApp.of(context)?.setLocale(newLocale);
            },
            itemBuilder: (BuildContext context) => <PopupMenuEntry<Locale>>[
              // 영어 선택 옵션
              PopupMenuItem<Locale>(
                value: const Locale('en'),
                child: Text(l10n.languageEnglish), // "영어" (ARB에서 가져옴)
              ),
              // 한국어 선택 옵션
              PopupMenuItem<Locale>(
                value: const Locale('ko'),
                child: Text(l10n.languageKorean), // "한국어" (ARB에서 가져옴)
              ),
            ],
            icon: const Icon(Icons.language), // 언어 아이콘
          ),
          // --------------------------
        ],
      ),
      body: _selectedIndex == 0
          ? const HomeContent()
          : _selectedIndex == 1
          ? MapScreen(
        currentUserId: widget.currentUserId,
        selectedPlaceId: _selectedPlaceId,
        key: const ValueKey('map_screen'),
      )
          : _selectedIndex == 2
          ? BoardScreen(
        currentUserId: widget.currentUserId,
        currentUserNickname: _currentUserNickname,
      )
          : MyPageScreen(
        currentUserId: widget.currentUserId,
        onLogout: widget.onLogout,
        onPlaceSelected: (placeId) {
          setState(() {
            _selectedIndex = 1;
            _selectedPlaceId = placeId;
          });
        },
      ),
      bottomNavigationBar: BottomNavigationBar(
        items: [
          BottomNavigationBarItem(icon: const Icon(Icons.home), label: l10n.home), // 다국어 적용
          BottomNavigationBarItem(icon: const Icon(Icons.map), label: l10n.map), // 다국어 적용
          BottomNavigationBarItem(icon: const Icon(Icons.forum), label: l10n.board), // 다국어 적용
          BottomNavigationBarItem(icon: const Icon(Icons.person), label: l10n.myPage), // 다국어 적용
        ],
        currentIndex: _selectedIndex,
        selectedItemColor: Colors.blue,
        unselectedItemColor: Colors.grey,
        selectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold),
        unselectedLabelStyle: const TextStyle(color: Colors.grey),
        showUnselectedLabels: true,
        type: BottomNavigationBarType.fixed,
        onTap: _onItemTapped,
      ),
    );
  }
}

// 홈 화면 콘텐츠 StatefulWidget
// 역할: 추천, 인기 장소, 최근 게시물 표시
class HomeContent extends StatefulWidget {
  const HomeContent({super.key});

  @override
  _HomeContentState createState() => _HomeContentState();
}

// HomeContent 상태 관리 클래스
// 역할: Firestore 데이터 가져와 UI 업데이트
class _HomeContentState extends State<HomeContent> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  List<Map<String, dynamic>> _topPlaces = [];
  List<Map<String, dynamic>> _recentPosts = [];

  // initState: 위젯 초기화, 데이터 조회 시작
  // 역할: 데이터 초기화
  // 분류: 로직
  @override
  void initState() {
    super.initState();
    _fetchTopPlaces();
    _fetchRecentPosts();
  }

  // _fetchTopPlaces: Firestore에서 인기 장소 가져와 정렬 후 상태 업데이트
  // 역할: 장소 데이터 조회 및 처리
  // 분류: 로직
  Future<void> _fetchTopPlaces() async {
    try {
      QuerySnapshot placesSnapshot = await _firestore.collection('places').get();
      List<Map<String, dynamic>> places = placesSnapshot.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;
        final List<Review> reviews = <Review>[];
        final Object? rawReviews = data['reviews'];
        if (rawReviews is List) {
          for (final Object? rawReview in rawReviews) {
            final Review? review = Review.tryFromJson(rawReview);
            if (review != null) {
              reviews.add(review);
            }
          }
        }

        double averageRating = reviews.isNotEmpty
            ? reviews.map((r) => r.rating).reduce((a, b) => a + b) / reviews.length
            : 0.0;

        String? latestReview = reviews.isNotEmpty ? reviews.last.comment : null;

        return {
          'id': doc.id,
          'name': data['name'] as String? ?? AppLocalizations.of(context)!.unknown, // 다국어 적용
          'description': data['subcategory'] as String? ?? AppLocalizations.of(context)!.noDescription, // 다국어 적용
          'favoritedBy': List<String>.from(data['favoritedBy'] ?? []),
          'isUserAdded': data['isUserAdded'] as bool? ?? false,
          'averageRating': averageRating,
          'latestReview': latestReview,
        };
      }).toList();

      places.sort((a, b) {
        int compare = b['favoritedBy'].length.compareTo(a['favoritedBy'].length);
        if (compare == 0) {
          return a['name'].compareTo(b['name']);
        }
        return compare;
      });

      if (mounted) {
        setState(() {
          _topPlaces = places.take(10).toList();
        });
      }
    } catch (e) {
      // 오류 처리 추가 (선택 사항)
    }
  }

  // _fetchRecentPosts: Firestore에서 최근 3개 게시물 가져와 상태 업데이트
  // 역할: 게시물 데이터 조회
  // 분류: 로직
  Future<void> _fetchRecentPosts() async {
    try {
      QuerySnapshot postSnapshot = await _firestore
          .collection('posts')
          .orderBy('createdAt', descending: true)
          .limit(3)
          .get();

      List<Map<String, dynamic>> posts = postSnapshot.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;
        return {
          'id': doc.id,
          'title': data['title'] as String? ?? AppLocalizations.of(context)!.noTitle, // 다국어 적용
          'content': data['content'] as String? ?? AppLocalizations.of(context)!.noContent, // 다국어 적용
          'authorId': data['authorId'] as String? ?? AppLocalizations.of(context)!.unknown, // 다국어 적용
          'authorNickname': data['authorNickname'] as String? ?? AppLocalizations.of(context)!.unknown, // 다국어 적용
          'createdAt': (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
        };
      }).toList();

      if (mounted) {
        setState(() {
          _recentPosts = posts;
        });
      }
    } catch (e) {
      // 오류 처리 추가 (선택 사항)
    }
  }

  // build: 추천, 인기 장소, 최근 게시물 UI 렌더링
  // 역할: 화면 UI 구성
  // 분류: 디자인
  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const SizedBox(height: 20),
          // 추천 섹션: 날씨 기반 활동 제안 및 지도 화면 이동 버튼
          // 역할: 추천 UI 표시
          // 분류: 디자인
          Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(vertical: 16.0, horizontal: 16.0),
            padding: const EdgeInsets.all(20.0),
            decoration: BoxDecoration(
              color: Colors.lightBlue[50],
              borderRadius: BorderRadius.circular(12.0),
              boxShadow: [
                BoxShadow(
                  color: Colors.grey.withOpacity(0.3),
                  spreadRadius: 2,
                  blurRadius: 5,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  AppLocalizations.of(context)!.recommendationBasedOnCurrentStatus, // 다국어 적용
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.blue,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  AppLocalizations.of(context)!.indoorActivityRecommendation, // 다국어 적용
                  style: const TextStyle(fontSize: 18),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: () {
                    final homeState = context.findAncestorStateOfType<_HomeScreenState>();
                    homeState?._onItemTapped(1);
                  },
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    textStyle: const TextStyle(fontSize: 18),
                  ),
                  child: Text(AppLocalizations.of(context)!.viewIndoorCafeMap), // 다국어 적용
                ),
              ],
            ),
          ),
          const SizedBox(height: 30),
          // 인기 장소 섹션: 찜 수 기준 상위 10개 장소 표시 및 지도 이동
          // 역할: 인기 장소 UI 표시
          // 분류: 디자인
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppLocalizations.of(context)!.popularHotspotsTitle, // 다국어 적용
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 180,
                  child: _topPlaces.isEmpty
                      ? Center(child: Text(AppLocalizations.of(context)!.noPopularPlaces)) // 다국어 적용
                      : ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: _topPlaces.length,
                    itemBuilder: (context, index) {
                      final place = _topPlaces[index];
                      return HotspotCard(
                        title: place['name'],
                        description: place['description'],
                        averageRating: place['averageRating'],
                        latestReview: place['latestReview'],
                        onTap: () {
                          final homeState = context.findAncestorStateOfType<_HomeScreenState>();
                          homeState?.setState(() {
                            homeState._selectedIndex = 1;
                            homeState._selectedPlaceId = place['id'];
                          });
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 30),
          // 최근 게시물 섹션: 최신 3개 게시물 표시 및 게시판 이동
          // 역할: 게시물 UI 표시
          // 분류: 디자인
          Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(vertical: 16.0, horizontal: 16.0),
            padding: const EdgeInsets.all(16.0),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8.0),
              boxShadow: [
                BoxShadow(
                  color: Colors.grey.withOpacity(0.2),
                  spreadRadius: 1,
                  blurRadius: 3,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppLocalizations.of(context)!.recentPostsTitle, // 다국어 적용
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                _recentPosts.isEmpty
                    ? Text(
                  AppLocalizations.of(context)!.noPosts, // 다국어 적용
                  style: const TextStyle(fontSize: 16, color: Colors.grey),
                )
                    : ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _recentPosts.length,
                  itemBuilder: (context, index) {
                    final post = _recentPosts[index];
                    return ListTile(
                      title: Text(
                        post['title'] ?? AppLocalizations.of(context)!.noTitle, // 다국어 적용
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        AppLocalizations.of(context)!.author(post['authorNickname'] ?? AppLocalizations.of(context)!.unknown), // 다국어 적용
                        style: const TextStyle(fontSize: 14, color: Colors.grey),
                      ),
                      onTap: () {
                        final homeState = context.findAncestorStateOfType<_HomeScreenState>();
                        homeState?._onItemTapped(2);
                      },
                    );
                  },
                  separatorBuilder: (context, index) => const Divider(height: 1, color: Colors.grey),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: () {
                    final homeState = context.findAncestorStateOfType<_HomeScreenState>();
                    homeState?._onItemTapped(2);
                  },
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    textStyle: const TextStyle(fontSize: 16),
                  ),
                  child: Text(AppLocalizations.of(context)!.viewMorePosts), // 다국어 적용
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

}