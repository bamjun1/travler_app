import 'package:app_for_traveler/models/document_parsing.dart';
import 'package:flutter_test/flutter_test.dart';

/// `toDate()`를 제공하는 Firestore `Timestamp` 유사 객체.
class _FakeTimestamp {
  const _FakeTimestamp(this._value);

  final DateTime _value;

  DateTime toDate() => _value;
}

/// 타임스탬프로 변환할 수 없는 객체.
class _NotATimestamp {
  const _NotATimestamp();
}

void main() {
  group('DocumentParsing.readText', () {
    test('문자열은 앞뒤 공백을 제거해 반환한다', () {
      expect(DocumentParsing.readText('  hello  ', fallback: 'x'), 'hello');
    });

    test('빈/공백 문자열은 대체값을 반환한다', () {
      expect(DocumentParsing.readText('   ', fallback: 'fallback'), 'fallback');
      expect(DocumentParsing.readText('', fallback: 'fallback'), 'fallback');
    });

    test('문자열이 아닌 값은 숫자만 변환하고 나머지는 대체값을 반환한다', () {
      expect(DocumentParsing.readText(42, fallback: 'fallback'), '42');
      expect(DocumentParsing.readText(null, fallback: 'fallback'), 'fallback');
      expect(
        DocumentParsing.readText(<String, dynamic>{}, fallback: 'fallback'),
        'fallback',
      );
    });
  });

  group('DocumentParsing.readOptionalText', () {
    test('문자열은 trim 후 반환한다', () {
      expect(DocumentParsing.readOptionalText(' value '), 'value');
    });

    test('비어 있거나 지원하지 않는 타입이면 null', () {
      expect(DocumentParsing.readOptionalText('  '), isNull);
      expect(DocumentParsing.readOptionalText(null), isNull);
      expect(DocumentParsing.readOptionalText(true), isNull);
    });

    test('readId는 비어 있는 ID를 null로 정규화한다', () {
      expect(DocumentParsing.readId(' doc1 '), 'doc1');
      expect(DocumentParsing.readId(''), isNull);
      expect(DocumentParsing.readId(null), isNull);
    });
  });

  group('DocumentParsing.readTimestamp', () {
    test('DateTime은 그대로 반환한다', () {
      final DateTime value = DateTime(2026, 6, 24, 12, 0);
      expect(DocumentParsing.readTimestamp(value), value);
    });

    test('밀리초 epoch 정수는 DateTime으로 변환한다', () {
      final DateTime expected = DateTime.fromMillisecondsSinceEpoch(1000);
      expect(DocumentParsing.readTimestamp(1000), expected);
    });

    test('ISO-8601 문자열은 DateTime으로 변환한다', () {
      expect(
        DocumentParsing.readTimestamp('2026-06-24T12:00:00.000Z'),
        DateTime.parse('2026-06-24T12:00:00.000Z'),
      );
    });

    test('toDate()를 가진 객체는 변환 결과를 사용한다', () {
      final DateTime value = DateTime(2026, 1, 2, 3, 4);
      expect(DocumentParsing.readTimestamp(_FakeTimestamp(value)), value);
    });

    test('변환할 수 없는 값은 null을 반환한다', () {
      expect(DocumentParsing.readTimestamp(null), isNull);
      expect(DocumentParsing.readTimestamp('not-a-date'), isNull);
      expect(DocumentParsing.readTimestamp(const _NotATimestamp()), isNull);
      expect(DocumentParsing.readTimestamp(true), isNull);
      expect(DocumentParsing.readTimestamp(<String, dynamic>{}), isNull);
    });
  });
}
