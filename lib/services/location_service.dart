import 'package:app_for_traveler/core/core.dart';
import 'package:app_for_traveler/models/place.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Geolocator에 의존하지 않는 위경도 값.
///
/// 테스트에서 플랫폼 전용 `Position` 객체를 만들지 않고도 위치 조회 결과를
/// 그대로 주입할 수 있도록 단순화한 값 객체다.
class LocationCoordinates {
  const LocationCoordinates({
    required this.latitude,
    required this.longitude,
  });

  final double latitude;
  final double longitude;
}

/// 현재 위치 조회 결과의 원인 분류.
enum LocationResolutionStatus {
  /// 위치 권한이 있고 유효한 좌표를 얻었다.
  granted,

  /// 기기 위치 서비스가 꺼져 있다.
  serviceDisabled,

  /// 사용자가 위치 권한을 거부했다.
  permissionDenied,

  /// 위치 권한이 영구적으로 거부되어 설정 화면에서만 변경할 수 있다.
  permissionDeniedForever,

  /// 권한은 있으나 위치 조회 실패/유효하지 않은 좌표 등으로 위치를 얻지 못했다.
  unavailable,
}

/// 위치 조회 결과.
///
/// [position]은 항상 지도에 사용할 수 있는 유효한 좌표이며, 위치를 얻지 못한
/// 경우에는 [LocationService.fallbackPosition]이 들어간다.
class LocationResolution {
  const LocationResolution({
    required this.position,
    required this.permissionGranted,
    required this.status,
    this.errorMessage,
  });

  final LatLng position;
  final bool permissionGranted;
  final LocationResolutionStatus status;

  /// [LocationResolutionStatus.unavailable]일 때의 원인 설명.
  final String? errorMessage;

  /// 실제 사용자 위치를 얻었는지 여부.
  bool get usedCurrentPosition =>
      status == LocationResolutionStatus.granted && permissionGranted;
}

/// Geolocator 호출을 캡슐화해 위치 권한/좌표 오류를 안전하게 처리하는 서비스.
///
/// 플랫폼 채널 호출을 함수로 주입할 수 있어 단위 테스트에서 권한 거부,
/// 서비스 비활성화, 빈 좌표/좌표 오류, 예외 상황을 그대로 재현할 수 있다.
class LocationService {
  LocationService({
    Future<bool> Function()? isServiceEnabled,
    Future<LocationPermission> Function()? checkPermission,
    Future<LocationPermission> Function()? requestPermission,
    Future<LocationCoordinates> Function()? getCurrentPosition,
    this.fallbackPosition = defaultFallbackPosition,
  })  : _isServiceEnabled = isServiceEnabled ?? Geolocator.isLocationServiceEnabled,
        _checkPermission = checkPermission ?? Geolocator.checkPermission,
        _requestPermission = requestPermission ?? Geolocator.requestPermission,
        _getCurrentPosition = getCurrentPosition ?? _geolocatorCurrentPosition;

  /// 위치를 얻지 못했을 때 사용하는 기본 좌표(서울 시청).
  static const LatLng defaultFallbackPosition = LatLng(37.5665, 126.9780);

  static final AppLogger _logger = AppLogger.forTag('LocationService');

  final Future<bool> Function() _isServiceEnabled;
  final Future<LocationPermission> Function() _checkPermission;
  final Future<LocationPermission> Function() _requestPermission;
  final Future<LocationCoordinates> Function() _getCurrentPosition;

  static Future<LocationCoordinates> _geolocatorCurrentPosition() async {
    final Position position = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );
    return LocationCoordinates(
      latitude: position.latitude,
      longitude: position.longitude,
    );
  }

  /// 모든 실패 경로에서 반환되는 유효한 대체 좌표.
  final LatLng fallbackPosition;

  /// 위치 서비스/권한을 확인하고 현재 좌표를 조회한다.
  ///
  /// 어떤 단계에서 실패하더라도 예외를 밖으로 던지지 않고 대체 좌표와
  /// 실패 원인([LocationResolutionStatus])을 담은 [LocationResolution]을 반환한다.
  Future<LocationResolution> resolveCurrentLocation() async {
    try {
      final bool serviceEnabled = await _isServiceEnabled();
      if (!serviceEnabled) {
        return _fallback(LocationResolutionStatus.serviceDisabled);
      }

      LocationPermission permission = await _checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await _requestPermission();
        if (permission == LocationPermission.denied) {
          return _fallback(LocationResolutionStatus.permissionDenied);
        }
      }
      if (permission == LocationPermission.deniedForever) {
        return _fallback(LocationResolutionStatus.permissionDeniedForever);
      }
      if (permission == LocationPermission.unableToDetermine) {
        return _fallback(
          LocationResolutionStatus.unavailable,
          errorMessage: '위치 권한 상태를 확인할 수 없습니다.',
        );
      }

      final LocationCoordinates position = await _getCurrentPosition();
      final double latitude = position.latitude;
      final double longitude = position.longitude;
      if (!Place.isValidCoordinate(latitude, longitude)) {
        _logger.warning('조회된 위치 좌표가 유효하지 않아 대체 좌표를 사용합니다.');
        return _fallback(
          LocationResolutionStatus.unavailable,
          errorMessage: '유효하지 않은 좌표입니다.',
        );
      }

      return LocationResolution(
        position: LatLng(latitude, longitude),
        permissionGranted: true,
        status: LocationResolutionStatus.granted,
      );
    } catch (error) {
      _logger.warning('현재 위치를 조회하지 못해 대체 좌표를 사용합니다.', error);
      return _fallback(
        LocationResolutionStatus.unavailable,
        errorMessage: error.toString(),
      );
    }
  }

  LocationResolution _fallback(
    LocationResolutionStatus status, {
    String? errorMessage,
  }) {
    final LatLng safePosition = Place.isValidLocation(fallbackPosition)
        ? fallbackPosition
        : defaultFallbackPosition;
    return LocationResolution(
      position: safePosition,
      permissionGranted: false,
      status: status,
      errorMessage: errorMessage,
    );
  }
}
