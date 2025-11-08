import 'dart:convert';

import 'package:app_for_traveler/core/core.dart';
import 'package:http/http.dart' as http;

class KakaoTranslateService {
  static const String kakaoApiKey = '008935e7ada68384e86fbd19dcb8fc10'; // Kakao API Key
  static const String translateUrl = 'https://dapi.kakao.com/v2/translation/translate';

  // 번역 요청 함수
  Future<String> translate(String text, String targetLanguage) async {
    final response = await http.post(
      Uri.parse(translateUrl),
      headers: {
        'Authorization': 'KakaoAK $kakaoApiKey',
        'Content-Type': 'application/x-www-form-urlencoded',
      },
      body: {
        'query': text, // 번역할 텍스트
        'target_lang': targetLanguage, // 목표 언어 (예: 'en' - 영어, 'ko' - 한국어)
      },
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return data['translated_text'][0][0]; // 번역된 텍스트 반환
    } else {
      throw Exception('번역 API 호출 실패: ${response.statusCode}');
    }
  }
}
