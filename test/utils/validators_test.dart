import 'package:app_for_traveler/utils/validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Validators.validateLogin', () {
    test('ID와 비밀번호가 모두 있으면 통과한다', () {
      expect(
        Validators.validateLogin(id: 'user1', password: 'secret1'),
        isNull,
      );
    });

    test('ID가 비어 있으면 emptyCredentials를 반환한다', () {
      expect(
        Validators.validateLogin(id: '', password: 'secret1'),
        AuthValidationError.emptyCredentials,
      );
    });

    test('비밀번호가 비어 있으면 emptyCredentials를 반환한다', () {
      expect(
        Validators.validateLogin(id: 'user1', password: ''),
        AuthValidationError.emptyCredentials,
      );
    });

    test('공백만 있는 입력은 trim 후 빈 값으로 판정한다', () {
      expect(
        Validators.validateLogin(id: '   ', password: 'secret1'),
        AuthValidationError.emptyCredentials,
      );
      expect(
        Validators.validateLogin(id: 'user1', password: '   '),
        AuthValidationError.emptyCredentials,
      );
    });
  });

  group('Validators.validateSignUp', () {
    test('모든 값이 유효하면 통과한다', () {
      expect(
        Validators.validateSignUp(
          id: 'user2',
          password: 'secret1',
          confirmPassword: 'secret1',
        ),
        isNull,
      );
    });

    test('필수 값이 하나라도 비어 있으면 fieldsRequired를 반환한다', () {
      expect(
        Validators.validateSignUp(
          id: '',
          password: 'secret1',
          confirmPassword: 'secret1',
        ),
        AuthValidationError.fieldsRequired,
      );
      expect(
        Validators.validateSignUp(
          id: 'user2',
          password: '',
          confirmPassword: 'secret1',
        ),
        AuthValidationError.fieldsRequired,
      );
      expect(
        Validators.validateSignUp(
          id: 'user2',
          password: 'secret1',
          confirmPassword: '   ',
        ),
        AuthValidationError.fieldsRequired,
      );
    });

    test('비밀번호 확인이 다르면 passwordConfirmMismatch를 반환한다', () {
      expect(
        Validators.validateSignUp(
          id: 'user2',
          password: 'secret1',
          confirmPassword: 'secret2',
        ),
        AuthValidationError.passwordConfirmMismatch,
      );
    });

    test('비밀번호가 최소 길이 미만이면 passwordTooShort를 반환한다', () {
      expect(
        Validators.validateSignUp(
          id: 'user2',
          password: 'abcde',
          confirmPassword: 'abcde',
        ),
        AuthValidationError.passwordTooShort,
      );
    });

    test('비밀번호가 정확히 최소 길이면 통과한다', () {
      expect(
        Validators.validateSignUp(
          id: 'user2',
          password: 'abcdef',
          confirmPassword: 'abcdef',
        ),
        isNull,
      );
    });

    test('앞뒤 공백이 있는 비밀번호도 trim 후 비교한다', () {
      expect(
        Validators.validateSignUp(
          id: ' user2 ',
          password: ' secret1 ',
          confirmPassword: 'secret1',
        ),
        isNull,
      );
    });

    test('필수 값 누락이 비밀번호 불일치보다 우선한다', () {
      expect(
        Validators.validateSignUp(
          id: '',
          password: 'secret1',
          confirmPassword: 'other',
        ),
        AuthValidationError.fieldsRequired,
      );
    });
  });

  group('Validators.validateNickname', () {
    test('공백만 있는 닉네임은 empty를 반환한다', () {
      expect(
        Validators.validateNickname('   '),
        NicknameValidationError.empty,
      );
    });

    test('최대 길이를 넘으면 tooLong을 반환한다', () {
      final String tooLong =
          'a' * (Validators.maxNicknameLength + 1);
      expect(
        Validators.validateNickname(tooLong),
        NicknameValidationError.tooLong,
      );
    });

    test('최대 길이와 같으면 통과한다', () {
      final String edge = 'a' * Validators.maxNicknameLength;
      expect(Validators.validateNickname(edge), isNull);
    });

    test('앞뒤 공백은 제거 후 길이를 계산한다', () {
      final String edge =
          '  ${'a' * Validators.maxNicknameLength}  ';
      expect(Validators.validateNickname(edge), isNull);
    });

    test('일반 닉네임은 통과한다', () {
      expect(Validators.validateNickname(' 탐험가 '), isNull);
      expect(Validators.normalizeNickname(' 탐험가 '), '탐험가');
    });
  });
}
