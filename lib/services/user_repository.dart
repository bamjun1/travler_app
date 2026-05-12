import 'package:app_for_traveler/core/core.dart';
import 'package:app_for_traveler/models/user_profile.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// 사용자 인증/프로필 데이터 접근 계약.
///
/// 화면은 이 인터페이스에만 의존하므로 Firestore 없이도(테스트에서 가짜 구현으로)
/// 로그인/마이페이지 흐름을 검증할 수 있다.
abstract class UserRepository {
  /// 로그인 ID에 해당하는 자격 증명을 조회한다. 문서가 없으면 `Success(null)`.
  Future<Result<UserCredentials?>> findCredentials(String id);

  /// 새 사용자 문서를 생성한다.
  Future<Result<void>> createUser({
    required String id,
    required String password,
    String? nickname,
  });

  /// 사용자 프로필을 단건 조회한다. 문서가 없으면 `Success(null)`.
  Future<Result<UserProfile?>> fetchProfile(String userId);

  /// 사용자 프로필 실시간 스트림. 스트림 오류도 [Result] 실패로 전달한다.
  Stream<Result<UserProfile?>> watchProfile(String userId);

  /// 닉네임을 갱신한다.
  Future<Result<void>> updateNickname(String userId, String nickname);

  /// 장소 이름을 조회한다. 문서/이름이 없으면 `Success(null)`.
  Future<Result<String?>> fetchPlaceName(String placeId);
}

/// Firestore 기반 [UserRepository] 구현.
class FirestoreUserRepository implements UserRepository {
  FirestoreUserRepository(
    this._firestore, {
    String usersCollection = defaultUsersCollection,
    String placesCollection = defaultPlacesCollection,
  })  : _usersCollection = usersCollection,
        _placesCollection = placesCollection;

  /// 사용자 문서 컬렉션 이름.
  static const String defaultUsersCollection = 'users';

  /// 장소 문서 컬렉션 이름.
  static const String defaultPlacesCollection = 'places';

  final FirebaseFirestore _firestore;
  final String _usersCollection;
  final String _placesCollection;

  @override
  Future<Result<UserCredentials?>> findCredentials(String id) {
    return Result.guardAsync<UserCredentials?>(() async {
      final QuerySnapshot<Map<String, dynamic>> query = await _firestore
          .collection(_usersCollection)
          .where('id', isEqualTo: id)
          .limit(1)
          .get();

      if (query.docs.isEmpty) {
        return null;
      }

      final DocumentSnapshot<Map<String, dynamic>> doc = query.docs.first;
      final Map<String, dynamic> data =
          doc.data() ?? const <String, dynamic>{};
      final Object? rawPassword = data['password'];
      if (rawPassword is! String) {
        throw ParsingError(
          message: '사용자 문서에 비밀번호 필드가 없습니다: ${doc.id}',
          source: _usersCollection,
        );
      }

      final Object? rawId = data['id'];
      final String resolvedId =
          rawId is String && rawId.trim().isNotEmpty ? rawId.trim() : doc.id;
      return UserCredentials(id: resolvedId, password: rawPassword);
    });
  }

  @override
  Future<Result<void>> createUser({
    required String id,
    required String password,
    String? nickname,
  }) {
    return Result.guardAsync<void>(() async {
      final String trimmedNickname = (nickname ?? '').trim();
      final String resolvedNickname =
          trimmedNickname.isEmpty ? id : trimmedNickname;

      await _firestore.collection(_usersCollection).doc(id).set(
        <String, dynamic>{
          'id': id,
          'password': password,
          'nickname': resolvedNickname,
          'favorites': <String>[],
          'createdAt': FieldValue.serverTimestamp(),
        },
      );
    });
  }

  @override
  Future<Result<UserProfile?>> fetchProfile(String userId) {
    return Result.guardAsync<UserProfile?>(() async {
      final DocumentSnapshot<Map<String, dynamic>> doc =
          await _firestore.collection(_usersCollection).doc(userId).get();
      if (!doc.exists) {
        return null;
      }
      return UserProfile.fromMap(
        userId,
        doc.data() ?? const <String, dynamic>{},
      );
    });
  }

  @override
  Stream<Result<UserProfile?>> watchProfile(String userId) async* {
    final Stream<DocumentSnapshot<Map<String, dynamic>>> snapshots =
        _firestore.collection(_usersCollection).doc(userId).snapshots();

    final Stream<Result<UserProfile?>> results = snapshots
        .map<Result<UserProfile?>>(
      (DocumentSnapshot<Map<String, dynamic>> snapshot) {
        if (!snapshot.exists) {
          return const Success<UserProfile?>(null);
        }
        return Result.guard<UserProfile?>(
          () => UserProfile.fromMap(
            userId,
            snapshot.data() ?? const <String, dynamic>{},
          ),
        );
      },
    );

    try {
      await for (final Result<UserProfile?> result in results) {
        yield result;
      }
    } catch (error, stackTrace) {
      yield Failure<UserProfile?>(
        ErrorMapper.toAppError(error, stackTrace: stackTrace),
      );
    }
  }

  @override
  Future<Result<void>> updateNickname(String userId, String nickname) {
    return Result.guardAsync<void>(() async {
      await _firestore
          .collection(_usersCollection)
          .doc(userId)
          .update(<String, dynamic>{'nickname': nickname});
    });
  }

  @override
  Future<Result<String?>> fetchPlaceName(String placeId) {
    return Result.guardAsync<String?>(() async {
      final DocumentSnapshot<Map<String, dynamic>> doc =
          await _firestore.collection(_placesCollection).doc(placeId).get();
      if (!doc.exists) {
        return null;
      }
      final Object? rawName = doc.data()?['name'];
      if (rawName is! String) {
        return null;
      }
      final String name = rawName.trim();
      return name.isEmpty ? null : name;
    });
  }
}
