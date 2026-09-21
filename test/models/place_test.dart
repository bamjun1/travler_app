import 'package:app_for_traveler/core/errors/app_error.dart';
import 'package:app_for_traveler/models/place.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

Map<String, dynamic> placeJson({
  Map<String, dynamic> overrides = const <String, dynamic>{},
}) {
  return <String, dynamic>{
    'id': 'place-1',
    'name': '서울역',
    'latitude': 37.5547,
    'longitude': 126.9707,
    'category': 'transport',
    'subcategory': 'locker',
    'isEncrypted': false,
    'isFree': true,
    'isUserAdded': false,
    'reports': <dynamic>['user-1', '  user-2  ', '', 42, null],
    'reviews': <dynamic>[
      <String, dynamic>{
        'userId': 'user-1',
        'rating': 4.5,
        'comment': ' 좋아요 ',
        'likes': 3,
      },
    ],
    ...overrides,
  };
}

Matcher throwsParsingError(String source) => throwsA(
      isA<ParsingError>()
          .having((ParsingError error) => error.source, 'source', source),
    );

void main() {
  group('Place.fromJson - 정상 입력', () {
    test('모든 필드가 유효하면 정규화된 Place를 반환한다', () {
      final Place place = Place.fromJson(placeJson());

      expect(place.id, 'place-1');
      expect(place.name, '서울역');
      expect(place.location, const LatLng(37.5547, 126.9707));
      expect(place.category, 'transport');
      expect(place.subcategory, 'locker');
      expect(place.isEncrypted, isFalse);
      expect(place.isFree, isTrue);
      expect(place.isUserAdded, isFalse);
      expect(place.reports, <String>['user-1', 'user-2']);
      expect(place.reviews, hasLength(1));
      expect(place.reviews.first.userId, 'user-1');
      expect(place.reviews.first.rating, 4.5);
      expect(place.reviews.first.comment, '좋아요');
      expect(place.reviews.first.likes, 3);
    });

    test('필수 필드 외 선택 필드가 없으면 기본값을 사용한다', () {
      final Place place = Place.fromJson(<String, dynamic>{
        'id': 'place-2',
        'name': '약국',
        'latitude': 35.0,
        'longitude': 127.0,
        'category': 'medical',
        'subcategory': 'pharmacy_location',
      });

      expect(place.isEncrypted, isFalse);
      expect(place.isFree, isTrue);
      expect(place.isUserAdded, isFalse);
      expect(place.reviews, isEmpty);
      expect(place.reports, isEmpty);
    });

    test('문자열/숫자로 표현된 좌표와 불리언을 정규화한다', () {
      final Place place = Place.fromJson(placeJson(overrides: <String, dynamic>{
        'name': '  서울역  ',
        'latitude': ' 37.5547 ',
        'longitude': '126.9707',
        'isEncrypted': 'TRUE',
        'isFree': 'false',
        'isUserAdded': 1,
      }));

      expect(place.name, '서울역');
      expect(place.location.latitude, 37.5547);
      expect(place.location.longitude, 126.9707);
      expect(place.isEncrypted, isTrue);
      expect(place.isFree, isFalse);
      expect(place.isUserAdded, isTrue);
    });

    test('위도/경도 경계값은 허용한다', () {
      final Place northPole = Place.fromJson(
        placeJson(overrides: <String, dynamic>{
          'latitude': 90,
          'longitude': 180,
        }),
      );
      final Place southPole = Place.fromJson(
        placeJson(overrides: <String, dynamic>{
          'latitude': -90,
          'longitude': -180,
        }),
      );

      expect(northPole.location, const LatLng(90, 180));
      expect(southPole.location, const LatLng(-90, -180));
    });

    test('id 인자가 주어지면 문서 ID를 우선 사용한다', () {
      final Place place = Place.fromJson(placeJson(), id: ' doc-42 ');

      expect(place.id, 'doc-42');
    });

    test('id 인자가 비어 있으면 JSON의 id를 사용한다', () {
      final Place place = Place.fromJson(placeJson(), id: '   ');

      expect(place.id, 'place-1');
    });

    test('id 인자가 있으면 JSON에 id가 없어도 파싱한다', () {
      final Map<String, dynamic> json = placeJson()..remove('id');
      final Place place = Place.fromJson(json, id: 'doc-99');

      expect(place.id, 'doc-99');
    });
  });

  group('Place.fromJson - 필수 필드 누락', () {
    const List<String> requiredKeys = <String>[
      'id',
      'name',
      'latitude',
      'longitude',
      'category',
      'subcategory',
    ];

    for (final String key in requiredKeys) {
      test('필수 필드 "$key"이(가) 없으면 ParsingError를 던진다', () {
        final Map<String, dynamic> json = placeJson()..remove(key);

        expect(() => Place.fromJson(json), throwsParsingError('Place'));
      });

      test('필수 필드 "$key"이(가) null이면 ParsingError를 던진다', () {
        final Map<String, dynamic> json = placeJson(overrides: <String, dynamic>{
          key: null,
        });

        expect(() => Place.fromJson(json), throwsParsingError('Place'));
      });
    }

    for (final String key in <String>['id', 'name', 'category', 'subcategory']) {
      test('필수 문자열 "$key"이(가) 공백이면 ParsingError를 던진다', () {
        final Map<String, dynamic> json = placeJson(overrides: <String, dynamic>{
          key: '   ',
        });

        expect(() => Place.fromJson(json), throwsParsingError('Place'));
      });
    }
  });

  group('Place.fromJson - 좌표 범위 검증', () {
    for (final num latitude in <num>[-90.0001, -100, 90.0001, 120]) {
      test('위도 $latitude이(가) 범위를 벗어나면 ParsingError를 던진다', () {
        final Map<String, dynamic> json = placeJson(overrides: <String, dynamic>{
          'latitude': latitude,
        });

        expect(() => Place.fromJson(json), throwsParsingError('Place'));
      });
    }

    for (final num longitude in <num>[-180.0001, -200, 180.0001, 200]) {
      test('경도 $longitude이(가) 범위를 벗어나면 ParsingError를 던진다', () {
        final Map<String, dynamic> json = placeJson(overrides: <String, dynamic>{
          'longitude': longitude,
        });

        expect(() => Place.fromJson(json), throwsParsingError('Place'));
      });
    }

    test('범위를 벗어난 좌표 오류 메시지에 필드명이 포함된다', () {
      final Map<String, dynamic> json = placeJson(overrides: <String, dynamic>{
        'latitude': 999,
      });

      expect(
        () => Place.fromJson(json),
        throwsA(
          isA<ParsingError>().having(
            (ParsingError error) => error.message,
            'message',
            contains('latitude'),
          ),
        ),
      );
    });
  });

  group('Place.fromJson - 잘못된 타입', () {
    test('문자열 필드에 숫자가 들어오면 ParsingError를 던진다', () {
      final Map<String, dynamic> json = placeJson(overrides: <String, dynamic>{
        'name': 123,
      });

      expect(() => Place.fromJson(json), throwsParsingError('Place'));
    });

    test('문자열 필드에 리스트가 들어오면 ParsingError를 던진다', () {
      final Map<String, dynamic> json = placeJson(overrides: <String, dynamic>{
        'category': <String>['transport'],
      });

      expect(() => Place.fromJson(json), throwsParsingError('Place'));
    });

    test('id에 불리언이 들어오면 ParsingError를 던진다', () {
      final Map<String, dynamic> json = placeJson(overrides: <String, dynamic>{
        'id': true,
      });

      expect(() => Place.fromJson(json), throwsParsingError('Place'));
    });

    test('좌표가 숫자로 변환할 수 없는 문자열이면 ParsingError를 던진다', () {
      final Map<String, dynamic> json = placeJson(overrides: <String, dynamic>{
        'latitude': 'not-a-number',
      });

      expect(() => Place.fromJson(json), throwsParsingError('Place'));
    });

    test('좌표가 빈 문자열이면 ParsingError를 던진다', () {
      final Map<String, dynamic> json = placeJson(overrides: <String, dynamic>{
        'longitude': '   ',
      });

      expect(() => Place.fromJson(json), throwsParsingError('Place'));
    });

    test('좌표가 리스트/맵이면 ParsingError를 던진다', () {
      final Map<String, dynamic> listJson = placeJson(overrides: <String, dynamic>{
        'latitude': <int>[37],
      });
      final Map<String, dynamic> mapJson = placeJson(overrides: <String, dynamic>{
        'longitude': <String, dynamic>{'value': 127},
      });

      expect(() => Place.fromJson(listJson), throwsParsingError('Place'));
      expect(() => Place.fromJson(mapJson), throwsParsingError('Place'));
    });

    test('좌표가 NaN/Infinity이면 ParsingError를 던진다', () {
      final Map<String, dynamic> nanJson = placeJson(overrides: <String, dynamic>{
        'latitude': double.nan,
      });
      final Map<String, dynamic> infinityJson =
          placeJson(overrides: <String, dynamic>{
        'longitude': double.infinity,
      });

      expect(() => Place.fromJson(nanJson), throwsParsingError('Place'));
      expect(() => Place.fromJson(infinityJson), throwsParsingError('Place'));
    });

    test('선택 불리언 타입이 잘못되면 기본값으로 정규화한다', () {
      final Place place = Place.fromJson(placeJson(overrides: <String, dynamic>{
        'isEncrypted': 'maybe',
        'isFree': <String>[],
        'isUserAdded': 2,
      }));

      expect(place.isEncrypted, isFalse);
      expect(place.isFree, isTrue);
      expect(place.isUserAdded, isFalse);
    });

    test('reports/reviews 타입이 잘못되면 빈 목록으로 정규화한다', () {
      final Place place = Place.fromJson(placeJson(overrides: <String, dynamic>{
        'reports': 'user-1,user-2',
        'reviews': <String, dynamic>{'userId': 'user-1'},
      }));

      expect(place.reports, isEmpty);
      expect(place.reviews, isEmpty);
    });

    test('손상된 리뷰 항목은 건너뛰고 유효한 항목만 유지한다', () {
      final Place place = Place.fromJson(placeJson(overrides: <String, dynamic>{
        'reviews': <dynamic>[
          '문자열',
          null,
          <String, dynamic>{'userId': '   ', 'rating': 5},
          <String, dynamic>{'userId': 'user-2', 'rating': 3, 'comment': 'ok'},
          <String, dynamic>{'userId': 'user-3', 'rating': 'invalid'},
        ],
      }));

      expect(place.reviews, hasLength(2));
      expect(place.reviews[0].userId, 'user-2');
      expect(place.reviews[0].rating, 3.0);
      expect(place.reviews[1].userId, 'user-3');
      expect(place.reviews[1].rating, 0.0);
    });
  });

  group('Place.tryFromJson', () {
    test('유효한 데이터면 Place를 반환한다', () {
      final Place? place = Place.tryFromJson(placeJson(), id: 'doc-1');

      expect(place, isNotNull);
      expect(place!.id, 'doc-1');
    });

    test('손상된 데이터면 null을 반환한다', () {
      final Map<String, dynamic> json = placeJson(overrides: <String, dynamic>{
        'latitude': 999,
      });

      expect(Place.tryFromJson(json), isNull);
    });

    test('맵이 아니면 null을 반환한다', () {
      expect(Place.tryFromJson(null), isNull);
      expect(Place.tryFromJson('place'), isNull);
      expect(Place.tryFromJson(<dynamic>[placeJson()]), isNull);
    });

    test('문자열이 아닌 키가 포함된 맵도 안전하게 처리한다', () {
      final Map<dynamic, dynamic> raw = <dynamic, dynamic>{
        ...placeJson(),
        1: 'ignored',
      };

      final Place? place = Place.tryFromJson(raw);

      expect(place, isNotNull);
      expect(place!.id, 'place-1');
    });
  });

  group('Place.toJson', () {
    test('모든 필드를 저장 가능한 맵으로 직렬화한다', () {
      final Place place = Place.fromJson(placeJson());
      final Map<String, dynamic> json = place.toJson();

      expect(json['id'], 'place-1');
      expect(json['name'], '서울역');
      expect(json['latitude'], 37.5547);
      expect(json['longitude'], 126.9707);
      expect(json['category'], 'transport');
      expect(json['subcategory'], 'locker');
      expect(json['isEncrypted'], isFalse);
      expect(json['isFree'], isTrue);
      expect(json['isUserAdded'], isFalse);
      expect(json['reports'], <String>['user-1', 'user-2']);
      expect(json['reviews'], <Map<String, dynamic>>[
        <String, dynamic>{
          'userId': 'user-1',
          'rating': 4.5,
          'comment': '좋아요',
          'likes': 3,
        },
      ]);
    });

    test('직렬화 후 다시 파싱해도 동일한 값이 유지된다(round-trip)', () {
      final Place original = Place.fromJson(placeJson());
      final Place parsed = Place.fromJson(original.toJson());

      expect(parsed.id, original.id);
      expect(parsed.name, original.name);
      expect(parsed.location, original.location);
      expect(parsed.category, original.category);
      expect(parsed.subcategory, original.subcategory);
      expect(parsed.isEncrypted, original.isEncrypted);
      expect(parsed.isFree, original.isFree);
      expect(parsed.isUserAdded, original.isUserAdded);
      expect(parsed.reports, original.reports);
      expect(parsed.reviews, hasLength(original.reviews.length));
      expect(parsed.reviews.first.toJson(), original.reviews.first.toJson());
    });

    test('reviews/reports 목록은 외부에서 변경할 수 없다', () {
      final Place place = Place.fromJson(placeJson());

      expect(
        () => place.reviews.add(
          Review(userId: 'u', rating: 1, comment: ''),
        ),
        throwsUnsupportedError,
      );
      expect(() => place.reports.add('user-3'), throwsUnsupportedError);
    });

    test('생성자에 넘긴 목록을 나중에 수정해도 Place는 영향을 받지 않는다', () {
      final List<Review> reviews = <Review>[
        Review(userId: 'user-1', rating: 4, comment: 'ok'),
      ];
      final List<String> reports = <String>['user-1'];
      final Place place = Place(
        id: 'place-1',
        name: '서울역',
        location: const LatLng(37.5547, 126.9707),
        category: 'transport',
        subcategory: 'locker',
        reviews: reviews,
        reports: reports,
      );

      reviews.add(Review(userId: 'user-2', rating: 1, comment: 'bad'));
      reports.add('user-2');

      expect(place.reviews, hasLength(1));
      expect(place.reports, <String>['user-1']);
    });
  });

  group('Place 지도 표시 안전성', () {
    test('isValidCoordinate는 유한값과 위경도 범위를 검사한다', () {
      expect(Place.isValidCoordinate(37.5, 127.0), isTrue);
      expect(Place.isValidCoordinate(-90.0, 180.0), isTrue);
      expect(Place.isValidCoordinate(90.0, -180.0), isTrue);
      expect(Place.isValidCoordinate(null, 127.0), isFalse);
      expect(Place.isValidCoordinate(37.5, null), isFalse);
      expect(Place.isValidCoordinate(double.nan, 127.0), isFalse);
      expect(Place.isValidCoordinate(37.5, double.infinity), isFalse);
      expect(Place.isValidCoordinate(90.1, 127.0), isFalse);
      expect(Place.isValidCoordinate(37.5, -180.1), isFalse);
    });

    test('hasValidLocation은 손상된 좌표를 가진 Place를 구분한다', () {
      final Place valid = Place(
        id: 'valid',
        name: '유효',
        location: const LatLng(37.5, 127.0),
        category: 'c',
        subcategory: 's',
      );
      final Place invalid = Place(
        id: 'invalid',
        name: '무효',
        location: const LatLng(double.nan, 127.0),
        category: 'c',
        subcategory: 's',
      );

      expect(Place.isValidLocation(valid.location), isTrue);
      expect(Place.isValidLocation(null), isFalse);
      expect(valid.hasValidLocation, isTrue);
      expect(invalid.hasValidLocation, isFalse);
    });

    test('averageRating은 리뷰 평균을 계산하고 리뷰가 없으면 0.0이다', () {
      final Place noReviews = Place(
        id: 'none',
        name: '리뷰 없음',
        location: const LatLng(37.5, 127.0),
        category: 'c',
        subcategory: 's',
      );
      final Place withReviews = Place(
        id: 'reviews',
        name: '리뷰 있음',
        location: const LatLng(37.5, 127.0),
        category: 'c',
        subcategory: 's',
        reviews: <Review>[
          Review(userId: 'u1', rating: 5, comment: '좋아요'),
          Review(userId: 'u2', rating: 3, comment: '보통'),
        ],
      );

      expect(noReviews.averageRating, 0.0);
      expect(withReviews.averageRating, 4.0);
    });
  });

  group('Review.fromJson', () {
    test('유효한 리뷰를 정규화해 반환한다', () {
      final Review review = Review.fromJson(<String, dynamic>{
        'userId': ' user-1 ',
        'rating': 4.5,
        'comment': ' 좋아요 ',
        'likes': 2,
      });

      expect(review.userId, 'user-1');
      expect(review.rating, 4.5);
      expect(review.comment, '좋아요');
      expect(review.likes, 2);
    });

    test('userId가 없거나 null이면 ParsingError를 던진다', () {
      expect(
        () => Review.fromJson(<String, dynamic>{'rating': 4}),
        throwsParsingError('Review'),
      );
      expect(
        () => Review.fromJson(<String, dynamic>{'userId': null}),
        throwsParsingError('Review'),
      );
    });

    test('userId가 공백이거나 문자열이 아니면 ParsingError를 던진다', () {
      expect(
        () => Review.fromJson(<String, dynamic>{'userId': '   '}),
        throwsParsingError('Review'),
      );
      expect(
        () => Review.fromJson(<String, dynamic>{'userId': 123}),
        throwsParsingError('Review'),
      );
    });

    test('평점은 0~5 범위로 정규화한다', () {
      expect(
        Review.fromJson(<String, dynamic>{'userId': 'u', 'rating': 7}).rating,
        5.0,
      );
      expect(
        Review.fromJson(<String, dynamic>{'userId': 'u', 'rating': -2}).rating,
        0.0,
      );
      expect(
        Review.fromJson(<String, dynamic>{'userId': 'u', 'rating': '8'}).rating,
        5.0,
      );
    });

    test('평점이 누락되거나 타입이 잘못되면 0으로 정규화한다', () {
      expect(
        Review.fromJson(<String, dynamic>{'userId': 'u'}).rating,
        0.0,
      );
      expect(
        Review.fromJson(<String, dynamic>{'userId': 'u', 'rating': 'bad'}).rating,
        0.0,
      );
      expect(
        Review.fromJson(<String, dynamic>{'userId': 'u', 'rating': double.nan})
            .rating,
        0.0,
      );
      expect(
        Review.fromJson(<String, dynamic>{
          'userId': 'u',
          'rating': <int>[5],
        }).rating,
        0.0,
      );
    });

    test('comment가 누락되거나 타입이 잘못되면 빈 문자열로 정규화한다', () {
      expect(
        Review.fromJson(<String, dynamic>{'userId': 'u'}).comment,
        '',
      );
      expect(
        Review.fromJson(<String, dynamic>{'userId': 'u', 'comment': 42})
            .comment,
        '',
      );
    });

    test('likes는 음수/잘못된 타입을 0으로 정규화한다', () {
      expect(
        Review.fromJson(<String, dynamic>{'userId': 'u', 'likes': -3}).likes,
        0,
      );
      expect(
        Review.fromJson(<String, dynamic>{'userId': 'u', 'likes': '7'}).likes,
        7,
      );
      expect(
        Review.fromJson(<String, dynamic>{'userId': 'u', 'likes': 4.9}).likes,
        4,
      );
      expect(
        Review.fromJson(<String, dynamic>{'userId': 'u', 'likes': 'many'})
            .likes,
        0,
      );
      expect(
        Review.fromJson(<String, dynamic>{'userId': 'u', 'likes': null}).likes,
        0,
      );
    });

    test('tryFromJson은 손상된 리뷰에 대해 null을 반환한다', () {
      expect(Review.tryFromJson(null), isNull);
      expect(Review.tryFromJson('review'), isNull);
      expect(Review.tryFromJson(<String, dynamic>{'rating': 1}), isNull);
      expect(
        Review.tryFromJson(<String, dynamic>{'userId': 'u', 'rating': 3}),
        isNotNull,
      );
    });

    test('생성자는 평점과 좋아요 수를 정규화한다', () {
      final Review review = Review(
        userId: 'u',
        rating: 9,
        comment: '',
        likes: -2,
      );

      expect(review.rating, 5.0);
      expect(review.likes, 0);
    });

    test('toJson은 리뷰 필드를 그대로 직렬화한다', () {
      final Review review = Review(
        userId: 'user-1',
        rating: 4.5,
        comment: '좋아요',
        likes: 3,
      );

      expect(review.toJson(), <String, dynamic>{
        'userId': 'user-1',
        'rating': 4.5,
        'comment': '좋아요',
        'likes': 3,
      });
    });
  });
}
