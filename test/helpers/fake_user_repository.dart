import 'dart:async';

import 'package:app_for_traveler/core/core.dart';
import 'package:app_for_traveler/models/user_profile.dart';
import 'package:app_for_traveler/services/user_repository.dart';

/// 테스트용 [UserRepository] 가짜 구현.
///
/// - 호출 기록(`*Calls`)을 남겨 중복 요청/검증 실패 시 호출 여부를 검증한다.
/// - `Completer`를 지정하면 응답을 지연시켜 로딩/중복 제출 상태를 검증한다.
/// - `watchProfile`은 [profileController]에 밀어 넣은 값을 그대로 전달한다.
class FakeUserRepository implements UserRepository {
  FakeUserRepository({Map<String, UserCredentials>? credentialsById})
      : credentialsById = credentialsById ?? <String, UserCredentials>{};

  /// 로그인 ID → 자격 증명 매핑.
  final Map<String, UserCredentials> credentialsById;

  /// 장소 ID → 장소 이름 매핑.
  final Map<String, String> placeNames = <String, String>{};

  /// `fetchProfile`/`watchProfile`이 반환할 프로필.
  UserProfile? profile;

  final List<String> findCredentialsCalls = <String>[];
  final List<String> createUserCalls = <String>[];
  final List<String> fetchProfileCalls = <String>[];
  final List<String> updateNicknameCalls = <String>[];
  final List<String> fetchPlaceNameCalls = <String>[];

  Completer<Result<UserCredentials?>>? findCredentialsCompleter;
  Completer<Result<void>>? createUserCompleter;
  Completer<Result<UserProfile?>>? fetchProfileCompleter;
  Completer<Result<void>>? updateNicknameCompleter;

  AppError? findCredentialsError;
  AppError? createUserError;
  AppError? fetchProfileError;
  AppError? updateNicknameError;

  final StreamController<Result<UserProfile?>> profileController =
      StreamController<Result<UserProfile?>>.broadcast();

  /// 스트림 컨트롤러 정리(테스트 tearDown에서 호출).
  void dispose() {
    unawaited(profileController.close());
  }

  @override
  Future<Result<UserCredentials?>> findCredentials(String id) {
    findCredentialsCalls.add(id);
    final Completer<Result<UserCredentials?>>? completer =
        findCredentialsCompleter;
    if (completer != null) {
      return completer.future;
    }
    final AppError? error = findCredentialsError;
    if (error != null) {
      return Future<Result<UserCredentials?>>.value(
        Failure<UserCredentials?>(error),
      );
    }
    return Future<Result<UserCredentials?>>.value(
      Success<UserCredentials?>(credentialsById[id]),
    );
  }

  @override
  Future<Result<void>> createUser({
    required String id,
    required String password,
    String? nickname,
  }) {
    createUserCalls.add(id);
    final Completer<Result<void>>? completer = createUserCompleter;
    if (completer != null) {
      return completer.future;
    }
    final AppError? error = createUserError;
    if (error != null) {
      return Future<Result<void>>.value(Result<void>.failure(error));
    }
    credentialsById[id] = UserCredentials(id: id, password: password);
    return Future<Result<void>>.value(Result<void>.success(null));
  }

  @override
  Future<Result<UserProfile?>> fetchProfile(String userId) {
    fetchProfileCalls.add(userId);
    final Completer<Result<UserProfile?>>? completer = fetchProfileCompleter;
    if (completer != null) {
      return completer.future;
    }
    final AppError? error = fetchProfileError;
    if (error != null) {
      return Future<Result<UserProfile?>>.value(
        Failure<UserProfile?>(error),
      );
    }
    return Future<Result<UserProfile?>>.value(Success<UserProfile?>(profile));
  }

  @override
  Stream<Result<UserProfile?>> watchProfile(String userId) =>
      profileController.stream;

  @override
  Future<Result<void>> updateNickname(String userId, String nickname) {
    updateNicknameCalls.add(nickname);
    final Completer<Result<void>>? completer = updateNicknameCompleter;
    if (completer != null) {
      return completer.future;
    }
    final AppError? error = updateNicknameError;
    if (error != null) {
      return Future<Result<void>>.value(Result<void>.failure(error));
    }
    final UserProfile? current = profile;
    if (current != null) {
      profile = current.copyWith(nickname: nickname);
    }
    return Future<Result<void>>.value(Result<void>.success(null));
  }

  @override
  Future<Result<String?>> fetchPlaceName(String placeId) {
    fetchPlaceNameCalls.add(placeId);
    return Future<Result<String?>>.value(Success<String?>(placeNames[placeId]));
  }
}
