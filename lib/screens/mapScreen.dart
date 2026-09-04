import 'dart:async'; // Future.delayed를 위해 필요
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:app_for_traveler/models/place.dart'; // Place 모델 클래스 임포트
import 'package:app_for_traveler/core/core.dart'; // 오류/결과/로깅 코어 타입
import 'package:app_for_traveler/services/kakao_api_service.dart'; // Kakao API 서비스 임포트
import 'package:app_for_traveler/services/location_service.dart'; // 위치 권한/좌표 조회 서비스
import 'package:cloud_firestore/cloud_firestore.dart'; // Firestore 임포트
import 'package:flutter_rating_bar/flutter_rating_bar.dart'; // 별점 표시 위젯 임포트
import 'package:shared_preferences/shared_preferences.dart'; // 로컬 저장소 임포트
import 'package:flutter_gen/gen_l10n/app_localizations.dart'; // 다국어 지원 임포트
import 'package:app_for_traveler/utils/app_localizations_extension.dart'; // AppLocalizations 확장 임포트 (아래에 코드 제공)

// 지도 화면 StatefulWidget
// 역할: Google Maps로 장소 표시, 사용자 장소 추가 및 리뷰 관리
class MapScreen extends StatefulWidget {
  final String currentUserId; // 현재 사용자 ID
  final String? selectedPlaceId; // 선택된 장소 ID

  /// 위치 조회 서비스(미지정 시 Geolocator 기반 기본 구현 사용).
  final LocationService? locationService;

  const MapScreen({
    super.key,
    required this.currentUserId,
    this.selectedPlaceId,
    this.locationService,
  });

  @override
  _MapScreenState createState() => _MapScreenState();
}

// MapScreen 상태 관리 클래스
// 역할: 지도 상태, 장소 데이터, 사용자 위치, 카테고리 필터 관리
class _MapScreenState extends State<MapScreen> {
  GoogleMapController? mapController;

  // 장소 데이터 리스트 (내부 필터링 로직에 사용)
  List<Place> _hospitals = [];
  List<Place> _pharmacies = [];
  List<Place> _policeStations = [];
  List<Place> _atms = [];
  List<Place> _banks = [];
  List<Place> _currencyExchanges = [];
  List<Place> _publicToilets = [];
  List<Place> _lockers = [];
  List<Place> _restrooms = []; // Note: You might have two lists for restrooms if they are separate from public toilets
  List<Place> _chargingStations = [];
  List<Place> _publicWifis = [];

  bool _isLoading = true; // 로딩 상태
  LatLng? _currentPosition; // 현재 위치
  bool _locationPermissionGranted = false; // 위치 권한 상태
  String? _currentUserNickname; // 사용자 닉네임

  // 다국어 적용: 동기화 메시지 (build 메서드에서 AppLocalizations로 초기화)
  String _syncProgressMessage = "";

  bool _isMapReady = false; // 지도 준비 상태
  String? _lastProcessedPlaceId; // 마지막 처리된 장소 ID
  bool _isMapVisible = false; // 지도 표시 상태

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  late final LocationService _locationService =
      widget.locationService ?? LocationService();

  // 다국어 적용: 카테고리 필터링에 사용할 언어 독립적인 키 (내부 로직용)
  final Map<String, bool> _categoryEnabled = {
    'emergency_safety': true,
    'finance_exchange': true,
    'convenience_facilities': true,
    'public_wifi': true,
  };

  // 다국어 적용: UI에 표시될 카테고리/서브카테고리 목록
  // 이 리스트는 build 메서드에서 AppLocalizations를 사용하여 동적으로 구성됩니다.
  late List<Map<String, String>> _placeCategoriesForUI;

  // 마커 아이콘 정의
  BitmapDescriptor? hospitalIcon;
  BitmapDescriptor? pharmacyIcon;
  BitmapDescriptor? policeIcon;
  BitmapDescriptor? atmIcon;
  BitmapDescriptor? bankIcon;
  BitmapDescriptor? currencyExchangeIcon;
  BitmapDescriptor? publicToiletIcon;
  BitmapDescriptor? lockerFreeIcon;
  BitmapDescriptor? lockerPaidIcon;
  BitmapDescriptor? chargingStationIcon;
  BitmapDescriptor? publicWifiIcon;

  static const LatLng initialPosition =
      LocationService.defaultFallbackPosition; // 서울 시청 위치

  /// 지도 컨트롤러가 준비될 때까지 기다리는 최대 시간.
  static const Duration mapReadyTimeout = Duration(seconds: 10);

  /// 지도에 표시 가능한 유효 좌표를 가진 장소만 골라낸다.
  static List<Place> displayablePlaces(Iterable<Place> places) {
    return places
        .where((Place place) => place.hasValidLocation)
        .toList(growable: false);
  }

  /// ID로 장소를 찾는다. ID가 비어 있거나 없으면 `null`을 반환한다.
  static Place? findPlaceById(Iterable<Place> places, String placeId) {
    final String normalizedId = placeId.trim();
    if (normalizedId.isEmpty) return null;
    for (final Place place in places) {
      if (place.id == normalizedId) return place;
    }
    return null;
  }

  Iterable<Place> get _allPlaces => <Place>[
        ..._hospitals,
        ..._pharmacies,
        ..._policeStations,
        ..._atms,
        ..._banks,
        ..._currencyExchanges,
        ..._publicToilets,
        ..._lockers,
        ..._restrooms,
        ..._chargingStations,
        ..._publicWifis,
      ];

  /// 위젯이 살아 있을 때만 [setState]를 호출한다(비동기 콜백 보호).
  void _safeSetState(VoidCallback updater) {
    if (!mounted) return;
    setState(updater);
  }

