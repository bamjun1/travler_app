import 'package:app_for_traveler/utils/app_localizations_extension.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// 앱 로컬라이제이션 delegate를 연결한 트리에서 [AppLocalizations]를 캡처한다.
Future<AppLocalizations> pumpAppLocalizations(
  WidgetTester tester,
  Locale locale,
) async {
  AppLocalizations? captured;
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (BuildContext context) {
          captured = AppLocalizations.of(context);
          return const SizedBox.shrink();
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
  return captured!;
}

const Map<String, String> _categoryLabelsEn = <String, String>{
  L10nCategoryKeys.emergencySafety: 'Emergency & Safety',
  L10nCategoryKeys.financeExchange: 'Financial & Exchange',
  L10nCategoryKeys.convenienceFacilities: 'Convenience Facilities',
  L10nCategoryKeys.publicWifi: 'Public Wi-Fi',
};

const Map<String, String> _categoryLabelsKo = <String, String>{
  L10nCategoryKeys.emergencySafety: '응급 & 안전',
  L10nCategoryKeys.financeExchange: '금융 & 환전',
  L10nCategoryKeys.convenienceFacilities: '편의시설',
  L10nCategoryKeys.publicWifi: '공공 와이파이',
};

const Map<String, String> _subcategoryLabelsEn = <String, String>{
  L10nSubcategoryKeys.hospitalLocation: 'Hospital Location',
  L10nSubcategoryKeys.pharmacyLocation: 'Pharmacy Location',
  L10nSubcategoryKeys.policeStation: 'Police Station',
  L10nSubcategoryKeys.atmLocation: 'ATM Location',
  L10nSubcategoryKeys.bankLocation: 'Bank Location',
  L10nSubcategoryKeys.currencyExchangeLocation: 'Currency Exchange Location',
  L10nSubcategoryKeys.publicRestroom: 'Public Restroom',
  L10nSubcategoryKeys.locker: 'Locker',
  L10nSubcategoryKeys.phoneChargingLocation: 'Phone Charging Location',
  L10nSubcategoryKeys.publicWifiLocation: 'Public Wi-Fi Location',
};

const Map<String, String> _subcategoryLabelsKo = <String, String>{
  L10nSubcategoryKeys.hospitalLocation: '병원 위치',
  L10nSubcategoryKeys.pharmacyLocation: '약국 위치',
  L10nSubcategoryKeys.policeStation: '경찰서/파출소',
  L10nSubcategoryKeys.atmLocation: 'ATM기 위치',
  L10nSubcategoryKeys.bankLocation: '은행 위치',
  L10nSubcategoryKeys.currencyExchangeLocation: '환전소 위치',
  L10nSubcategoryKeys.publicRestroom: '공중 화장실',
  L10nSubcategoryKeys.locker: '물품 보관함',
  L10nSubcategoryKeys.phoneChargingLocation: '휴대폰 충전 가능 장소',
  L10nSubcategoryKeys.publicWifiLocation: '공공 와이파이',
};

void main() {
  group('번역 키 상수', () {
    test('카테고리/하위 카테고리 키 목록은 중복 없이 선언된다', () {
      expect(
        L10nCategoryKeys.all.toSet().length,
        L10nCategoryKeys.all.length,
      );
      expect(
        L10nSubcategoryKeys.all.toSet().length,
        L10nSubcategoryKeys.all.length,
      );
      expect(L10nCategoryKeys.all, hasLength(4));
      expect(L10nSubcategoryKeys.all, hasLength(10));
    });
  });

  group('translateCategory', () {
    testWidgets('영어 로케일에서 모든 카테고리 키를 번역한다', (WidgetTester tester) async {
      final AppLocalizations l10n =
          await pumpAppLocalizations(tester, const Locale('en'));

      _categoryLabelsEn.forEach((String key, String expected) {
        expect(l10n.translateCategory(key), expected, reason: key);
      });
    });

    testWidgets('한국어 로케일에서 모든 카테고리 키를 번역한다', (WidgetTester tester) async {
      final AppLocalizations l10n =
          await pumpAppLocalizations(tester, const Locale('ko'));

      _categoryLabelsKo.forEach((String key, String expected) {
        expect(l10n.translateCategory(key), expected, reason: key);
      });
    });

    testWidgets('등록되지 않은 키는 앞뒤 공백을 제거한 키 자체를 반환한다',
        (WidgetTester tester) async {
      final AppLocalizations l10n =
          await pumpAppLocalizations(tester, const Locale('en'));

      expect(l10n.translateCategory('transport'), 'transport');
      expect(l10n.translateCategory('  unknown_category  '), 'unknown_category');
    });

    testWidgets('null/빈 키는 unknown 문구로 대체된다', (WidgetTester tester) async {
      final AppLocalizations en =
          await pumpAppLocalizations(tester, const Locale('en'));
      expect(en.translateCategory(null), 'Unknown');
      expect(en.translateCategory(''), 'Unknown');
      expect(en.translateCategory('   '), 'Unknown');

      final AppLocalizations ko =
          await pumpAppLocalizations(tester, const Locale('ko'));
      expect(ko.translateCategory(null), '알 수 없음');
      expect(ko.translateCategory(' \t '), '알 수 없음');
    });

    testWidgets('fallback 인자를 주면 null/빈 키는 fallback으로 대체된다',
        (WidgetTester tester) async {
      final AppLocalizations l10n =
          await pumpAppLocalizations(tester, const Locale('en'));

      expect(l10n.translateCategory(null, fallback: '기타'), '기타');
      expect(l10n.translateCategory('', fallback: '기타'), '기타');
      // 공백만 있는 fallback은 무시하고 unknown 문구를 사용한다.
      expect(l10n.translateCategory('', fallback: '   '), 'Unknown');
      // 유효한 키는 fallback과 무관하게 번역된다.
      expect(
        l10n.translateCategory(
          L10nCategoryKeys.publicWifi,
          fallback: '기타',
        ),
        'Public Wi-Fi',
      );
    });
  });

  group('translateSubcategory', () {
    testWidgets('영어 로케일에서 모든 하위 카테고리 키를 번역한다',
        (WidgetTester tester) async {
      final AppLocalizations l10n =
          await pumpAppLocalizations(tester, const Locale('en'));

      _subcategoryLabelsEn.forEach((String key, String expected) {
        expect(l10n.translateSubcategory(key), expected, reason: key);
      });
    });

    testWidgets('한국어 로케일에서 모든 하위 카테고리 키를 번역한다',
        (WidgetTester tester) async {
      final AppLocalizations l10n =
          await pumpAppLocalizations(tester, const Locale('ko'));

      _subcategoryLabelsKo.forEach((String key, String expected) {
        expect(l10n.translateSubcategory(key), expected, reason: key);
      });
    });

    testWidgets('누락/미등록 키를 안전하게 처리한다', (WidgetTester tester) async {
      final AppLocalizations l10n =
          await pumpAppLocalizations(tester, const Locale('ko'));

      expect(l10n.translateSubcategory(null), '알 수 없음');
      expect(l10n.translateSubcategory(''), '알 수 없음');
      expect(l10n.translateSubcategory('  subway_station '), 'subway_station');
      expect(
        l10n.translateSubcategory(null, fallback: '기타'),
        '기타',
      );
    });
  });

  group('tryTranslateCategory / tryTranslateSubcategory', () {
    testWidgets('지원 키는 번역문을, 미지원·빈 키는 null을 반환한다',
        (WidgetTester tester) async {
      final AppLocalizations l10n =
          await pumpAppLocalizations(tester, const Locale('en'));

      expect(
        l10n.tryTranslateCategory(L10nCategoryKeys.emergencySafety),
        'Emergency & Safety',
      );
      expect(
        l10n.tryTranslateSubcategory(L10nSubcategoryKeys.locker),
        'Locker',
      );
      expect(l10n.tryTranslateCategory('transport'), isNull);
      expect(l10n.tryTranslateCategory(null), isNull);
      expect(l10n.tryTranslateCategory('  '), isNull);
      expect(l10n.tryTranslateSubcategory('unknown_sub'), isNull);
    });

    testWidgets('지원 키 목록과 실제 번역 가능한 키가 일치한다',
        (WidgetTester tester) async {
      final AppLocalizations l10n =
          await pumpAppLocalizations(tester, const Locale('en'));

      expect(
        AppLocalizationsExtension.supportedCategoryKeys.toList(),
        L10nCategoryKeys.all,
      );
      expect(
        AppLocalizationsExtension.supportedSubcategoryKeys.toList(),
        L10nSubcategoryKeys.all,
      );

      for (final String key in L10nCategoryKeys.all) {
        expect(l10n.tryTranslateCategory(key), isNotNull, reason: key);
      }
      for (final String key in L10nSubcategoryKeys.all) {
        expect(l10n.tryTranslateSubcategory(key), isNotNull, reason: key);
      }
    });
  });

  group('BuildContext 로컬라이제이션 확장', () {
    testWidgets('delegate가 없는 트리에서는 null과 fallback으로 대체된다',
        (WidgetTester tester) async {
      AppLocalizations? capturedL10n;
      late String capturedHome;
      late String capturedCategory;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext context) {
              capturedL10n = context.l10n;
              capturedHome = context.l10nOr(
                (AppLocalizations l10n) => l10n.home,
                fallback: 'Home(fallback)',
              );
              capturedCategory = context.translateCategoryOr(
                L10nCategoryKeys.publicWifi,
                fallback: 'Public Wi-Fi(fallback)',
              );
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(capturedL10n, isNull);
      expect(capturedHome, 'Home(fallback)');
      expect(capturedCategory, 'Public Wi-Fi(fallback)');
    });

    testWidgets('delegate가 있으면 로케일 문구를 반환한다', (WidgetTester tester) async {
      late String capturedHome;
      late String capturedCategory;
      late bool hasL10n;

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ko'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (BuildContext context) {
              hasL10n = context.l10n != null;
              capturedHome = context.l10nOr(
                (AppLocalizations l10n) => l10n.home,
                fallback: 'Home(fallback)',
              );
              capturedCategory = context.translateCategoryOr(
                L10nCategoryKeys.publicWifi,
                fallback: 'Public Wi-Fi(fallback)',
              );
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(hasL10n, isTrue);
      expect(capturedHome, '홈');
      expect(capturedCategory, '공공 와이파이');
    });
  });
}
