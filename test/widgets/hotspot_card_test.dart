import 'package:app_for_traveler/hotspotCard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';
import 'package:flutter_test/flutter_test.dart';

/// 카드가 실제 화면(고정 높이 180)에 배치되는 상황을 재현하는 래퍼.
Widget wrapHotspotCard(
  Widget card, {
  Locale locale = const Locale('ko'),
  bool withLocalizations = true,
}) {
  return MaterialApp(
    // delegate가 없을 때는 locale을 강제하지 않는다(기본 delegate로 폴백).
    locale: withLocalizations ? locale : null,
    localizationsDelegates:
        withLocalizations ? AppLocalizations.localizationsDelegates : null,
    supportedLocales:
        withLocalizations ? AppLocalizations.supportedLocales : null,
    home: Scaffold(
      body: SizedBox(
        height: 180,
        child: Center(child: card),
      ),
    ),
  );
}

void main() {
  group('HotspotCard 렌더링', () {
    testWidgets('제목/설명/별점/리뷰를 표시하고 탭 콜백을 호출한다',
        (WidgetTester tester) async {
      int tapCount = 0;

      await tester.pumpWidget(
        wrapHotspotCard(
          HotspotCard(
            title: '서울역',
            description: '기차역',
            averageRating: 4.5,
            latestReview: '좋아요',
            onTap: () => tapCount++,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('서울역'), findsOneWidget);
      expect(find.text('기차역'), findsOneWidget);
      expect(find.text('좋아요'), findsOneWidget);
      expect(find.text('4.5'), findsOneWidget);
      expect(find.byIcon(Icons.star), findsNWidgets(5));

      final RatingBarIndicator indicator =
          tester.widget<RatingBarIndicator>(find.byType(RatingBarIndicator));
      expect(indicator.rating, 4.5);

      await tester.tap(find.byType(HotspotCard));
      expect(tapCount, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('한국어 로케일에서 빈 데이터는 한국어 대체 문구로 표시된다',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        wrapHotspotCard(
          HotspotCard(
            title: null,
            description: '   ',
            latestReview: null,
            onTap: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('제목 없음'), findsOneWidget);
      expect(find.text('설명 없음'), findsOneWidget);
      expect(find.text('리뷰 없음'), findsOneWidget);
      expect(find.text('0.0'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('영어 로케일에서 빈 데이터는 영어 대체 문구로 표시된다',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        wrapHotspotCard(
          HotspotCard(
            title: '',
            description: null,
            latestReview: '  ',
            onTap: () {},
          ),
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No Title'), findsOneWidget);
      expect(find.text('No description'), findsOneWidget);
      expect(find.text('No reviews yet'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('로컬라이제이션 delegate가 없으면 상수 대체 문구를 사용한다',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        wrapHotspotCard(
          HotspotCard(title: null, description: null, onTap: () {}),
          withLocalizations: false,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(HotspotCard.fallbackTitle), findsOneWidget);
      expect(find.text(HotspotCard.fallbackDescription), findsOneWidget);
      expect(find.text(HotspotCard.fallbackReview), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('HotspotCard 별점 보정', () {
    test('normalizeRating은 범위를 벗어난 값을 경계값으로 보정한다', () {
      expect(HotspotCard.normalizeRating(null), 0.0);
      expect(HotspotCard.normalizeRating(-2.5), 0.0);
      expect(HotspotCard.normalizeRating(0.0), 0.0);
      expect(HotspotCard.normalizeRating(3.3), 3.3);
      expect(HotspotCard.normalizeRating(5.0), 5.0);
      expect(HotspotCard.normalizeRating(9.9), HotspotCard.maxRating);
      expect(HotspotCard.normalizeRating(double.nan), 0.0);
      expect(HotspotCard.normalizeRating(double.infinity), HotspotCard.maxRating);
      expect(HotspotCard.normalizeRating(double.negativeInfinity), 0.0);
    });

    test('resolveText는 공백만 있는 문자열을 대체 문구로 치환한다', () {
      expect(HotspotCard.resolveText(null, 'fallback'), 'fallback');
      expect(HotspotCard.resolveText('', 'fallback'), 'fallback');
      expect(HotspotCard.resolveText('   ', 'fallback'), 'fallback');
      expect(HotspotCard.resolveText('  서울역  ', 'fallback'), '서울역');
    });

    test('formatRating은 보정된 별점을 소수 첫째 자리 문자열로 만든다', () {
      expect(HotspotCard.formatRating(null), '0.0');
      expect(HotspotCard.formatRating(double.nan), '0.0');
      expect(HotspotCard.formatRating(-2.0), '0.0');
      expect(HotspotCard.formatRating(-0.0), '0.0');
      expect(HotspotCard.formatRating(3.26), '3.3');
      expect(HotspotCard.formatRating(4.5), '4.5');
      expect(HotspotCard.formatRating(double.infinity), '5.0');
      expect(HotspotCard.formatRating(double.negativeInfinity), '0.0');
      expect(HotspotCard.formatRating(8.0), '5.0');
    });

    testWidgets('범위를 벗어난 별점은 보정된 값으로 표시된다', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrapHotspotCard(
          HotspotCard(
            title: '별점 초과',
            averageRating: 7.5,
            onTap: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('5.0'), findsOneWidget);
      final RatingBarIndicator indicator =
          tester.widget<RatingBarIndicator>(find.byType(RatingBarIndicator));
      expect(indicator.rating, HotspotCard.maxRating);
      expect(tester.takeException(), isNull);
    });

    testWidgets('NaN 별점은 0.0으로 표시된다', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrapHotspotCard(
          HotspotCard(
            title: 'NaN 별점',
            averageRating: double.nan,
            onTap: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('0.0'), findsOneWidget);
      final RatingBarIndicator indicator =
          tester.widget<RatingBarIndicator>(find.byType(RatingBarIndicator));
      expect(indicator.rating, 0.0);
      expect(tester.takeException(), isNull);
    });
  });

  group('HotspotCard 긴 텍스트 처리', () {
    testWidgets('긴 제목/설명/리뷰는 줄 수 제한과 말줄임을 적용하고 오버플로하지 않는다',
        (WidgetTester tester) async {
      // 앞뒤 공백이 없는 긴 문장(카드가 trim 후 원문 그대로 표시한다).
      final String longTitle = List<String>.filled(20, '아주 긴 장소 제목').join(' ');
      final String longDescription = List<String>.filled(20, '아주 긴 장소 설명').join(' ');
      final String longReview = List<String>.filled(20, '아주 긴 최근 리뷰').join(' ');

      await tester.pumpWidget(
        wrapHotspotCard(
          HotspotCard(
            title: longTitle,
            description: longDescription,
            averageRating: 3.0,
            latestReview: longReview,
            onTap: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      final Text titleText = tester.widget<Text>(find.text(longTitle));
      expect(titleText.maxLines, HotspotCard.maxTitleLines);
      expect(titleText.overflow, TextOverflow.ellipsis);

      final Text descriptionText = tester.widget<Text>(find.text(longDescription));
      expect(descriptionText.maxLines, HotspotCard.maxDescriptionLines);
      expect(descriptionText.overflow, TextOverflow.ellipsis);

      final Text reviewText = tester.widget<Text>(find.text(longReview));
      expect(reviewText.maxLines, HotspotCard.maxReviewLines);
      expect(reviewText.overflow, TextOverflow.ellipsis);

      // 고정 높이(180) 안에서 오버플로 예외가 발생하지 않아야 한다.
      expect(tester.takeException(), isNull);
    });
  });
}