  /// 위젯이 살아 있을 때만 스낵바를 표시한다.
  void _showSnackBar(String message) {
    if (!mounted || message.trim().isEmpty) return;
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(SnackBar(content: Text(message)));
  }

  /// 문서의 목록 필드를 안전하게 문자열 목록으로 읽는다(중복/공백 제거).
  List<String> _readListField(DocumentSnapshot doc, String field) {
    final Object? data = doc.data();
    if (data is Map) {
      return _readStringList(data[field]);
    }
    return <String>[];
  }

  List<String> _readStringList(Object? raw) {
    if (raw is! List) return <String>[];
    return raw
        .whereType<String>()
        .map((String item) => item.trim())
        .where((String item) => item.isNotEmpty)
        .toSet()
        .toList();
  }

  @override
  void dispose() {
    mapController?.dispose();
    mapController = null;
    super.dispose();
  }

  // initState: 위젯 초기화, 데이터 초기화 시작
  // initState: 위젯 초기화, 데이터 초기화 시작
  // 역할: 초기 설정 및 데이터 로드
  // 분류: 로직
  @override
  void initState() {
    super.initState();
    _isMapVisible = true;
    _initializeData();
  }

  // didUpdateWidget: 위젯 업데이트 시 선택된 장소 처리
  // 역할: 선택된 장소 ID 변경 시 지도 이동
  // 분류: 로직
  @override
  void didUpdateWidget(MapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedPlaceId != oldWidget.selectedPlaceId && widget.selectedPlaceId != null) {
      if (_isMapReady && !_isLoading) {
        _moveToSelectedPlace(widget.selectedPlaceId!);
      }
    }
  }

  // _initializeData: 마커 아이콘, 위치 권한, 닉네임, 데이터 초기화
  // 역할: 초기 데이터 설정 및 로드
  // 분류: 로직
  Future<void> _initializeData() async {
    try {
      await _setupMarkerIcons();
    } catch (error) {
      AppLogger.forTag('MapScreen').warning('마커 아이콘 초기화 실패', error);
    }
    if (!mounted) return;
    setState(() {});
    await _checkLocationPermission();
    if (!mounted) return;
    await _fetchCurrentUserNickname();
    if (!mounted) return;
    await _fetchData();
  }

  // _checkLocationPermission: 위치 권한 확인 및 현재 위치 가져오기
  // 역할: 사용자 위치 권한 처리 및 위치 설정
  // 분류: 로직
  Future<void> _checkLocationPermission() async {
    // 위치 서비스/권한/좌표 오류는 LocationService가 모두 대체 좌표로 흡수한다.
    final LocationResolution resolution =
        await _locationService.resolveCurrentLocation();
    if (!mounted) return;

    setState(() {
      _currentPosition = resolution.position;
      _locationPermissionGranted = resolution.permissionGranted;
    });

    if (resolution.status == LocationResolutionStatus.granted) return;
    // 초기화 중에는 아직 Scaffold가 빌드되지 않았을 수 있어 다음 프레임에 안내한다.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final AppLocalizations? l10n = AppLocalizations.of(context);
      if (l10n == null) return;
      switch (resolution.status) {
        case LocationResolutionStatus.granted:
          break;
        case LocationResolutionStatus.serviceDisabled:
          _showSnackBar(l10n.locationServiceDisabled);
          break;
        case LocationResolutionStatus.permissionDenied:
          _showSnackBar(l10n.locationPermissionDenied);
          break;
        case LocationResolutionStatus.permissionDeniedForever:
          _showSnackBar(l10n.locationPermissionDeniedForever);
          break;
        case LocationResolutionStatus.unavailable:
          _showSnackBar(
            l10n.locationFetchError(resolution.errorMessage ?? 'unknown'),
          );
          break;
      }
    });
  }

  // _fetchCurrentUserNickname: Firestore에서 사용자 닉네임 가져오기
  // 역할: 사용자 닉네임 조회 및 상태 업데이트
  // 분류: 로직
  Future<void> _fetchCurrentUserNickname() async {
    String nickname = widget.currentUserId;
    try {
      final DocumentSnapshot userDoc = await _firestore
          .collection('users')
          .doc(widget.currentUserId)
          .get();
      final Object? data = userDoc.data();
      if (userDoc.exists && data is Map) {
        final Object? rawNickname = data['nickname'];
        if (rawNickname is String && rawNickname.trim().isNotEmpty) {
          nickname = rawNickname.trim();
        }
      }
    } catch (error) {
      AppLogger.forTag('MapScreen').warning('사용자 닉네임 조회 실패', error);
    }
    _safeSetState(() {
      _currentUserNickname = nickname;
    });
  }


  // _setupMarkerIcons: 각 카테고리별 마커 아이콘 설정
  Future<void> _setupMarkerIcons() async {
    hospitalIcon = await BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed);
    pharmacyIcon = await BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen);
    policeIcon = await BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue);
    atmIcon = await BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange);
    bankIcon = await BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueViolet);
    currencyExchangeIcon = await BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueYellow);
    publicToiletIcon = await BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueCyan);
    lockerFreeIcon = await BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueMagenta);
    lockerPaidIcon = await BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueCyan); // Note: same as publicToiletIcon hue
    chargingStationIcon = await BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueMagenta); // Note: same as lockerFreeIcon hue
    publicWifiIcon = await BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRose);
  }

  // _isKakaoDataSynced: Kakao 데이터 동기화 여부 확인
  Future<bool> _isKakaoDataSynced() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('kakao_data_synced') ?? false;
  }

  // _setKakaoDataSynced: Kakao 데이터 동기화 완료 설정
  Future<void> _setKakaoDataSynced() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('kakao_data_synced', true);
  }

  // _fetchAndSyncPlaces: 카카오 API 조회 결과를 검증하고 Firestore에 동기화
  Future<void> _fetchAndSyncPlaces(
    Future<Result<List<Place>>> Function() fetch,
    String progressMessage,
  ) async {
    _safeSetState(() => _syncProgressMessage = progressMessage);
    final Result<List<Place>> result = await fetch();
    if (result.isFailure) {
      final AppError error = result.errorOrNull!;
      AppLogger.forTag('MapScreen')
          .warning('카카오 장소 동기화 실패: $progressMessage', error);
      throw error;
    }
    final List<Place> fetched = result.getOrThrow();
    final List<Place> validPlaces = displayablePlaces(fetched);
    if (validPlaces.length != fetched.length) {
      AppLogger.forTag('MapScreen').warning(
        '좌표가 유효하지 않은 장소 ${fetched.length - validPlaces.length}건을 제외합니다: $progressMessage',
      );
    }
    await _syncKakaoDataToFirestore(validPlaces);
  }

  // _fetchData: Kakao API 및 Firestore에서 장소 데이터 가져오기
  Future<void> _fetchData() async {
    if (!mounted) return;
    final AppLocalizations? l10n = AppLocalizations.of(context);
    if (l10n == null) return;
    final AppLogger logger = AppLogger.forTag('MapScreen');

    setState(() {
      _isLoading = true;
      // build 메서드에서 첫 로딩 메시지는 l10n.dataSyncing으로 설정
    });

    try {
      final bool isSynced = await _isKakaoDataSynced();
      if (!mounted) return;

      if (!isSynced) {
        final KakaoApiService kakaoApiService = KakaoApiService();

        await _fetchAndSyncPlaces(
          () => kakaoApiService.fetchHospitals(),
          l10n.syncingHospitals,
        );
        await _fetchAndSyncPlaces(
          () => kakaoApiService.fetchPharmacies(),
          l10n.syncingPharmacies,
        );
        await _fetchAndSyncPlaces(
          () => kakaoApiService.fetchPoliceStations(),
          l10n.syncingPoliceStations,
        );
        await _fetchAndSyncPlaces(
          () => kakaoApiService.fetchAtms(),
          l10n.syncingATMs,
        );
        await _fetchAndSyncPlaces(
          () => kakaoApiService.fetchBanks(),
          l10n.syncingBanks,
        );
        await _fetchAndSyncPlaces(
          () => kakaoApiService.fetchCurrencyExchanges(),
          l10n.syncingCurrencyExchanges,
        );
        await _fetchAndSyncPlaces(
          () => kakaoApiService.fetchPublicToilets(),
          l10n.syncingPublicToilets,
        );
        await _fetchAndSyncPlaces(
          () => kakaoApiService.fetchLockers(),
          l10n.syncingLockers,
        );
        if (!mounted) return;

        await _setKakaoDataSynced();
      }

      final userPlacesSnapshot =
          await _firestore.collection('places').get();
      if (!mounted) return;

      final List<Place> userPlaces = <Place>[];
      for (final doc in userPlacesSnapshot.docs) {
        final Place? place = Place.tryFromJson(doc.data(), id: doc.id);
        if (place == null) {
          logger.warning('장소 문서를 파싱하지 못해 건너뜁니다: ${doc.id}');
          continue;
        }
        if (!place.hasValidLocation) {
          logger.warning('좌표가 유효하지 않은 장소 문서를 건너뜁니다: ${doc.id}');
          continue;
        }
        userPlaces.add(place);
      }

      if (!mounted) return;
      setState(() {
        // Place 객체의 subcategory 필드가 영어 키로 저장되어 있다고 가정하고 필터링합니다.
        _hospitals = userPlaces.where((place) => place.subcategory == 'hospital_location').toList();
        _pharmacies = userPlaces.where((place) => place.subcategory == 'pharmacy_location').toList();
        _policeStations = userPlaces.where((place) => place.subcategory == 'police_station').toList();
        _atms = userPlaces.where((place) => place.subcategory == 'atm_location').toList();
        _banks = userPlaces.where((place) => place.subcategory == 'bank_location').toList();
        _currencyExchanges = userPlaces.where((place) => place.subcategory == 'currency_exchange_location').toList();
        _publicToilets = userPlaces.where((place) => place.subcategory == 'public_restroom').toList();
        _lockers = userPlaces.where((place) => place.subcategory == 'locker').toList();
        _chargingStations = userPlaces.where((place) => place.subcategory == 'phone_charging_location').toList();
        _publicWifis = userPlaces.where((place) => place.subcategory == 'public_wifi_location').toList();
        // _restrooms는 'public_restroom'과 중복될 수 있으므로, 별도의 subcategory 키가 없다면 제거 또는 통합 고려
        // _restrooms = userPlaces.where((place) => place.subcategory == 'restroom_location').toList();

        _isLoading = false;
        _syncProgressMessage = l10n.syncComplete;
      });

      if (widget.selectedPlaceId != null && _isMapReady) {
        await _moveToSelectedPlace(widget.selectedPlaceId!);
      }
    } catch (e) {
      final AppError error = ErrorMapper.toAppError(e);
      logger.error('장소 데이터 로드 실패', error);
      _safeSetState(() {
        _isLoading = false;
      });
      _showSnackBar(l10n.dataSyncError(error.userMessage));
    }
  }

  // _syncKakaoDataToFirestore: Kakao 데이터를 Firestore에 동기화
  Future<void> _syncKakaoDataToFirestore(List<Place> places) async {
    const int batchSize = 100;
    WriteBatch batch = _firestore.batch();
    int batchCount = 0;

    for (var place in places) {
      if (!place.hasValidLocation) {
        AppLogger.forTag('MapScreen').warning(
          '좌표가 유효하지 않은 장소는 저장하지 않습니다: ${place.id}',
        );
        continue;
      }
      DocumentReference docRef = _firestore.collection('places').doc(place.id);
      DocumentSnapshot doc = await docRef.get();

      if (!doc.exists) {
        batch.set(docRef, {
          'id': place.id,
          'name': place.name,
          'latitude': place.location.latitude,
          'longitude': place.location.longitude,
          // 중요: Firestore에 저장할 때도 영어 키로 저장해야 합니다.
          'category': place.category,
          'subcategory': place.subcategory,
          'isEncrypted': place.isEncrypted,
          'isFree': place.isFree,
          'isUserAdded': place.isUserAdded,
          'reviews': [],
          'reports': [],
          'favoritedBy': [],
        });
        batchCount++;

        if (batchCount >= batchSize) {
          await batch.commit();
          batch = _firestore.batch();
          batchCount = 0;
        }
      }
    }

    if (batchCount > 0) {
      await batch.commit();
    }
  }

  // _onMapCreated: Google Map 초기화 및 카메라 설정
  void _onMapCreated(GoogleMapController controller) {
    if (!mounted) return;
    mapController = controller;
    setState(() {
      _isMapReady = true;
    });
    final LatLng? position = _currentPosition;
    if (Place.isValidLocation(position)) {
      unawaited(controller.animateCamera(CameraUpdate.newLatLng(position!)));
    }
    if (widget.selectedPlaceId != null && !_isLoading) {
      unawaited(_moveToSelectedPlace(widget.selectedPlaceId!));
    }
  }

  // _isPlaceFavorited: 장소가 찜 목록에 있는지 확인
  Future<bool> _isPlaceFavorited(String placeId) async {
    final String normalizedId = placeId.trim();
    if (normalizedId.isEmpty) return false;
    try {
      final DocumentSnapshot userDoc = await _firestore
          .collection('users')
          .doc(widget.currentUserId)
          .get();
      if (userDoc.exists) {
        return _readListField(userDoc, 'favorites').contains(normalizedId);
      }
      return false;
    } catch (error) {
      AppLogger.forTag('MapScreen').warning('찜 상태 조회 실패', error);
      return false;
    }
  }

  // _toggleFavorite: 장소 찜 목록 추가/제거
  Future<void> _toggleFavorite(String placeId) async {
    final String normalizedId = placeId.trim();
    if (!mounted || normalizedId.isEmpty) return;
    final AppLocalizations? l10n = AppLocalizations.of(context);
    if (l10n == null) return;

    try {
      final DocumentReference userRef =
          _firestore.collection('users').doc(widget.currentUserId);
      final DocumentSnapshot userDoc = await userRef.get();
      final List<String> favorites = _readListField(userDoc, 'favorites');

      final bool isFavorited = favorites.contains(normalizedId);
      if (isFavorited) {
        favorites.remove(normalizedId);
      } else {
        favorites.add(normalizedId);
      }

      await userRef.update(<String, dynamic>{'favorites': favorites});

      final DocumentReference placeRef =
          _firestore.collection('places').doc(normalizedId);
      final DocumentSnapshot placeDoc = await placeRef.get();
      if (!placeDoc.exists) {
        throw StateError('장소 문서를 찾을 수 없습니다: $normalizedId');
      }
      final List<String> favoritedBy = _readListField(placeDoc, 'favoritedBy');
      if (isFavorited) {
        favoritedBy.remove(widget.currentUserId);
      } else {
        favoritedBy.add(widget.currentUserId);
      }

      await placeRef.update(<String, dynamic>{'favoritedBy': favoritedBy});

      _showSnackBar(isFavorited ? l10n.favoriteRemoved : l10n.favoriteAdded);
    } catch (error) {
      AppLogger.forTag('MapScreen').warning('찜 상태 변경 실패', error);
      _showSnackBar(l10n.favoriteUpdateError);
    }
  }

  // _moveToSelectedPlace: 선택된 장소로 지도 이동 및 세부 정보 표시
  Future<void> _moveToSelectedPlace(String placeId) async {
    final String normalizedId = placeId.trim();
    if (normalizedId.isEmpty || _lastProcessedPlaceId == normalizedId) {
      return;
    }

    // 지도 준비를 기다리되, 페이지가 사라지면 즉시 중단한다.
    final Stopwatch waitTimer = Stopwatch()..start();
    while (mapController == null) {
      if (!mounted || waitTimer.elapsed >= mapReadyTimeout) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (!mounted) return;
    final GoogleMapController? controller = mapController;
    if (controller == null) return;

    final Place? selectedPlace = findPlaceById(_allPlaces, normalizedId);
    if (selectedPlace == null) {
      AppLogger.forTag('MapScreen')
          .warning('선택된 장소를 찾을 수 없습니다: $normalizedId');
      return;
    }
    if (!selectedPlace.hasValidLocation) {
      AppLogger.forTag('MapScreen')
          .warning('선택된 장소의 좌표가 유효하지 않습니다: $normalizedId');
      return;
    }

    try {
      await controller.animateCamera(
        CameraUpdate.newLatLngZoom(selectedPlace.location, 15),
      );
    } catch (error) {
      AppLogger.forTag('MapScreen').warning('선택한 장소로 지도 이동 실패', error);
      return;
    }
    if (!mounted) return;
    _lastProcessedPlaceId = normalizedId;
    _showPlaceDetailsBottomSheet(selectedPlace);
  }

  // _showPlaceDetailsBottomSheet: 장소 세부 정보 바텀시트 표시
  void _showPlaceDetailsBottomSheet(Place place) {
    if (!mounted) return;
    final AppLocalizations? l10n = AppLocalizations.of(context);
    if (l10n == null) return;
    if (!place.hasValidLocation) {
      AppLogger.forTag('MapScreen')
          .warning('좌표가 유효하지 않은 장소의 상세 정보를 표시하지 않습니다: ${place.id}');
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return FutureBuilder<bool>(
              future: _isPlaceFavorited(place.id),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return Center(child: CircularProgressIndicator(
                    semanticsLabel: l10n.loadingText,
                  ));
                }

                bool isFavorited = snapshot.data ?? false;
                final double averageRating = place.averageRating;

                return FractionallySizedBox(
                  heightFactor: 0.4,
                  child: Container(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              place.name,
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                            ),
                            IconButton(
                              icon: Icon(
                                isFavorited ? Icons.favorite : Icons.favorite_border,
                                color: isFavorited ? Colors.red : Colors.grey,
                              ),
                              onPressed: () async {
                                await _toggleFavorite(place.id);
                                if (!context.mounted) return;
                                setState(() {});
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(l10n.averageRating(averageRating.toStringAsFixed(1))),
                        RatingBarIndicator(
                          rating: averageRating,
                          itemBuilder: (context, index) => const Icon(
                            Icons.star,
                            color: Colors.amber,
                          ),
                          itemCount: 5,
                          itemSize: 20.0,
                          direction: Axis.horizontal,
                        ),
                        const SizedBox(height: 8),
                        Text(l10n.commentsLabel, style: const TextStyle(fontWeight: FontWeight.bold)),
                        Expanded(
                          child: place.reviews.isEmpty
                              ? Center(child: Text(l10n.noComments))
                              : ListView.builder(
                            itemCount: place.reviews.length,
                            itemBuilder: (context, index) {
                              final review = place.reviews[index];
                              return ListTile(
                                title: Text(l10n.rating(review.rating.toStringAsFixed(1))),
                                subtitle: Text(review.comment),
                                trailing: FutureBuilder<String>(
                                  future: _getNickname(review.userId),
                                  builder: (context, snapshot) {
                                    if (snapshot.connectionState == ConnectionState.waiting) {
                                      return Text(l10n.loadingText);
                                    }
                                    return Text(l10n.author(snapshot.data ?? review.userId));
                                  },
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 8),
                        Center(
                          child: ElevatedButton(
                            onPressed: () {
                              Navigator.pop(context);
                              _showAddCommentDialog(place);
                            },
                            child: Text(l10n.addCommentButton),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  // _getNickname: Firestore에서 사용자 닉네임 조회
  Future<String> _getNickname(String userId) async {
    try {
      final DocumentSnapshot userDoc =
          await _firestore.collection('users').doc(userId).get();
      final Object? data = userDoc.data();
      if (userDoc.exists && data is Map) {
        final Object? rawNickname = data['nickname'];
        if (rawNickname is String && rawNickname.trim().isNotEmpty) {
          return rawNickname.trim();
        }
      }
      return userId;
    } catch (error) {
      AppLogger.forTag('MapScreen').warning('사용자 닉네임 조회 실패', error);
      return userId;
    }
  }

  // _showAddCommentDialog: 리뷰 추가 다이얼로그 표시
  void _showAddCommentDialog(Place place) {
    if (!mounted) return;
    final AppLocalizations? l10n = AppLocalizations.of(context);
    if (l10n == null) return;
    if (!place.hasValidLocation) {
      AppLogger.forTag('MapScreen').warning(
        '좌표가 유효하지 않은 장소에는 리뷰를 추가하지 않습니다: ${place.id}',
      );
      return;
    }

    final TextEditingController commentController = TextEditingController();
    double newRating = 3.0;

    if (_currentUserNickname == null) {
      _showSnackBar(l10n.userInfoLoadingError);
      return;
    }

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: Text(l10n.addCommentTitle),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RatingBar.builder(
                      initialRating: newRating,
                      minRating: 1,
                      direction: Axis.horizontal,
                      allowHalfRating: true,
                      itemCount: 5,
                      itemSize: 30.0,
                      itemBuilder: (context, _) => const Icon(
                        Icons.star,
                        color: Colors.amber,
                      ),
                      onRatingUpdate: (rating) {
                        newRating = rating;
                      },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: commentController,
                      decoration: InputDecoration(
                        labelText: l10n.commentLabel,
                        border: const OutlineInputBorder(),
                      ),
                      maxLines: 3,
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    if (dialogContext.mounted) {
                      Navigator.pop(dialogContext);
                    }
                  },
                  child: Text(l10n.cancelButton),
                ),
                TextButton(
                  onPressed: () async {
                    final String comment = commentController.text.trim();
                    if (comment.isEmpty) {
                      _showSnackBar(l10n.enterCommentContentPrompt);
                      return;
                    }
                    final double rating = newRating.isFinite
                        ? newRating.clamp(1.0, 5.0).toDouble()
                        : 3.0;

                    try {
                      final DocumentSnapshot doc = await _firestore
                          .collection('places')
                          .doc(place.id)
                          .get();
                      final List<Review> reviews = <Review>[];
                      if (doc.exists) {
                        final Object? data = doc.data();
                        final Object? rawReviews =
                            data is Map ? data['reviews'] : null;
                        if (rawReviews is List) {
                          for (final Object? rawReview in rawReviews) {
                            final Review? review =
                                Review.tryFromJson(rawReview);
                            if (review != null) {
                              reviews.add(review);
                            }
                          }
                        }
                      }

                      reviews.add(Review(
                        userId: widget.currentUserId,
                        rating: rating,
                        comment: comment,
                        likes: 0,
                      ));

                      await _firestore
                          .collection('places')
                          .doc(place.id)
                          .update(<String, dynamic>{
                        'reviews': reviews
                            .map((Review review) => review.toJson())
                            .toList(growable: false),
                      });

                      if (!mounted) return;
                      await _fetchData(); // 데이터 새로고침
                      if (dialogContext.mounted) {
                        Navigator.pop(dialogContext);
                      }
                    } catch (error) {
                      final AppError appError = ErrorMapper.toAppError(error);
                      AppLogger.forTag('MapScreen')
                          .warning('리뷰 저장 실패', appError);
                      _showSnackBar(
                        l10n.commentSaveError(appError.userMessage),
                      );
                    }
                  },
                  child: Text(l10n.addButton),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // _showAddPlaceDialog: 새 장소 추가 카테고리 선택 다이얼로그
  void _showAddPlaceDialog() {
    if (!mounted) return;
    final AppLocalizations? l10n = AppLocalizations.of(context);
    if (l10n == null) return;

    String? selectedCategoryKey; // 내부 로직용 영어 키
    String? selectedSubcategoryKey; // 내부 로직용 영어 키

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text(l10n.addNewPlaceTitle),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButton<String>(
                      hint: Text(l10n.selectCategoryHint),
                      value: selectedCategoryKey,
                      items: _categoryEnabled.keys.map((key) {
                        String categoryDisplayText = l10n.translateCategory(key); // AppLocalizationsExtension 사용
                        return DropdownMenuItem<String>(
                          value: key,
                          child: Text(categoryDisplayText),
                        );
                      }).toList(),
                      onChanged: (value) {
                        setState(() {
                          selectedCategoryKey = value;
                          selectedSubcategoryKey = null;
                        });
                      },
                    ),
                    if (selectedCategoryKey != null)
                      DropdownButton<String>(
                        hint: Text(l10n.selectSubcategoryHint),
                        value: selectedSubcategoryKey,
                        items: _placeCategoriesForUI
                            .where((item) => item['key_category'] == selectedCategoryKey)
                            .map((item) {
                          return DropdownMenuItem<String>(
                            value: item['key_subcategory'],
                            child: Text(item['subcategory']!), // UI에는 번역된 텍스트
                          );
                        }).toList(),
                        onChanged: (value) {
                          setState(() {
                            selectedSubcategoryKey = value;
                          });
                        },
                      ),
                    const SizedBox(height: 10),
                    ElevatedButton(
                      onPressed: selectedSubcategoryKey != null
                          ? () {
                        Navigator.pop(context);
                        _showLocationPickerDialog(
                          selectedCategoryKey!,
                          selectedSubcategoryKey!,
                        );
                      }
                          : null,
                      child: Text(l10n.selectLocationButton),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(l10n.cancelButton),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // _showLocationPickerDialog: 장소 위치 선택 다이얼로그
  void _showLocationPickerDialog(String categoryKey, String subcategoryKey) { // 인자 이름을 key로 변경
    if (!mounted) return;
    final AppLocalizations? l10n = AppLocalizations.of(context);
    if (l10n == null) return;

    final LatLng initialMarkerPosition = Place.isValidLocation(_currentPosition)
        ? _currentPosition!
        : initialPosition;
    LatLng selectedPosition = initialMarkerPosition;

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(l10n.selectLocationTitle),
          content: SizedBox(
            height: 400,
            width: 300,
            child: Stack(
              children: [
                GoogleMap(
                  initialCameraPosition: CameraPosition(
                    target: selectedPosition,
                    zoom: 15,
                  ),
                  onMapCreated: (controller) {},
                  onCameraMove: (position) {
                    selectedPosition = position.target;
                  },
                  markers: {
                    Marker(
                      markerId: const MarkerId('selected_position'),
                      position: initialMarkerPosition,
                    ),
                  },
                ),
                const Center(
                  child: Icon(
                    Icons.add,
                    size: 30,
                    color: Colors.red,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.cancelButton),
            ),
            TextButton(
              onPressed: () {
                if (!Place.isValidLocation(selectedPosition)) {
                  _showSnackBar(
                    l10n.locationFetchError('invalid coordinate'),
                  );
                  return;
                }
                Navigator.pop(context);
                _showAddPlaceDetailsDialog(categoryKey, subcategoryKey, selectedPosition); // 영어 키 전달
              },
              child: Text(l10n.confirmButton),
            ),
          ],
        );
      },
    );
  }

  // _showAddPlaceDetailsDialog: 장소 세부 정보 입력 다이얼로그
  void _showAddPlaceDetailsDialog(String categoryKey, String subcategoryKey, LatLng position) { // 인자 이름을 key로 변경
    if (!mounted) return;
    final AppLocalizations? l10n = AppLocalizations.of(context);
    if (l10n == null) return;

    final nameController = TextEditingController();
    bool isFree = true;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            String subcategoryDisplayText = l10n.translateSubcategory(subcategoryKey); // 표시용 텍스트 번역
            return AlertDialog(
              title: Text(l10n.addPlaceTitle(subcategoryDisplayText)), // 번역된 하위 카테고리 이름 사용
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: InputDecoration(labelText: l10n.placeNameLabel),
                    ),
                    // subcategoryKey로 비교해야 함 (물품 보관함)
                    if (subcategoryKey == 'locker') ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Text(l10n.freePaidLabel),
                          Switch(
                            value: isFree,
                            onChanged: (value) {
                              setState(() {
                                isFree = value;
                              });
                            },
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 10),
                    ElevatedButton(
                      onPressed: () async {
                        final String placeName = nameController.text.trim();
                        if (placeName.isEmpty) {
                          _showSnackBar(l10n.enterPlaceName);
                          return;
                        }
                        if (!Place.isValidLocation(position)) {
                          _showSnackBar(
                            l10n.locationFetchError('invalid coordinate'),
                          );
                          return;
                        }

                        try {
                          final newPlace = Place(
                            id: _firestore.collection('places').doc().id,
                            name: placeName,
                            location: position,
                            category: categoryKey, // 영어 키 저장
                            subcategory: subcategoryKey, // 영어 키 저장
                            isEncrypted: false,
                            isFree: isFree,
                            isUserAdded: true,
                            reviews: [],
                            reports: [],
                          );

                          await _firestore
                              .collection('places')
                              .doc(newPlace.id)
                              .set(<String, dynamic>{
                            'id': newPlace.id,
                            'name': newPlace.name,
                            'latitude': newPlace.location.latitude,
                            'longitude': newPlace.location.longitude,
                            'category': newPlace.category,
                            'subcategory': newPlace.subcategory,
                            'isEncrypted': newPlace.isEncrypted,
                            'isFree': newPlace.isFree,
                            'isUserAdded': newPlace.isUserAdded,
                            'reviews': [],
                            'reports': [],
                            'favoritedBy': [],
                          });

                          if (!mounted) return;
                          await _fetchData(); // 데이터 새로고침
                          if (!mounted) return;
                          if (context.mounted) {
                            Navigator.pop(context);
                          }
                          _showSnackBar(l10n.placeAddedSuccess);
                          await _moveToSelectedPlace(newPlace.id); // 새로 추가된 장소로 이동
                        } catch (error) {
                          final AppError appError =
                              ErrorMapper.toAppError(error);
                          AppLogger.forTag('MapScreen')
                              .warning('장소 추가 실패', appError);
                          _showSnackBar(l10n.dataSyncError(appError.userMessage));
                        }
                      },
                      child: Text(l10n.addPlaceButton),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(l10n.cancelButton),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // _buildMarker: 마커 생성
  // 역할: 장소 데이터를 기반으로 Google Maps 마커 생성
  Marker _buildMarker(Place place) {
    final BitmapDescriptor fallbackIcon = BitmapDescriptor.defaultMarker;
    // 다국어 적용: place.subcategory가 영어 키로 되어 있으므로, 영어 키로 비교
    // 아이콘이 아직 준비되지 않았더라도 기본 마커로 안전하게 대체한다.
    final BitmapDescriptor icon = switch (place.subcategory) {
      'hospital_location' => hospitalIcon ?? fallbackIcon,
      'pharmacy_location' => pharmacyIcon ?? fallbackIcon,
      'police_station' => policeIcon ?? fallbackIcon,
      'atm_location' => atmIcon ?? fallbackIcon,
      'bank_location' => bankIcon ?? fallbackIcon,
      'currency_exchange_location' => currencyExchangeIcon ?? fallbackIcon,
      'public_restroom' => publicToiletIcon ?? fallbackIcon,
      'locker' => (place.isFree ? lockerFreeIcon : lockerPaidIcon) ??
          fallbackIcon,
      'phone_charging_location' => chargingStationIcon ?? fallbackIcon,
      'public_wifi_location' => publicWifiIcon ?? fallbackIcon,
      _ => fallbackIcon,
    };

    final AppLocalizations? l10n = AppLocalizations.of(context);
    final String snippet = l10n == null
        ? place.subcategory
        : '${l10n.translateCategory(place.category)} - ${l10n.translateSubcategory(place.subcategory)}';
    // 마커 정보 창 제목 및 스니펫도 다국어 적용 (필요하다면 Place 모델에 번역 키를 추가)
    return Marker(
      markerId: MarkerId(place.id),
      position: place.location,
      icon: icon,
      infoWindow: InfoWindow(
        title: place.name,
        snippet: snippet,
        onTap: () => _showPlaceDetailsBottomSheet(place),
      ),
      onTap: () => _showPlaceDetailsBottomSheet(place),
    );
  }

  // _getFilteredPlaces: 카테고리 필터링된 장소 목록 반환
  // 역할: 활성화된 카테고리에 따라 장소 목록 필터링
  List<Place> _getFilteredPlaces() {
    List<Place> filteredPlaces = [];

    // 다국어 적용: _categoryEnabled 맵의 키가 이미 영어 키이므로, 직접 비교
    if (_categoryEnabled['emergency_safety'] == true) {
      filteredPlaces.addAll(_hospitals);
      filteredPlaces.addAll(_pharmacies);
      filteredPlaces.addAll(_policeStations);
    }
    if (_categoryEnabled['finance_exchange'] == true) {
      filteredPlaces.addAll(_atms);
      filteredPlaces.addAll(_banks);
      filteredPlaces.addAll(_currencyExchanges);
    }
    if (_categoryEnabled['convenience_facilities'] == true) {
      filteredPlaces.addAll(_publicToilets);
      filteredPlaces.addAll(_lockers);
      filteredPlaces.addAll(_restrooms);
      filteredPlaces.addAll(_chargingStations);
    }
    if (_categoryEnabled['public_wifi'] == true) {
      filteredPlaces.addAll(_publicWifis);
    }
    // 손상된 좌표가 섞여 있더라도 지도/마커 생성 단계로 전달하지 않는다.
    return displayablePlaces(filteredPlaces);
  }

  // _showCategoryFilterSheet: 카테고리 필터 바텀시트 표시
  void _showCategoryFilterSheet(BuildContext context) {
    if (!mounted) return;
    final AppLocalizations? l10n = AppLocalizations.of(context);
    if (l10n == null) return;
    showModalBottomSheet(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.filterCategories, // 다국어 적용
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8.0,
                    children: _categoryEnabled.keys.map((key) {
                      String displayedText = l10n.translateCategory(key); // AppLocalizationsExtension 사용
                      return FilterChip(
                        label: Text(displayedText),
                        selected: _categoryEnabled[key]!,
                        onSelected: (bool selected) {
                          setModalState(() {
                            _categoryEnabled[key] = selected;
                          });
                          // 부모 화면이 이미 사라졌으면 setState를 호출하지 않는다.
                          _safeSetState(() {
                            _categoryEnabled[key] = selected;
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(context);
                      },
                      child: Text(l10n.closeButton), // 다국어 적용
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }


  // build: 지도 화면 UI 렌더링
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    // UI에 표시될 카테고리 목록을 AppLocalizations를 사용하여 동적으로 생성합니다.
    _placeCategoriesForUI = [
      {'category': l10n.emergencyAndSafety, 'subcategory': l10n.hospitalLocation, 'key_category': 'emergency_safety', 'key_subcategory': 'hospital_location'},
      {'category': l10n.emergencyAndSafety, 'subcategory': l10n.pharmacyLocation, 'key_category': 'emergency_safety', 'key_subcategory': 'pharmacy_location'},
      {'category': l10n.emergencyAndSafety, 'subcategory': l10n.policeStation, 'key_category': 'emergency_safety', 'key_subcategory': 'police_station'},
      {'category': l10n.financialAndExchange, 'subcategory': l10n.atmLocation, 'key_category': 'finance_exchange', 'key_subcategory': 'atm_location'},
      {'category': l10n.financialAndExchange, 'subcategory': l10n.bankLocation, 'key_category': 'finance_exchange', 'key_subcategory': 'bank_location'},
      {'category': l10n.financialAndExchange, 'subcategory': l10n.currencyExchangeLocation, 'key_category': 'finance_exchange', 'key_subcategory': 'currency_exchange_location'},
      {'category': l10n.convenienceFacilities, 'subcategory': l10n.publicRestroom, 'key_category': 'convenience_facilities', 'key_subcategory': 'public_restroom'},
      {'category': l10n.convenienceFacilities, 'subcategory': l10n.locker, 'key_category': 'convenience_facilities', 'key_subcategory': 'locker'},
      {'category': l10n.convenienceFacilities, 'subcategory': l10n.phoneChargingLocation, 'key_category': 'convenience_facilities', 'key_subcategory': 'phone_charging_location'},
      {'category': l10n.publicWifi, 'subcategory': l10n.publicWifiLocation, 'key_category': 'public_wifi', 'key_subcategory': 'public_wifi_location'},
    ];

    // 데이터 페치 호출 (initializeData에서 이미 호출되었을 수 있으나,
    // initState에서 context 사용이 어려웠던 문제를 여기서 해결)
    if (_isLoading && _syncProgressMessage.isEmpty) {
      // 최초 로딩 메시지 설정
      _syncProgressMessage = l10n.dataSyncing;
      // 비동기 데이터 로드를 여기서 트리거 (이미 initState에서 호출되었으므로 중복 호출 방지 로직 필요)
      // 또는 _initializeData에서 `_fetchData`를 호출하기 전에 context가 유효한지 확인하는 것이 좋습니다.
      // 일단 여기서는 이미 호출되었다고 가정하고 메시지만 설정합니다.
    }


    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.mapScreenTitle),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(
              _syncProgressMessage,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16),
            ),
          ],
        ),
      )
          : Stack(
        children: [
          if (_isMapVisible) // 지도가 준비되면 표시
            GoogleMap(
              onMapCreated: _onMapCreated,
              initialCameraPosition: CameraPosition(
                target: _currentPosition ?? initialPosition,
                zoom: 14.0,
              ),
              myLocationEnabled: _locationPermissionGranted,
              myLocationButtonEnabled: _locationPermissionGranted,
              // _getMarkers는 이제 build 메서드 밖에서 정의되므로 직접 호출
              markers: _getFilteredPlaces().map(_buildMarker).toSet(),
            ),
          Positioned(
            top: 10,
            left: 10,
            right: 10,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _categoryEnabled.keys.map((key) {
                  // 카테고리 필터 칩의 라벨도 번역
                  String displayedText = l10n.translateCategory(key);
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4.0),
                    child: FilterChip(
                      label: Text(displayedText),
                      selected: _categoryEnabled[key]!,
                      onSelected: (bool selected) {
                        setState(() {
                          _categoryEnabled[key] = selected;
                        });
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          Positioned(
            bottom: 16,
            right: 16,
            child: FloatingActionButton(
              onPressed: _showAddPlaceDialog,
              tooltip: l10n.addPlaceTooltip, // 툴팁도 다국어 적용
              child: const Icon(Icons.add),
            ),
          ),
          // 카테고리 필터 시트를 여는 버튼 (기존 FloatingActionButton과 겹칠 수 있으므로 위치 조정 필요)
          Positioned(
            bottom: 16.0,
            left: 16.0,
            child: FloatingActionButton.extended(
              onPressed: () {
                _showCategoryFilterSheet(context);
              },
              label: Text(l10n.filterCategories),
              icon: const Icon(Icons.filter_list),
            ),
          ),
        ],
      ),
    );
  }
}