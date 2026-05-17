import 'dart:async';

import 'package:app_for_traveler/core/core.dart';
import 'package:app_for_traveler/models/user_profile.dart';
import 'package:app_for_traveler/screens/loginScreen.dart';
import 'package:app_for_traveler/services/user_repository.dart';
import 'package:app_for_traveler/utils/validators.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';

// 마이페이지 화면 StatefulWidget
// 역할: 사용자 프로필 관리 및 찜한 장소 목록 표시
class MyPageScreen extends StatefulWidget {
  /// 현재 사용자 ID.
  final String currentUserId;

  /// 로그아웃 콜백.
  final Function(String?) onLogout;

  /// 장소 선택 콜백.
  final Function(String) onPlaceSelected;

  /// 사용자 저장소. 지정하지 않으면 Firestore 기반 구현을 사용한다.
  final UserRepository? repository;

  const MyPageScreen({
    super.key,
    required this.currentUserId,
    required this.onLogout,
    required this.onPlaceSelected,
    this.repository,
  });

  @override
  _MyPageScreenState createState() => _MyPageScreenState();
}

// MyPageScreen 상태 관리 클래스
// 역할: 프로필(닉네임/찜 목록)을 AsyncState로 관리하고 실시간 스트림을 반영
class _MyPageScreenState extends State<MyPageScreen> {
  final TextEditingController _nicknameController = TextEditingController();
  late final UserRepository _repository;

  AsyncState<UserProfile?> _profileState = const AsyncIdle<UserProfile?>();
  AppError? _realtimeError; // 실시간 스트림 오류
  String? _errorMessage; // 닉네임 수정 검증/저장 오류
  bool _isUpdatingNickname = false; // 중복 수정 요청 방지
  bool _isLoggingOut = false; // 중복 로그아웃 방지
  bool _hasSyncedNickname = false; // 사용자 입력 덮어쓰기 방지
  StreamSubscription<Result<UserProfile?>>? _profileSubscription;
  final Map<String, Future<Result<String?>>> _placeNameFutures =
      <String, Future<Result<String?>>>{};

  // 찜한 장소 ID 목록
  List<String> get _favorites =>
      _profileState.dataOrNull?.favorites ?? const <String>[];

  // initState: 위젯 초기화, 사용자 데이터 로드 및 실시간 리스너 설정
  @override
  void initState() {
    super.initState();
    _repository =
        widget.repository ?? FirestoreUserRepository(FirebaseFirestore.instance);
    unawaited(_loadProfile());
    _subscribeProfile();
  }

  // dispose: 리스너 해제 및 리소스 정리
  @override
  void dispose() {
    _profileSubscription?.cancel();
    _nicknameController.dispose();
    super.dispose();
  }

  // _loadProfile: Firestore에서 사용자 프로필(닉네임, 찜 목록) 로드
  // 역할: 초기 사용자 데이터 조회 및 상태 업데이트(로딩/데이터/실패)
  Future<void> _loadProfile() async {
    if (_profileState.isLoading) {
      return;
    }

    setState(() {
      _profileState = const AsyncLoading<UserProfile?>();
    });

    final Result<UserProfile?> result =
        await _repository.fetchProfile(widget.currentUserId);
    if (!mounted) {
      return;
    }

    setState(() {
      if (result.isSuccess) {
        final UserProfile? profile = result.dataOrNull;
        if (profile == null) {
          _profileState = const AsyncFailure<UserProfile?>(
            AuthError(message: 'user_not_found', reason: 'user_not_found'),
          );
        } else {
          _profileState = AsyncData<UserProfile?>(profile);
          _syncNicknameController(profile.nickname);
        }
        return;
      }

      // 이미 실시간 스트림으로 데이터를 받은 경우 실패로 덮어쓰지 않는다.
      if (!_profileState.hasData) {
        _profileState = AsyncFailure<UserProfile?>(
          result.errorOrNull ?? const UnknownError(message: 'unknown error'),
        );
      }
    });
  }

