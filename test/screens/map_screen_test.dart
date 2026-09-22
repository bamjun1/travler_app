import 'package:app_for_traveler/models/place.dart';
import 'package:app_for_traveler/screens/mapScreen.dart';
import 'package:app_for_traveler/services/location_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

LocationService _buildLocationService({
  bool serviceEnabled = true,
  LocationPermission permission = LocationPermission.whileInUse,
  LocationPermission requestResult = LocationPermission.whileInUse,
  Future<LocationCoordinates> Function()? getPosition,
  void Function()? onRequest,
  LatLng fallbackPosition = LocationService.defaultFallbackPosition,
}) {
  return LocationService(
    isServiceEnabled: () async => serviceEnabled,
    checkPermission: () async => permission,
    requestPermission: () async {
      onRequest?.call();
      return requestResult;
    },
    getCurrentPosition: getPosition ??
        () async => const LocationCoordinates(latitude: 37.5, longitude: 127.0),
    fallbackPosition: fallbackPosition,
  );
}

Place _buildPlace(String id, LatLng location) {
  return Place(
    id: id,
    name: '장소 $id',
    location: location,
    category: 'emergency_safety',
    subcategory: 'hospital_location',
  );
}

void main() {
  group('LocationService 위치 권한/좌표 처리', () {
    test('위치 서비스가 꺼져 있으면 요청 없이 대체 좌표를 반환한다', () async {
      int positionCalls = 0;
      final LocationService service = _buildLocationService(
        serviceEnabled: false,
        getPosition: () async {
          positionCalls++;
          return const LocationCoordinates(latitude: 37.5, longitude: 127.0);
        },
      );

      final LocationResolution result =
          await service.resolveCurrentLocation();

      expect(result.status, LocationResolutionStatus.serviceDisabled);
      expect(result.permissionGranted, isFalse);
      expect(result.usedCurrentPosition, isFalse);
      expect(result.position, LocationService.defaultFallbackPosition);
      expect(positionCalls, 0);
    });

    test('권한이 거부되고 재요청도 거부되면 대체 좌표와 permissionDenied를 반환한다', () async {
      int requestCalls = 0;
      int positionCalls = 0;
      final LocationService service = _buildLocationService(
        permission: LocationPermission.denied,
        requestResult: LocationPermission.denied,
        onRequest: () => requestCalls++,
        getPosition: () async {
          positionCalls++;
          return const LocationCoordinates(latitude: 37.5, longitude: 127.0);
        },
      );

      final LocationResolution result =
          await service.resolveCurrentLocation();

      expect(result.status, LocationResolutionStatus.permissionDenied);
      expect(result.permissionGranted, isFalse);
      expect(result.position, LocationService.defaultFallbackPosition);
      expect(requestCalls, 1);
      expect(positionCalls, 0);
    });

    test('권한이 최초 거부 후 재요청에서 허용되면 현재 위치를 사용한다', () async {
      int requestCalls = 0;
      final LocationService service = _buildLocationService(
        permission: LocationPermission.denied,
        requestResult: LocationPermission.whileInUse,
        onRequest: () => requestCalls++,
        getPosition: () async =>
            const LocationCoordinates(latitude: 35.1796, longitude: 129.0756),
      );

      final LocationResolution result =
          await service.resolveCurrentLocation();

      expect(result.status, LocationResolutionStatus.granted);
      expect(result.permissionGranted, isTrue);
      expect(result.usedCurrentPosition, isTrue);
      expect(result.position.latitude, 35.1796);
      expect(result.position.longitude, 129.0756);
      expect(requestCalls, 1);
    });

    test('영구 거부는 재요청하지 않고 permissionDeniedForever를 반환한다', () async {
      int requestCalls = 0;
      final LocationService service = _buildLocationService(
        permission: LocationPermission.deniedForever,
        onRequest: () => requestCalls++,
      );

      final LocationResolution result =
          await service.resolveCurrentLocation();

      expect(result.status, LocationResolutionStatus.permissionDeniedForever);
      expect(result.permissionGranted, isFalse);
      expect(result.position, LocationService.defaultFallbackPosition);
      expect(requestCalls, 0);
    });

    test('권한 상태를 판단할 수 없으면 위치를 요청하지 않고 unavailable을 반환한다', () async {
      int positionCalls = 0;
      final LocationService service = _buildLocationService(
        permission: LocationPermission.unableToDetermine,
        getPosition: () async {
          positionCalls++;
          return const LocationCoordinates(latitude: 37.5, longitude: 127.0);
        },
      );

      final LocationResolution result =
          await service.resolveCurrentLocation();

      expect(result.status, LocationResolutionStatus.unavailable);
      expect(result.permissionGranted, isFalse);
      expect(result.errorMessage, isNotNull);
      expect(positionCalls, 0);
    });

    test('조회된 좌표가 NaN/범위 초과이면 대체 좌표로 폴백한다', () async {
      for (final LocationCoordinates invalid in <LocationCoordinates>[
        const LocationCoordinates(latitude: double.nan, longitude: 127.0),
        const LocationCoordinates(latitude: 37.5, longitude: double.infinity),
        const LocationCoordinates(latitude: 91.0, longitude: 127.0),
        const LocationCoordinates(latitude: 37.5, longitude: -181.0),
      ]) {
        final LocationService service = _buildLocationService(
          getPosition: () async => invalid,
        );

        final LocationResolution result =
            await service.resolveCurrentLocation();

        expect(result.status, LocationResolutionStatus.unavailable);
        expect(result.permissionGranted, isFalse);
        expect(result.position, LocationService.defaultFallbackPosition);
        expect(result.errorMessage, isNotNull);
      }
    });

    test('위치 조회 중 예외가 발생해도 던지지 않고 unavailable로 폴백한다', () async {
      final LocationService service = _buildLocationService(
        getPosition: () async => throw StateError('gps unavailable'),
      );

      final LocationResolution result =
          await service.resolveCurrentLocation();

      expect(result.status, LocationResolutionStatus.unavailable);
      expect(result.permissionGranted, isFalse);
      expect(result.position, LocationService.defaultFallbackPosition);
      expect(result.errorMessage, contains('gps unavailable'));
    });

    test('대체 좌표 자체가 유효하지 않으면 기본 좌표를 사용한다', () async {
      final LocationService service = _buildLocationService(
        serviceEnabled: false,
        fallbackPosition: const LatLng(double.nan, 127.0),
      );

      final LocationResolution result =
          await service.resolveCurrentLocation();

      expect(result.status, LocationResolutionStatus.serviceDisabled);
      expect(result.position, LocationService.defaultFallbackPosition);
    });
  });

  group('MapScreen 장소 안전 필터', () {
    test('displayablePlaces는 유효한 좌표를 가진 장소만 유지한다', () {
      final List<Place> places = <Place>[
        _buildPlace('valid', const LatLng(37.5, 127.0)),
        _buildPlace('nan', const LatLng(double.nan, 127.0)),
        _buildPlace('infinite', const LatLng(37.5, double.infinity)),
        _buildPlace('out-of-range', const LatLng(91.0, 127.0)),
        _buildPlace('boundary', const LatLng(90.0, -180.0)),
      ];

      final List<Place> result = MapScreen.displayablePlaces(places);

      expect(result.map((Place place) => place.id), <String>['valid', 'boundary']);
    });

    test('findPlaceById는 앞뒤 공백을 제거해 찾고 빈 ID/미존재는 null이다', () {
      final List<Place> places = <Place>[
        _buildPlace('a', const LatLng(37.5, 127.0)),
        _buildPlace('b', const LatLng(35.1, 129.0)),
      ];

      expect(MapScreen.findPlaceById(places, ' b ')?.id, 'b');
      expect(MapScreen.findPlaceById(places, ''), isNull);
      expect(MapScreen.findPlaceById(places, '   '), isNull);
      expect(MapScreen.findPlaceById(places, 'missing'), isNull);
    });
  });
}
