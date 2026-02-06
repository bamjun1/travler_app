// lib/utils/app_localizations_extension.dart
import 'package:flutter/widgets.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';

/// 지도 카테고리 번역 키 모음.
///
/// 키는 지도/장소 데이터(예: `Place.category`)에 저장되는 값이며,
/// 화면에는 [AppLocalizationsExtension.translateCategory]로 변환해 노출한다.
abstract final class L10nCategoryKeys {
  static const String emergencySafety = 'emergency_safety';
  static const String financeExchange = 'finance_exchange';
  static const String convenienceFacilities = 'convenience_facilities';
  static const String publicWifi = 'public_wifi';

  /// 지원하는 모든 카테고리 키(순서 보장).
  static const List<String> all = <String>[
    emergencySafety,
    financeExchange,
    convenienceFacilities,
    publicWifi,
  ];
}

/// 지도 하위 카테고리 번역 키 모음.
abstract final class L10nSubcategoryKeys {
  static const String hospitalLocation = 'hospital_location';
  static const String pharmacyLocation = 'pharmacy_location';
  static const String policeStation = 'police_station';
  static const String atmLocation = 'atm_location';
  static const String bankLocation = 'bank_location';
  static const String currencyExchangeLocation = 'currency_exchange_location';
  static const String publicRestroom = 'public_restroom';
  static const String locker = 'locker';
  static const String phoneChargingLocation = 'phone_charging_location';
  static const String publicWifiLocation = 'public_wifi_location';

  /// 지원하는 모든 하위 카테고리 키(순서 보장).
  static const List<String> all = <String>[
    hospitalLocation,
    pharmacyLocation,
    policeStation,
    atmLocation,
    bankLocation,
    currencyExchangeLocation,
    publicRestroom,
    locker,
    phoneChargingLocation,
    publicWifiLocation,
  ];
}

/// [AppLocalizations]에서 문자열을 뽑아내는 선택자 시그니처.
typedef L10nSelector = String Function(AppLocalizations l10n);

final Map<String, L10nSelector> _categoryResolvers = <String, L10nSelector>{
  L10nCategoryKeys.emergencySafety: (AppLocalizations l10n) =>
      l10n.emergencyAndSafety,
  L10nCategoryKeys.financeExchange: (AppLocalizations l10n) =>
      l10n.financialAndExchange,
  L10nCategoryKeys.convenienceFacilities: (AppLocalizations l10n) =>
      l10n.convenienceFacilities,
  L10nCategoryKeys.publicWifi: (AppLocalizations l10n) => l10n.publicWifi,
};

final Map<String, L10nSelector> _subcategoryResolvers =
    <String, L10nSelector>{
  L10nSubcategoryKeys.hospitalLocation: (AppLocalizations l10n) =>
      l10n.hospitalLocation,
  L10nSubcategoryKeys.pharmacyLocation: (AppLocalizations l10n) =>
      l10n.pharmacyLocation,
  L10nSubcategoryKeys.policeStation: (AppLocalizations l10n) =>
      l10n.policeStation,
  L10nSubcategoryKeys.atmLocation: (AppLocalizations l10n) => l10n.atmLocation,
  L10nSubcategoryKeys.bankLocation: (AppLocalizations l10n) =>
      l10n.bankLocation,
  L10nSubcategoryKeys.currencyExchangeLocation: (AppLocalizations l10n) =>
      l10n.currencyExchangeLocation,
  L10nSubcategoryKeys.publicRestroom: (AppLocalizations l10n) =>
      l10n.publicRestroom,
  L10nSubcategoryKeys.locker: (AppLocalizations l10n) => l10n.locker,
  L10nSubcategoryKeys.phoneChargingLocation: (AppLocalizations l10n) =>
      l10n.phoneChargingLocation,
  L10nSubcategoryKeys.publicWifiLocation: (AppLocalizations l10n) =>
      l10n.publicWifiLocation,
};

/// 공백만 있는 문자열을 `null`로 정규화한다.
String? _trimToNull(String? value) {
  final String trimmed = value?.trim() ?? '';
  return trimmed.isEmpty ? null : trimmed;
}

/// 키를 번역문으로 변환한다. 번역할 수 없으면 `null`.
String? _tryTranslateKey(
  AppLocalizations l10n,
  String? rawKey,
  Map<String, L10nSelector> resolvers,
) {
  final String? key = _trimToNull(rawKey);
  if (key == null) {
    return null;
  }
  final L10nSelector? resolver = resolvers[key];
  if (resolver == null) {
    return null;
  }
  return _trimToNull(resolver(l10n));
}

