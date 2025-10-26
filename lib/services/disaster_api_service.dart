import 'dart:convert';

import 'package:app_for_traveler/core/core.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

/// 재난문자 API(DSSP-IF-00247)를 호출해 오늘의 재난문자를 조회하는 서비스.
///
/// 외부 API 오류/시간 초과/빈 응답/잘못된 JSON을 모두 [Result] 실패 값으로
/// 변환하며 예외를 호출자에게 전파하지 않는다.
class DisasterApiService {
  DisasterApiService({
    http.Client? client,
    Duration timeout = AppConstants.disasterApiTimeout,
    String? apiKey,
    DateTime Function()? clock,
  })  : _client = client,
        _timeout = timeout,
        _apiKey = apiKey ?? defaultApiKey,
        _now = clock ?? DateTime.now;

  /// 재난문자 API 기본 엔드포인트.
  static const String baseUrl =
      'https://www.safetydata.go.kr/V2/api/DSSP-IF-00247';

  /// 컴파일 타임에 `--dart-define=DISASTER_API_KEY=...`로 주입 가능한 서비스 키.
  ///
  /// 기본값은 로컬 개발/데모용이며 운영 배포에서는 반드시 주입해야 한다.
  static const String defaultApiKey = String.fromEnvironment(
    'DISASTER_API_KEY',
    defaultValue: '9UR9VNA127E8IFG3',
  );

  static final DateFormat _timestampFormat = DateFormat('yyyy/MM/dd HH:mm:ss');
  static final AppLogger _logger = AppLogger.forTag('DisasterApiService');

  /// 주입된 클라이언트가 없으면 요청마다 `http` 패키지가 클라이언트를 생성/종료한다.
  final http.Client? _client;
  final Duration _timeout;
  final String _apiKey;
  final DateTime Function() _now;

