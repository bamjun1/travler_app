// lib/utils/app_localizations_extension.dart
import 'package:flutter/widgets.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';

extension AppLocalizationsExtension on AppLocalizations {
  String translateCategory(String categoryKey) {
    switch (categoryKey) {
      case 'emergency_safety':
        return emergencyAndSafety;
      case 'finance_exchange':
        return financialAndExchange;
      case 'convenience_facilities':
        return convenienceFacilities;
      case 'public_wifi':
        return publicWifi;
      default:
        return categoryKey; // 번역 키를 찾지 못하면 키 자체를 반환 (디버깅 용이)
    }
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