/// 키를 번역문으로 변환하되, 누락/미등록 키는 안전한 값으로 대체한다.
///
/// - `null`/공백 키: [fallback](공백이면 무시) 또는 [AppLocalizations.unknown].
/// - 미등록 키/빈 번역문: 앞뒤 공백을 제거한 키 자체(디버깅 용이).
String _translateKey(
  AppLocalizations l10n,
  String? rawKey,
  Map<String, L10nSelector> resolvers,
  String? fallback,
) {
  final String? key = _trimToNull(rawKey);
  if (key == null) {
    return _trimToNull(fallback) ?? l10n.unknown;
  }
  return _tryTranslateKey(l10n, key, resolvers) ?? key;
}

/// 번역 키 → [AppLocalizations] 문자열 매핑 확장.
///
/// 모든 조회는 `null`/공백 키에 안전하며, 등록되지 않은 키는
/// 디버깅이 가능하도록 키 자체를(앞뒤 공백 제거 후) 반환한다.
extension AppLocalizationsExtension on AppLocalizations {
  /// 번역을 지원하는 카테고리 키 목록.
  static Iterable<String> get supportedCategoryKeys =>
      _categoryResolvers.keys;

  /// 번역을 지원하는 하위 카테고리 키 목록.
  static Iterable<String> get supportedSubcategoryKeys =>
      _subcategoryResolvers.keys;

  /// 카테고리 키를 현재 로케일 문구로 변환한다.
  ///
  /// - `null`/공백 키: [fallback]이 있으면 [fallback], 없으면 `unknown` 문구.
  /// - 등록되지 않은 키: 앞뒤 공백을 제거한 키 자체(디버깅 용이).
  /// - 번역 결과가 비어 있는 경우: 키 자체.
  String translateCategory(String? categoryKey, {String? fallback}) =>
      _translateKey(this, categoryKey, _categoryResolvers, fallback);

  /// 하위 카테고리 키를 현재 로케일 문구로 변환한다.
  ///
  /// 동작 규칙은 [translateCategory]와 동일하다.
  String translateSubcategory(String? subcategoryKey, {String? fallback}) =>
      _translateKey(this, subcategoryKey, _subcategoryResolvers, fallback);

  /// 카테고리 키를 변환하되, 번역할 수 없으면 `null`을 반환한다.
  String? tryTranslateCategory(String? categoryKey) =>
      _tryTranslateKey(this, categoryKey, _categoryResolvers);

  /// 하위 카테고리 키를 변환하되, 번역할 수 없으면 `null`을 반환한다.
  String? tryTranslateSubcategory(String? subcategoryKey) =>
      _tryTranslateKey(this, subcategoryKey, _subcategoryResolvers);
}

/// [BuildContext]에서 로컬라이제이션을 안전하게 조회하기 위한 확장.
///
/// `AppLocalizations.of(context)`는 delegate가 없는 위젯 트리(예: 테스트)에서
/// `null`을 반환하므로, 화면 코드는 [l10nOr]로 대체 문구를 지정한다.
extension BuildContextL10nExtension on BuildContext {
  /// 현재 로케일의 [AppLocalizations]. 위젯 트리에 없으면 `null`.
  AppLocalizations? get l10n => AppLocalizations.of(this);

  /// [selector]로 문구를 조회하고, 로컬라이제이션이 없거나 결과가 비어 있으면
  /// [fallback]을 반환한다.
  String l10nOr(
    L10nSelector selector, {
    required String fallback,
  }) {
    final AppLocalizations? localizations = AppLocalizations.of(this);
    if (localizations == null) {
      return fallback;
    }
    return _trimToNull(selector(localizations)) ?? fallback;
  }

  String translateSubcategory(String subcategoryKey) {
    switch (subcategoryKey) {
      case 'hospital_location':
        return hospitalLocation;
      case 'pharmacy_location':
        return pharmacyLocation;
      case 'police_station':
        return policeStation;
      case 'atm_location':
        return atmLocation;
      case 'bank_location':
        return bankLocation;
      case 'currency_exchange_location':
        return currencyExchangeLocation;
      case 'public_restroom':
        return publicRestroom;
      case 'locker':
        return locker;
      case 'phone_charging_location':
        return phoneChargingLocation;
      case 'public_wifi_location':
        return publicWifiLocation;
      default:
        return subcategoryKey; // 번역 키를 찾지 못하면 키 자체를 반환
    }
  }
}