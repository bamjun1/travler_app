// lib/models/user_profile.dart

/// 로그인 검증에 사용하는 사용자 자격 증명.
class UserCredentials {
  const UserCredentials({
    required this.id,
    required this.password,
  });

  /// 로그인 ID.
  final String id;

  /// 저장소에 보관된 비밀번호(현재 스키마상 평문).
  final String password;

  @override
  String toString() => 'UserCredentials(id: $id)';
}

/// 마이페이지에서 사용하는 사용자 프로필.
class UserProfile {
  const UserProfile({
    required this.id,
    required this.nickname,
    this.favorites = const <String>[],
  });

  /// 사용자 문서 ID(= 로그인 ID).
  final String id;

  /// 화면에 표시할 닉네임(비어 있으면 [id]로 대체).
  final String nickname;

  /// 찜한 장소 ID 목록(중복 제거·불변 목록).
  final List<String> favorites;

  /// Firestore 문서 데이터를 방어적으로 변환한다.
  ///
  /// - `nickname`이 없거나 공백/비문자열이면 [id]를 사용한다.
  /// - `favorites`가 목록이 아니면 빈 목록, 항목 중 비문자열/공백/중복은 건너뛴다.
  factory UserProfile.fromMap(String id, Map<String, dynamic> data) {
    final String normalizedId = id.trim();
    final Object? rawNickname = data['nickname'];
    final String trimmedNickname =
        rawNickname is String ? rawNickname.trim() : '';

    final String nickname = trimmedNickname.isNotEmpty
        ? trimmedNickname
        : (normalizedId.isNotEmpty ? normalizedId : 'unknown');

    return UserProfile(
      id: normalizedId,
      nickname: nickname,
      favorites: _parseFavorites(data['favorites']),
    );
  }

  static List<String> _parseFavorites(Object? raw) {
    if (raw is! Iterable) {
      return const <String>[];
    }
    final Set<String> seen = <String>{};
    final List<String> result = <String>[];
    for (final Object? item in raw) {
      if (item is! String) {
        continue;
      }
      final String value = item.trim();
      if (value.isEmpty || !seen.add(value)) {
        continue;
      }
      result.add(value);
    }
    return List<String>.unmodifiable(result);
  }

  /// 일부 필드만 교체한 새 프로필을 반환한다.
  UserProfile copyWith({
    String? nickname,
    List<String>? favorites,
  }) {
    return UserProfile(
      id: id,
      nickname: nickname ?? this.nickname,
      favorites: favorites == null
          ? this.favorites
          : List<String>.unmodifiable(favorites),
    );
  }

  @override
  String toString() =>
      'UserProfile(id: $id, nickname: $nickname, favorites: ${favorites.length})';
}
