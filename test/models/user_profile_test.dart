import 'package:app_for_traveler/models/user_profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('UserProfile.fromMap', () {
    test('정상 문서를 프로필로 변환한다', () {
      final UserProfile profile = UserProfile.fromMap('user1', <String, dynamic>{
        'nickname': ' 탐험가 ',
        'favorites': <dynamic>['place-1', 'place-2'],
      });

      expect(profile.id, 'user1');
      expect(profile.nickname, '탐험가');
      expect(profile.favorites, <String>['place-1', 'place-2']);
    });

    test('닉네임이 없거나 공백이면 id로 대체한다', () {
      expect(
        UserProfile.fromMap('user1', <String, dynamic>{}).nickname,
        'user1',
      );
      expect(
        UserProfile.fromMap('user1', <String, dynamic>{'nickname': '   '})
            .nickname,
        'user1',
      );
      expect(
        UserProfile.fromMap('user1', <String, dynamic>{'nickname': 42}).nickname,
        'user1',
      );
    });

    test('favorites의 비문자열/공백/중복 항목은 건너뛴다', () {
      final UserProfile profile = UserProfile.fromMap('user1', <String, dynamic>{
        'favorites': <dynamic>[
          'place-1',
          7,
          '',
          '  ',
          'place-1',
          ' place-2 ',
          null,
        ],
      });

      expect(profile.favorites, <String>['place-1', 'place-2']);
    });

    test('favorites가 목록이 아니면 빈 목록으로 정규화한다', () {
      expect(
        UserProfile.fromMap('user1', <String, dynamic>{'favorites': 'place-1'})
            .favorites,
        isEmpty,
      );
      expect(
        UserProfile.fromMap('user1', <String, dynamic>{'favorites': null})
            .favorites,
        isEmpty,
      );
    });

    test('favorites는 수정할 수 없는 목록이다', () {
      final UserProfile profile = UserProfile.fromMap('user1', <String, dynamic>{
        'favorites': <dynamic>['place-1'],
      });

      expect(
        () => profile.favorites.add('place-2'),
        throwsUnsupportedError,
      );
    });
  });

  group('UserProfile.copyWith', () {
    test('지정한 필드만 교체한다', () {
      final UserProfile original = UserProfile.fromMap('user1', <String, dynamic>{
        'nickname': '탐험가',
        'favorites': <dynamic>['place-1'],
      });

      final UserProfile updated = original.copyWith(nickname: '새탐험가');

      expect(updated.id, 'user1');
      expect(updated.nickname, '새탐험가');
      expect(updated.favorites, original.favorites);
    });
  });

  group('UserCredentials', () {
    test('id와 password를 보관한다', () {
      const UserCredentials credentials =
          UserCredentials(id: 'user1', password: 'secret1');

      expect(credentials.id, 'user1');
      expect(credentials.password, 'secret1');
      expect(credentials.toString(), isNot(contains('secret1')));
    });
  });
}
