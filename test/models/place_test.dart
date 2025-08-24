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
