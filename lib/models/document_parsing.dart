// lib/models/document_parsing.dart

/// Firestore 문서 데이터(Map)처럼 신뢰할 수 없는 값을 안전하게 읽기 위한 헬퍼.
///
/// 모델 계층이 `Map<String, dynamic>`을 직접 캐스팅하면 필드 누락/타입 불일치로
/// 화면이 예외로 죽는다. 여기서는 항상 "문자열/타임스탬프 또는 대체값"을
/// 반환해 호출부가 방어 코드를 반복하지 않도록 한다.
abstract final class DocumentParsing {
  /// 문자열 값을 앞뒤 공백을 제거해 읽는다. 비어 있거나 문자열이 아니면 [fallback].
  static String readText(Object? raw, {required String fallback}) {
    if (raw is String) {
      final String trimmed = raw.trim();
      if (trimmed.isNotEmpty) {
        return trimmed;
      }
    }
    if (raw is num) {
      return raw.toString();
    }
    return fallback;
  }

  /// 문자열 값을 읽되, 없으면 `null`.
  static String? readOptionalText(Object? raw) {
    if (raw is String) {
      final String trimmed = raw.trim();
      if (trimmed.isNotEmpty) {
        return trimmed;
      }
    }
    if (raw is num) {
      return raw.toString();
    }
    return null;
  }

  /// 문서 ID를 읽는다. 비어 있으면 `null`.
  static String? readId(Object? raw) => readOptionalText(raw);

  /// 타임스탬프 값을 [DateTime]으로 변환한다. 변환할 수 없으면 `null`.
  ///
  /// - [DateTime]: 그대로 반환
  /// - `toDate()`를 제공하는 객체(예: Firestore `Timestamp`): 변환 결과 사용
  /// - `String`: ISO-8601 형식만 허용
  /// - `int`: 밀리초 epoch으로 간주
  static DateTime? readTimestamp(Object? raw) {
    if (raw == null) {
      return null;
    }
    if (raw is DateTime) {
      return raw;
    }
    if (raw is int) {
      return DateTime.fromMillisecondsSinceEpoch(raw);
    }
    if (raw is String) {
      return DateTime.tryParse(raw.trim());
    }
    try {
      final Object? converted = (raw as dynamic).toDate() as Object?;
      if (converted is DateTime) {
        return converted;
      }
    } catch (_) {
      // `toDate()`가 없는 객체는 타임스탬프가 아닌 것으로 간주한다.
    }
    return null;
  }
}