  // _subscribeProfile: 프로필 실시간 스트림 구독
  // 역할: 찜 목록/닉네임 변경을 실시간으로 반영하고 오류는 상태로 보관
  void _subscribeProfile() {
    _profileSubscription = _repository
        .watchProfile(widget.currentUserId)
        .listen((Result<UserProfile?> result) {
      if (!mounted) {
        return;
      }

      if (result.isSuccess) {
        final UserProfile? profile = result.dataOrNull;
        if (profile == null) {
          return;
        }
        setState(() {
          _realtimeError = null;
          _profileState = AsyncData<UserProfile?>(profile);
          _syncNicknameController(profile.nickname);
        });
        return;
      }

      setState(() {
        _realtimeError =
            result.errorOrNull ?? const UnknownError(message: 'unknown error');
      });
    }, onError: (Object error, StackTrace stackTrace) {
      if (!mounted) {
        return;
      }
      setState(() {
        _realtimeError = ErrorMapper.toAppError(error, stackTrace: stackTrace);
      });
    });
  }

  // 사용자 입력을 덮어쓰지 않도록 최초 1회만 컨트롤러를 동기화한다.
  void _syncNicknameController(String nickname) {
    if (_hasSyncedNickname) {
      return;
    }
    _hasSyncedNickname = true;
    _nicknameController.text = nickname;
  }

  // 검증 실패 사유를 사용자 문구로 변환한다.
  String _nicknameErrorMessage(
    AppLocalizations l10n,
    NicknameValidationError error,
  ) =>
      switch (error) {
        NicknameValidationError.empty => l10n.enterNicknamePrompt,
        NicknameValidationError.tooLong => l10n.nicknameLengthWarning,
      };