  /// [date](기본: 현재 날짜)의 재난문자 목록을 조회한다.
  ///
  /// 성공 시 `sn`, `msg`, `timestamp` 키를 가진 맵 목록을 반환한다.
  /// 실패 시 [ValidationError]/[NetworkError]/[ApiError]/[ParsingError]를
  /// 담은 [Failure]를 반환한다.
  Future<Result<List<Map<String, dynamic>>>> fetchTodayDisasterMessages({
    DateTime? date,
  }) {
    return Result.guardAsync<List<Map<String, dynamic>>>(() async {
      final String serviceKey = _normalizeServiceKey(_apiKey);
      if (serviceKey.isEmpty) {
        throw const ValidationError(
          message: '재난문자 API 키가 설정되지 않았습니다.',
          field: 'serviceKey',
        );
      }

      final DateTime targetDate = date ?? _now();
      final Uri uri = Uri.parse(baseUrl).replace(queryParameters: <String, String>{
        'serviceKey': serviceKey,
        'numOfRows': AppConstants.disasterMessagePageSize.toString(),
        'pageNo': '1',
        'returnType': 'json',
        'crtDt': _formatDate(targetDate),
      });

      final http.Response response = await _get(
        uri,
        headers: const <String, String>{'Accept': 'application/json'},
      );

      if (response.statusCode != 200) {
        throw ApiError(
          message: '재난문자 API 오류: HTTP ${response.statusCode}',
          statusCode: response.statusCode,
          endpoint: baseUrl,
        );
      }

      final String body = const Utf8Decoder(allowMalformed: true)
          .convert(response.bodyBytes)
          .trim();
      if (body.isEmpty) {
        throw const ParsingError(
          message: '재난문자 API 응답이 비어 있습니다.',
          source: 'disaster_messages',
        );
      }

      final dynamic decoded;
      try {
        decoded = jsonDecode(body);
      } on FormatException catch (error, stackTrace) {
        throw ParsingError(
          message: '재난문자 API 응답 형식이 올바르지 않습니다: ${error.message}',
          cause: error,
          stackTrace: stackTrace,
          source: 'disaster_messages',
        );
      }

      if (decoded is! Map) {
        throw const ParsingError(
          message: '재난문자 API 응답이 JSON 객체가 아닙니다.',
          source: 'disaster_messages',
        );
      }

      final Map<dynamic, dynamic> payload = decoded;
      final dynamic header = payload['header'];
      if (header is Map) {
        final String resultCode = header['resultCode']?.toString().trim() ?? '';
        if (resultCode == '03') {
          // NODATA_ERROR: 해당 날짜에 재난문자가 없는 정상 응답.
          return <Map<String, dynamic>>[];
        }
        if (resultCode.isNotEmpty && resultCode != '00') {
          final String resultMsg = header['resultMsg']?.toString().trim() ?? '';
          throw ApiError(
            message: '재난문자 API 오류 응답[$resultCode] ${resultMsg.trim()}'.trim(),
            statusCode: response.statusCode,
            endpoint: baseUrl,
          );
        }
      }

      final dynamic rawBody = payload['body'];
      if (rawBody is! List) {
        throw const ParsingError(
          message: '재난문자 API 응답에 body 목록이 없습니다.',
          source: 'disaster_messages',
        );
      }

      final List<Map<String, dynamic>> messages = <Map<String, dynamic>>[];
      for (int index = 0; index < rawBody.length; index++) {
        final dynamic rawItem = rawBody[index];
        if (rawItem is! Map) {
          throw ParsingError(
            message: '재난문자 항목[$index]이(가) 객체가 아닙니다.',
            source: 'disaster_messages',
          );
        }

        final Map<dynamic, dynamic> item = rawItem;
        final dynamic rawMessage = item['MSG_CN'];
        if (rawMessage is! String || rawMessage.trim().isEmpty) {
          throw ParsingError(
            message: '재난문자 항목[$index]의 MSG_CN이(가) 비어 있습니다.',
            source: 'disaster_messages',
          );
        }

        final int? sn = _parseSerialNumber(item['SN']);
        if (sn == null) {
          throw ParsingError(
            message: '재난문자 항목[$index]의 SN을 해석할 수 없습니다.',
            source: 'disaster_messages',
          );
        }

        messages.add(<String, dynamic>{
          'sn': sn,
          'msg': rawMessage,
          'timestamp': _parseTimestamp(item['CRT_DT']),
        });
      }

      return messages;
    });
  }

  Future<http.Response> _get(Uri uri, Map<String, String> headers) {
    final http.Client? client = _client;
    final Future<http.Response> request = client == null
        ? http.get(uri, headers: headers)
        : client.get(uri, headers: headers);
    return request.timeout(_timeout);
  }

  int? _parseSerialNumber(Object? rawValue) {
    if (rawValue is int) return rawValue;
    if (rawValue is num) return rawValue.toInt();
    if (rawValue is String) return int.tryParse(rawValue.trim());
    return null;
  }

  /// data.go.kr 서비스 키는 URL 인코딩된 형태로 배포되는 경우가 있어
  /// 쿼리 파라미터 인코딩 전에 디코딩된 원본 키로 정규화한다.
  String _normalizeServiceKey(String rawKey) {
    final String trimmed = rawKey.trim();
    if (!trimmed.contains('%')) return trimmed;
    try {
      return Uri.decodeComponent(trimmed);
    } catch (_) {
      return trimmed;
    }
  }

  DateTime _parseTimestamp(Object? rawValue) {
    if (rawValue is String && rawValue.trim().isNotEmpty) {
      try {
        return _timestampFormat.parseStrict(rawValue.trim());
      } on FormatException {
        _logger.warning(
          '재난문자 CRT_DT 형식을 해석하지 못해 현재 시각으로 대체합니다: $rawValue',
        );
      }
    } else {
      _logger.warning('재난문자 CRT_DT 값이 없어 현재 시각으로 대체합니다.');
    }
    return _now();
  }

  String _formatDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}${_twoDigits(date.month)}${_twoDigits(date.day)}';

  static String _twoDigits(int value) => value.toString().padLeft(2, '0');
}
