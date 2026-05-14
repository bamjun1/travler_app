// lib/utils/validators.dart

/// 로그인/회원가입 입력 검증 실패 사유.
enum AuthValidationError {
  /// 로그인에 필요한 ID 또는 비밀번호가 비어 있음.
  emptyCredentials,

  /// 회원가입에 필요한 필수 필드(ID/비밀번호/비밀번호 확인)가 비어 있음.
  fieldsRequired,

  /// 비밀번호와 비밀번호 확인 값이 서로 다름.
  passwordConfirmMismatch,

  /// 비밀번호가 [Validators.minPasswordLength]보다 짧음.
  passwordTooShort,
}

/// 닉네임 입력 검증 실패 사유.
enum NicknameValidationError {
  /// 닉네임이 비어 있음.
  empty,

  /// 닉네임이 [Validators.maxNicknameLength]보다 김.
  tooLong,
}

/// 화면과 분리된 순수 입력 검증/정규화 함수 모음.
///
/// 검증 규칙을 위젯에서 분리해 두어 단위 테스트가 가능하고,
/// 동일한 규칙을 로그인 화면과 마이페이지 화면에서 재사용한다.
abstract final class Validators {
  /// 비밀번호 최소 길이.
  static const int minPasswordLength = 6;

  /// 닉네임 최대 길이.
  static const int maxNicknameLength = 20;

  /// ID 앞뒤 공백 제거.
  static String normalizeId(String raw) => raw.trim();

  /// 비밀번호 앞뒤 공백 제거.
  static String normalizePassword(String raw) => raw.trim();

  /// 닉네임 앞뒤 공백 제거.
  static String normalizeNickname(String raw) => raw.trim();

  /// 로그인 입력 검증. 통과하면 `null`.
  static AuthValidationError? validateLogin({
    required String id,
    required String password,
  }) {
    final String normalizedId = normalizeId(id);
    final String normalizedPassword = normalizePassword(password);
    if (normalizedId.isEmpty || normalizedPassword.isEmpty) {
      return AuthValidationError.emptyCredentials;
    }
    return null;
  }

  /// 회원가입 입력 검증. 통과하면 `null`.
  ///
  /// 검증 순서: 필수 값 누락 → 비밀번호 확인 불일치 → 비밀번호 길이.
  static AuthValidationError? validateSignUp({
    required String id,
    required String password,
    required String confirmPassword,
  }) {
    final String normalizedId = normalizeId(id);
    final String normalizedPassword = normalizePassword(password);
    final String normalizedConfirm = normalizePassword(confirmPassword);

    if (normalizedId.isEmpty ||
        normalizedPassword.isEmpty ||
        normalizedConfirm.isEmpty) {
      return AuthValidationError.fieldsRequired;
    }
    if (normalizedPassword != normalizedConfirm) {
      return AuthValidationError.passwordConfirmMismatch;
    }
    if (normalizedPassword.length < minPasswordLength) {
      return AuthValidationError.passwordTooShort;
    }
    return null;
  }

  /// 닉네임 입력 검증. 통과하면 `null`.
  static NicknameValidationError? validateNickname(String nickname) {
    final String normalized = normalizeNickname(nickname);
    if (normalized.isEmpty) {
      return NicknameValidationError.empty;
    }
    if (normalized.length > maxNicknameLength) {
      return NicknameValidationError.tooLong;
    }
    return null;
  }
}