  // _updateNickname: 저장소에 닉네임 업데이트
  // 역할: 입력 검증 후 닉네임 저장, 중복 요청 방지, 결과/오류 반영
  Future<void> _updateNickname() async {
    if (_isUpdatingNickname) {
      return;
    }
    final AppLocalizations? l10n = AppLocalizations.of(context);
    if (l10n == null) {
      return;
    }

    final String newNickname =
        Validators.normalizeNickname(_nicknameController.text);
    final NicknameValidationError? validationError =
        Validators.validateNickname(newNickname);
    if (validationError != null) {
      setState(() {
        _errorMessage = _nicknameErrorMessage(l10n, validationError);
      });
      return;
    }

    setState(() {
      _isUpdatingNickname = true;
      _errorMessage = null;
    });

    try {
      final Result<void> result = await _repository.updateNickname(
        widget.currentUserId,
        newNickname,
      );
      if (!mounted) {
        return;
      }

      if (result.isSuccess) {
        setState(() {
          final UserProfile? current = _profileState.dataOrNull;
          if (current != null) {
            _profileState = AsyncData<UserProfile?>(
              current.copyWith(nickname: newNickname),
            );
          }
          _errorMessage = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.nicknameUpdated)),
        );
        return;
      }

      final AppError error =
          result.errorOrNull ?? const UnknownError(message: 'unknown error');
      setState(() {
        _errorMessage = l10n.nicknameUpdateError(error.userMessage);
      });
    } finally {
      if (mounted) {
        setState(() {
          _isUpdatingNickname = false;
        });
      }
    }
  }

  // _logout: 로그아웃 처리 및 로그인 화면으로 이동
  void _logout() {
    if (_isLoggingOut) {
      return;
    }
    _isLoggingOut = true;
    widget.onLogout(null);
    Navigator.pushReplacement(
      context,
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            LoginScreen(onLogin: widget.onLogout),
      ),
    );
  }

  // 장소 이름 조회 결과를 캐시해 재빌드마다 재요청하지 않는다.
  Future<Result<String?>> _placeNameFuture(String placeId) {
    return _placeNameFutures.putIfAbsent(
      placeId,
      () => _repository.fetchPlaceName(placeId),
    );
  }

  // build: 프로필 및 찜 목록 탭 UI 렌더링
  // 역할: 마이페이지 UI 구성
  // 분류: 디자인
  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.myPageTitle(widget.currentUserId)),
          bottom: TabBar(
            tabs: [
              Tab(key: const Key('my_page_profile_tab'), text: l10n.profileTab),
              Tab(
                key: const Key('my_page_favorites_tab'),
                text: l10n.favoritesTab,
              ),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildProfileTab(l10n),
            _buildFavoritesTab(l10n),
          ],
        ),
      ),
    );
  }

  // 프로필 탭: 로딩/실패/데이터 상태 분기 + 닉네임 수정/로그아웃 UI
  Widget _buildProfileTab(AppLocalizations l10n) {
    final AppError? loadError = _profileState.errorOrNull;
    if (loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.userDataLoadError(loadError.userMessage),
                key: const Key('my_page_load_error'),
                style: const TextStyle(color: Colors.red),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12.0),
              ElevatedButton(
                key: const Key('my_page_retry_button'),
                onPressed: _loadProfile,
                child: Text(l10n.retryButton),
              ),
            ],
          ),
        ),
      );
    }

    final AppError? realtimeError = _realtimeError;

    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_profileState.isLoading)
            const Padding(
              padding: EdgeInsets.only(bottom: 8.0),
              child: LinearProgressIndicator(
                key: Key('my_page_loading_indicator'),
              ),
            ),
          Text(
            l10n.nicknameLabel,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8.0),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('my_page_nickname_field'),
                  controller: _nicknameController,
                  enabled: !_isUpdatingNickname,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8.0),
              ElevatedButton(
                key: const Key('my_page_update_nickname_button'),
                onPressed: _isUpdatingNickname ? null : _updateNickname,
                child: _isUpdatingNickname
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          key: Key('my_page_update_loading_indicator'),
                          strokeWidth: 2,
                        ),
                      )
                    : Text(l10n.modifyButton),
              ),
            ],
          ),
          if (_errorMessage != null)
            Padding(
              padding: const EdgeInsets.only(top: 8.0),
              child: Text(
                _errorMessage!,
                key: const Key('my_page_error_message'),
                style: const TextStyle(color: Colors.red),
              ),
            ),
          if (realtimeError != null)
            Padding(
              padding: const EdgeInsets.only(top: 8.0),
              child: Text(
                l10n.realtimeDataError(realtimeError.userMessage),
                key: const Key('my_page_realtime_error'),
                style: const TextStyle(color: Colors.red),
              ),
            ),
          const Spacer(),
          Align(
            alignment: Alignment.center,
            child: TextButton(
              key: const Key('my_page_logout_button'),
              onPressed: _logout,
              child: Text(l10n.logoutButton),
            ),
          ),
        ],
      ),
    );
  }

  // 찜한 목록 탭: 로딩/실패/빈 목록/목록 표시
  Widget _buildFavoritesTab(AppLocalizations l10n) {
    final List<String> favorites = _favorites;

    if (_profileState.isLoading && favorites.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(
          key: Key('my_page_favorites_loading_indicator'),
        ),
      );
    }

    final AppError? loadError = _profileState.errorOrNull;
    if (loadError != null && favorites.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Text(
            l10n.userDataLoadError(loadError.userMessage),
            key: const Key('my_page_favorites_error'),
            style: const TextStyle(color: Colors.red),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    if (favorites.isEmpty) {
      return Center(
        child: Text(
          l10n.noFavoritesMessage,
          key: const Key('my_page_empty_favorites'),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: ListView.builder(
        itemCount: favorites.length,
        itemBuilder: (BuildContext context, int index) {
          final String placeId = favorites[index];
          return ListTile(
            key: ValueKey<String>('my_page_favorite_$placeId'),
            title: FutureBuilder<Result<String?>>(
              future: _placeNameFuture(placeId),
              builder: (
                BuildContext context,
                AsyncSnapshot<Result<String?>> snapshot,
              ) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return Text(l10n.loadingText);
                }
                final String? name = snapshot.data?.dataOrNull;
                if (name == null || name.isEmpty) {
                  // 데이터를 가져오지 못하면 ID라도 표시한다.
                  return Text(placeId);
                }
                return Text(name);
              },
            ),
            onTap: () {
              widget.onPlaceSelected(placeId);
            },
          );
        },
      ),
    );
  }
}
