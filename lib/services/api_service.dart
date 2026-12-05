import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../core/localization/language_manager.dart';
import '../models/user_model.dart';
import '../models/yatra_model.dart';
import '../models/journey_models.dart';
import 'fast2sms_service.dart';
import 'fcm_notification_service.dart';

class ApiService {
  // Set to true to use the live production server, false for local testing
  static const bool isLive = false;

  // Local backend configuration:
  // Active Wi-Fi IP = 192.168.29.227, Port = 3020
  static const String _localIp = '192.168.29.227';
  static const int _localPort = 3020;

  static String get baseUrl {
    if (isLive) {
      return 'https://api.bharatpray.com';
    }
    return 'http://$_localIp:$_localPort';
  }

  static void _logApiCall(String method, Uri uri, {Map<String, String>? headers}) {
    final authHeader = headers?['Authorization'] ?? '';
    final token = authHeader.startsWith('Bearer ') ? authHeader.substring(7) : authHeader;
    final tokenLen = token.length;
    final tokenPreview = tokenLen > 12 ? '${token.substring(0, 8)}...${token.substring(tokenLen - 4)}' : token;
    print('[API] $method $uri | tokenLen: $tokenLen | token: $tokenPreview');
  }

  static void _logApiResponse(String method, Uri uri, http.Response response) {
    final body = response.body;
    final snippet = body.length > 250 ? '${body.substring(0, 250)}...' : body;
    print('[API RESPONSE] $method $uri | status: ${response.statusCode} | body: $snippet');
  }

  static Future<T> _runBhajanApi<T>(String apiName, Future<T> Function() request) async {
    try {
      return await request();
    } catch (e) {
      print('[BHAJAN API ERROR] $apiName | $e');
      rethrow;
    }
  }

  static Future<T> _runGranthApi<T>(String apiName, Future<T> Function() request) async {
    try {
      return await request();
    } catch (e) {
      print('[GRANTH API ERROR] $apiName | $e');
      rethrow;
    }
  }

  static Map<String, String>? _optionalAuthHeaders(String? token) {
    if (token == null || token.trim().isEmpty) return null;
    return _authHeaders(token);
  }

  static String resolveImageUrl(String? url) {
    if (url == null || url.trim().isEmpty) return '';
    var trimmed = url.trim();
    if (trimmed.startsWith('assets/')) return trimmed; // Keep local assets as is

    // Keep data:image intact
    if (trimmed.contains('data:image')) {
      final idx = trimmed.indexOf('data:image');
      return trimmed.substring(idx);
    }

    // Keep absolute local filesystem paths unchanged (so local cache/picked files load correctly)
    if (trimmed.startsWith('/data/') ||
        trimmed.startsWith('/storage/') ||
        trimmed.startsWith('file://') ||
        trimmed.startsWith('/Users/')) {
      return trimmed;
    }

    // Normalize port 3020 URLs (force http scheme and point to active baseUrl)
    trimmed = trimmed.replaceAll('https://api.bharatpray.com', baseUrl);
    trimmed = trimmed.replaceAll('http://api.bharatpray.com', baseUrl);
    trimmed = trimmed.replaceAll('https://localhost:3021', baseUrl);
    trimmed = trimmed.replaceAll('http://localhost:3021', baseUrl);
    trimmed = trimmed.replaceAll('https://127.0.0.1:3021', baseUrl);
    trimmed = trimmed.replaceAll('http://127.0.0.1:3021', baseUrl);
    trimmed = trimmed.replaceAll('https://localhost:3020', baseUrl);
    trimmed = trimmed.replaceAll('http://localhost:3020', baseUrl);
    trimmed = trimmed.replaceAll('https://127.0.0.1:3020', baseUrl);
    trimmed = trimmed.replaceAll('http://127.0.0.1:3020', baseUrl);
    trimmed = trimmed.replaceAll('http://192.168.29.73:3020', baseUrl);
    trimmed = trimmed.replaceAll('http://192.168.29.73:3021', baseUrl);
    trimmed = trimmed.replaceAll('http://192.168.29.227:3020', baseUrl);
    trimmed = trimmed.replaceAll('http://192.168.29.227:3021', baseUrl);
    trimmed = trimmed.replaceAll('http://192.168.29.249:3020', baseUrl);
    trimmed = trimmed.replaceAll('http://192.168.29.249:3021', baseUrl);
    trimmed = trimmed.replaceAll('http://192.168.29.113:3021', baseUrl);
    trimmed = trimmed.replaceAll('http://10.192.149.19:3021', baseUrl);
    trimmed = trimmed.replaceAll('http://10.192.149.19:3020', baseUrl);

    // Rewrite any private LAN IP or localhost backend URL (:3020 / :3021) to active baseUrl
    // so moving the project to another PC's Wi-Fi IP works automatically!
    trimmed = trimmed.replaceAll(
      RegExp(r'https?://(?:192\.168\.\d+\.\d+|10\.\d+\.\d+\.\d+|172\.(?:1[6-9]|2\d|3[01])\.\d+\.\d+|localhost|127\.0\.0\.1):(?:3020|3021)'),
      baseUrl,
    );

    // Clean up any double slashes in the path
    trimmed = trimmed.replaceAll('//uploads/', '/uploads/');
    trimmed = trimmed.replaceAll('//api/', '/api/');

    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }

    // Keep API stream endpoints (like /api/jap-videos/<filename>) directly under baseUrl
    if (trimmed.startsWith('/api/') || trimmed.startsWith('api/')) {
      final pathPrefix = trimmed.startsWith('/') ? '' : '/';
      return '$baseUrl$pathPrefix$trimmed';
    }

    final isUploads = trimmed.contains('uploads/');
    final pathPrefix = trimmed.startsWith('/') ? '' : '/';
    return '$baseUrl${isUploads ? "" : "/uploads"}$pathPrefix$trimmed';
  }

  static final List<String> _fallbackHosts = isLive
      ? const ['api.bharatpray.com']
      : const ['192.168.29.227', '192.168.29.209', '192.168.29.178', '192.168.29.73', '192.168.29.74', '127.0.0.1', '10.0.2.2', 'api.bharatpray.com'];

  static Map<String, String> _withDefaultHeaders([Map<String, String>? headers]) {
    final langCode = LanguageManager.instance.currentLanguageCode;
    final map = <String, String>{
      'Accept-Language': langCode,
    };
    if (headers != null) {
      map.addAll(headers);
      if (!headers.containsKey('Accept-Language')) {
        map['Accept-Language'] = langCode;
      }
    }
    return map;
  }

  static Future<http.Response> _safeGet(Uri uri, {Map<String, String>? headers}) async {
    final effectiveHeaders = _withDefaultHeaders(headers);
    try {
      _logApiCall('GET', uri, headers: effectiveHeaders);
      final response = await http.get(uri, headers: effectiveHeaders).timeout(const Duration(seconds: 4));
      _logApiResponse('GET', uri, response);
      if (response.statusCode >= 500) {
        throw HttpException('Server returned error ${response.statusCode}');
      }
      return response;
    } catch (e) {
      for (final host in _fallbackHosts) {
        if (host == uri.host) continue;
        try {
          final isHttps = (host == 'api.bharatpray.com');
          final fallbackUri = uri.replace(
            scheme: isHttps ? 'https' : 'http',
            host: host,
            port: isHttps ? null : _localPort,
          );
          _logApiCall('GET (Fallback $host)', fallbackUri, headers: effectiveHeaders);
          final res = await http.get(fallbackUri, headers: effectiveHeaders).timeout(const Duration(seconds: 4));
          _logApiResponse('GET (Fallback $host)', fallbackUri, res);
          if (res.statusCode < 500) {
            return res;
          }
        } catch (_) {}
      }
      print('[API ERROR] GET $uri | $e');
      rethrow;
    }
  }

  static Future<http.Response> _safePost(Uri uri, {Map<String, String>? headers, Object? body}) async {
    final effectiveHeaders = _withDefaultHeaders(headers);
    try {
      _logApiCall('POST', uri, headers: effectiveHeaders);
      final response = await http.post(uri, headers: effectiveHeaders, body: body).timeout(const Duration(seconds: 4));
      _logApiResponse('POST', uri, response);
      if (response.statusCode >= 500) {
        throw HttpException('Server returned error ${response.statusCode}');
      }
      return response;
    } catch (e) {
      for (final host in _fallbackHosts) {
        if (host == uri.host) continue;
        try {
          final isHttps = (host == 'api.bharatpray.com');
          final fallbackUri = uri.replace(
            scheme: isHttps ? 'https' : 'http',
            host: host,
            port: isHttps ? null : _localPort,
          );
          _logApiCall('POST (Fallback $host)', fallbackUri, headers: effectiveHeaders);
          final res = await http.post(fallbackUri, headers: effectiveHeaders, body: body).timeout(const Duration(seconds: 4));
          _logApiResponse('POST (Fallback $host)', fallbackUri, res);
          if (res.statusCode < 500) {
            return res;
          }
        } catch (_) {}
      }
      print('[API ERROR] POST $uri | $e');
      rethrow;
    }
  }

  static Future<http.Response> _safePut(Uri uri, {Map<String, String>? headers, Object? body}) async {
    final effectiveHeaders = _withDefaultHeaders(headers);
    try {
      _logApiCall('PUT', uri, headers: effectiveHeaders);
      final response = await http.put(uri, headers: effectiveHeaders, body: body).timeout(const Duration(seconds: 10));
      _logApiResponse('PUT', uri, response);
      if (response.statusCode >= 500) {
        throw HttpException('Server returned error ${response.statusCode}');
      }
      return response;
    } catch (e) {
      for (final host in _fallbackHosts) {
        if (host == uri.host) continue;
        try {
          final isHttps = (host == 'api.bharatpray.com');
          final fallbackUri = uri.replace(
            scheme: isHttps ? 'https' : 'http',
            host: host,
            port: isHttps ? null : _localPort,
          );
          _logApiCall('PUT (Fallback $host)', fallbackUri, headers: effectiveHeaders);
          final res = await http.put(fallbackUri, headers: effectiveHeaders, body: body).timeout(const Duration(seconds: 4));
          _logApiResponse('PUT (Fallback $host)', fallbackUri, res);
          if (res.statusCode < 500) {
            return res;
          }
        } catch (_) {}
      }
      print('[API ERROR] PUT $uri | $e');
      rethrow;
    }
  }

  static Future<http.Response> _safePatch(Uri uri, {Map<String, String>? headers, Object? body}) async {
    final effectiveHeaders = _withDefaultHeaders(headers);
    try {
      _logApiCall('PATCH', uri, headers: effectiveHeaders);
      final response = await http.patch(uri, headers: effectiveHeaders, body: body).timeout(const Duration(seconds: 15));
      _logApiResponse('PATCH', uri, response);
      if (response.statusCode >= 500) {
        throw HttpException('Server returned error ${response.statusCode}');
      }
      return response;
    } catch (e) {
      for (final host in _fallbackHosts) {
        if (host == uri.host) continue;
        try {
          final isHttps = (host == 'api.bharatpray.com');
          final fallbackUri = uri.replace(
            scheme: isHttps ? 'https' : 'http',
            host: host,
            port: isHttps ? null : _localPort,
          );
          final res = await http.patch(fallbackUri, headers: effectiveHeaders, body: body).timeout(const Duration(seconds: 4));
          if (res.statusCode < 500) {
            return res;
          }
        } catch (_) {}
      }
      print('[API ERROR] PATCH $uri | $e');
      rethrow;
    }
  }

  static Future<http.Response> _safeDelete(Uri uri, {Map<String, String>? headers, Object? body}) async {
    final effectiveHeaders = _withDefaultHeaders(headers);
    try {
      _logApiCall('DELETE', uri, headers: effectiveHeaders);
      final response = await http.delete(uri, headers: effectiveHeaders, body: body).timeout(const Duration(seconds: 15));
      _logApiResponse('DELETE', uri, response);
      if (response.statusCode >= 500) {
        throw HttpException('Server returned error ${response.statusCode}');
      }
      return response;
    } catch (e) {
      for (final host in _fallbackHosts) {
        if (host == uri.host) continue;
        try {
          final isHttps = (host == 'api.bharatpray.com');
          final fallbackUri = uri.replace(
            scheme: isHttps ? 'https' : 'http',
            host: host,
            port: isHttps ? null : _localPort,
          );
          final res = await http.delete(fallbackUri, headers: effectiveHeaders, body: body).timeout(const Duration(seconds: 4));
          if (res.statusCode < 500) {
            return res;
          }
        } catch (_) {}
      }
      print('[API ERROR] DELETE $uri | $e');
      rethrow;
    }
  }

  static Map<String, String> _jsonHeaders({String? token}) {
    return {
      'Content-Type': 'application/json',
      'Accept-Language': LanguageManager.instance.currentLanguageCode,
      if (token != null && token.trim().isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  static Map<String, String> _authHeaders(String token) {
    return {
      'Authorization': 'Bearer $token',
      'Accept-Language': LanguageManager.instance.currentLanguageCode,
    };
  }

  static Map<String, String> getAuthHeaders(String token) {
    return _authHeaders(token);
  }

  // Helper to handle http responses
  static Map<String, dynamic> _processResponse(http.Response response) {
    try {
      final body = json.decode(response.body);
      if (response.statusCode == 200 || response.statusCode == 201) {
        if (body is Map<String, dynamic> && body['IsSuccess'] == true) {
          return body;
        } else {
          throw Exception(body['Message'] ?? 'Something went wrong.');
        }
      } else {
        throw Exception(body['Message'] ?? 'Server returned error status ${response.statusCode}');
      }
    } on FormatException {
      throw Exception('Failed to decode server response. Status: ${response.statusCode}');
    }
  }

  // POST /user/send-otp
  static Future<Map<String, dynamic>> sendOtp(String contact, {String? fcmToken}) async {
    final token = fcmToken ?? await FcmNotificationService.instance.getDeviceToken() ?? '';
    final response = await _safePost(
      Uri.parse('$baseUrl/user/send-otp'),
      headers: {'Content-Type': 'application/json'},
      body: json.encode({
        'contact': contact,
        'device_type': Platform.isAndroid ? 'android' : 'ios',
        'device_id': 'mobile_device',
        'fcm_token': token,
      }),
    );
    final res = _processResponse(response);
    final devOtp = res['Data']?['dev_mode_otp']?.toString();
    if (devOtp != null && devOtp.isNotEmpty && !contact.contains('@')) {
      await Fast2SmsService.sendOtp(mobileNumber: contact, otp: devOtp);
    }
    return res;
  }

  // POST /user/verify-otp
  static Future<Map<String, dynamic>> verifyOtp(String contact, String otp, {String? fcmToken, String? name}) async {
    final token = fcmToken ?? await FcmNotificationService.instance.getDeviceToken() ?? '';
    final payload = {
      'contact': contact,
      'otp': otp,
      'device_type': Platform.isAndroid ? 'android' : 'ios',
      'device_id': 'mobile_device',
      'fcm_token': token,
    };
    if (name != null && name.trim().isNotEmpty) {
      payload['name'] = name.trim();
    }
    final response = await _safePost(
      Uri.parse('$baseUrl/user/verify-otp'),
      headers: {'Content-Type': 'application/json'},
      body: json.encode(payload),
    );
    return _processResponse(response);
  }

  // POST /user/google-auth
  static Future<Map<String, dynamic>> googleAuth({
    required String googleId,
    required String email,
    required String name,
    required String profilePic,
    String? fcmToken,
  }) async {
    final token = fcmToken ?? await FcmNotificationService.instance.getDeviceToken() ?? '';
    final response = await _safePost(
      Uri.parse('$baseUrl/user/google-auth'),
      headers: {'Content-Type': 'application/json'},
      body: json.encode({
        'google_id': googleId,
        'email': email,
        'name': name,
        'profile_pic': profilePic,
        'device_type': Platform.isAndroid ? 'android' : 'ios',
        'device_id': 'mobile_device',
        'fcm_token': token,
      }),
    );
    return _processResponse(response);
  }

  // POST /user/register (Multipart for profile_pic upload)
  static Future<Map<String, dynamic>> registerUser({
    required String name,
    required String contact,
    File? profilePicFile,
    String? fcmToken,
  }) async {
    final uri = Uri.parse('$baseUrl/user/register');
    final request = http.MultipartRequest('POST', uri);
    final token = fcmToken ?? await FcmNotificationService.instance.getDeviceToken() ?? '';

    request.fields['name'] = name;
    request.fields['contact'] = contact;
    request.fields['device_type'] = Platform.isAndroid ? 'android' : 'ios';
    request.fields['device_id'] = 'mobile_device';
    request.fields['fcm_token'] = token;

    if (profilePicFile != null) {
      final stream = http.ByteStream(profilePicFile.openRead());
      final length = await profilePicFile.length();
      final multipartFile = http.MultipartFile(
        'profile_pic',
        stream,
        length,
        filename: 'profile_pic.png',
      );
      request.files.add(multipartFile);
    }

    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);
    final res = _processResponse(response);
    final devOtp = res['Data']?['dev_mode_otp']?.toString();
    if (devOtp != null && devOtp.isNotEmpty && !contact.contains('@')) {
      await Fast2SmsService.sendOtp(mobileNumber: contact, otp: devOtp);
    }
    return res;
  }

  // POST /user/update-fcm-token
  static Future<Map<String, dynamic>> updateFcmToken(String fcmToken, {String? token}) async {
    final prefs = await SharedPreferences.getInstance();
    final effectiveToken = token ?? prefs.getString('auth_token') ?? prefs.getString('token');
    if (effectiveToken == null || effectiveToken.isEmpty) {
      return {'IsSuccess': false, 'Message': 'No auth token found'};
    }
    final response = await _safePost(
      Uri.parse('$baseUrl/user/update-fcm-token'),
      headers: _jsonHeaders(token: effectiveToken),
      body: json.encode({
        'fcm_token': fcmToken,
        'device_type': Platform.isAndroid ? 'android' : 'ios',
        'device_id': 'mobile_device',
      }),
    );
    return _processResponse(response);
  }

  // GET /user/profile
  static Future<UserModel> getProfile(String token) async {
    final response = await _safeGet(
      Uri.parse('$baseUrl/user/profile'),
      headers: _jsonHeaders(token: token),
    );
    final data = _processResponse(response);
    return UserModel.fromJson(data['Data']);
  }

  // POST /user/profile/update
  static Future<Map<String, dynamic>> updateProfile(
    String token, {
    String? name,
    String? email,
    String? phone,
    String? bio,
    String? gender,
    File? profilePicFile,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/user/profile/update');
      final request = http.MultipartRequest('POST', uri);

      request.headers['Authorization'] = 'Bearer $token';
      if (name != null && name.trim().isNotEmpty) request.fields['name'] = name.trim();
      if (email != null && email.trim().isNotEmpty) request.fields['email'] = email.trim();
      if (phone != null && phone.trim().isNotEmpty) request.fields['phone'] = phone.trim();
      if (bio != null) request.fields['bio'] = bio;
      if (gender != null) request.fields['gender'] = gender;

      if (profilePicFile != null && profilePicFile.existsSync()) {
        final stream = http.ByteStream(profilePicFile.openRead());
        final length = await profilePicFile.length();
        final multipartFile = http.MultipartFile(
          'profile_pic',
          stream,
          length,
          filename: 'profile_pic.png',
        );
        request.files.add(multipartFile);
      }

      _logApiCall('POST (Multipart)', uri, headers: request.headers);
      final streamedResponse = await request.send().timeout(const Duration(seconds: 45));
      final response = await http.Response.fromStream(streamedResponse);
      _logApiResponse('POST (Multipart)', uri, response);
      final res = _processResponse(response);
      return res['Data'] is Map ? Map<String, dynamic>.from(res['Data']) : {};
    } catch (e) {
      print('[API ERROR] updateProfile | $e');
      rethrow;
    }
  }

  // GET /user/darshan/home
  static Future<Map<String, dynamic>> getDarshanHome(String token) async {
    final response = await _safeGet(
      Uri.parse('$baseUrl/user/darshan/home'),
      headers: _jsonHeaders(token: token),
    );
    return _processResponse(response)['Data'];
  }

  // GET /user/notifications
  static Future<Map<String, dynamic>> getNotifications(
    String token, {
    int page = 1,
    int limit = 20,
    String category = 'All',
    bool unreadOnly = false,
  }) async {
    final queryParams = <String, String>{
      'page': page.toString(),
      'limit': limit.toString(),
      'lang': LanguageManager.instance.currentLanguageCode,
    };
    if (category.isNotEmpty && category.toLowerCase() != 'all') {
      queryParams['category'] = category.toLowerCase();
    }
    if (unreadOnly) {
      queryParams['unread'] = 'true';
    }

    final uri = Uri.parse('$baseUrl/user/notifications').replace(queryParameters: queryParams);
    final response = await _safeGet(
      uri,
      headers: _jsonHeaders(token: token),
    );
    return _processResponse(response)['Data'] ?? {};
  }

  // POST /user/notifications/language
  static Future<void> syncPreferredLanguage(String token, String langCode) async {
    if (token.isEmpty || langCode.isEmpty) return;
    try {
      final uri = Uri.parse('$baseUrl/user/notifications/language');
      await _safePost(
        uri,
        headers: _jsonHeaders(token: token),
        body: jsonEncode({'language': langCode}),
      );
    } catch (e) {
      print('[ApiService] syncPreferredLanguage notice: $e');
    }
  }

  // POST /user/notifications/mark-read
  static Future<Map<String, dynamic>> markNotificationAsRead(
    String token, {
    String? notificationId,
    bool markAll = false,
  }) async {
    final body = <String, dynamic>{};
    if (markAll) {
      body['mark_all'] = true;
    } else if (notificationId != null) {
      body['notification_id'] = notificationId;
    }

    final response = await _safePost(
      Uri.parse('$baseUrl/user/notifications/mark-read'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode(body),
    );
    return _processResponse(response)['Data'] ?? {};
  }

  // POST /user/notifications/clear
  static Future<bool> clearNotification(
    String token, {
    String? notificationId,
    bool clearAll = false,
  }) async {
    final body = <String, dynamic>{};
    if (clearAll) {
      body['clear_all'] = true;
    } else if (notificationId != null) {
      body['notification_id'] = notificationId;
    }

    final response = await _safePost(
      Uri.parse('$baseUrl/user/notifications/clear'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode(body),
    );
    final data = _processResponse(response);
    return data['IsSuccess'] == true;
  }

  // GET /user/jap/list
  static Future<List<dynamic>> getJapList(String token) async {
    final response = await _safeGet(
      Uri.parse('$baseUrl/user/jap/list'),
      headers: _jsonHeaders(token: token),
    );
    final processed = _processResponse(response);
    final data = processed['Data'];
    if (data is List) {
      return data;
    }
    return [];
  }

  // POST /user/jap/sync-progress
  static Future<Map<String, dynamic>> syncJapProgress(
    String token,
    String japId,
    int count, {
    int? completedMalas,
    String? sessionId,
    DateTime? lastJapAt,
  }) async {
    final bodyPayload = <String, dynamic>{
      'japId': japId,
      'count': count,
    };
    if (completedMalas != null) bodyPayload['completedMalas'] = completedMalas;
    if (sessionId != null) bodyPayload['sessionId'] = sessionId;
    if (lastJapAt != null) bodyPayload['lastJapAt'] = lastJapAt.toIso8601String();

    final response = await _safePost(
      Uri.parse('$baseUrl/user/jap/sync-progress'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: json.encode(bodyPayload),
    );
    return _processResponse(response)['Data'] ?? {};
  }

  // POST /user/jap/reset-progress
  static Future<Map<String, dynamic>> resetJapProgress(
    String token,
    String japId,
  ) async {
    final response = await _safePost(
      Uri.parse('$baseUrl/user/jap/reset-progress'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: json.encode({'japId': japId}),
    );
    return _processResponse(response)['Data'] ?? {};
  }

  // POST /user/jap/youtube-audio-fetch
  static Future<Map<String, dynamic>> japYoutubeAudioFetch(
    String token, {
    required String youtubeUrl,
  }) async {
    final uri = Uri.parse('$baseUrl/user/jap/youtube-audio-fetch');
    final response = await http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({'youtubeUrl': youtubeUrl.trim()}),
        )
        .timeout(const Duration(seconds: 120));
    final res = _processResponse(response);
    return res['Data'] is Map ? Map<String, dynamic>.from(res['Data']) : {};
  }

  // POST /user/jap/youtube-audio-trim
  static Future<Map<String, dynamic>> japYoutubeAudioTrim(
    String token, {
    required String sourceKey,
    required double startSec,
    required double endSec,
    bool removeVocals = false,
    String name = '',
  }) async {
    final uri = Uri.parse('$baseUrl/user/jap/youtube-audio-trim');
    final response = await http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({
            'sourceKey': sourceKey,
            'startSec': startSec,
            'endSec': endSec,
            'removeVocals': removeVocals,
            'name': name,
          }),
        )
        .timeout(const Duration(seconds: 90));
    final res = _processResponse(response);
    return res['Data'] is Map ? Map<String, dynamic>.from(res['Data']) : {};
  }

  // POST /user/jap/upload-darshan-image (uploads 1 photo & immediately starts Gemini AI Live Darshan video in background!)
  static Future<Map<String, dynamic>> uploadCustomDarshanImage(
    String token, {
    required File imageFile,
    String deityName = '',
  }) async {
    final uri = Uri.parse('$baseUrl/user/jap/upload-darshan-image');
    final request = http.MultipartRequest('POST', uri);
    request.headers['Authorization'] = 'Bearer $token';
    request.fields['collectionType'] = 'admin';
    if (deityName.trim().isNotEmpty) {
      request.fields['deityName'] = deityName.trim();
    }
    request.files.add(await http.MultipartFile.fromPath('image', imageFile.path));
    final streamed = await request.send().timeout(const Duration(seconds: 45));
    final response = await http.Response.fromStream(streamed);
    final res = _processResponse(response);
    return res['Data'] is Map ? Map<String, dynamic>.from(res['Data']) : {};
  }

  // POST /user/jap/darshan-video-status
  static Future<Map<String, dynamic>> getCustomDarshanVideoStatus(
    String token, {
    required List<String> imageKeys,
  }) async {
    final uri = Uri.parse('$baseUrl/user/jap/darshan-video-status');
    final response = await http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({'imageKeys': imageKeys}),
        )
        .timeout(const Duration(seconds: 20));
    final res = _processResponse(response);
    return res['Data'] is Map ? Map<String, dynamic>.from(res['Data']) : {};
  }

  // POST /user/jap/create-custom
  static Future<Map<String, dynamic>> createCustomJap(
    String token, {
    required String name,
    String? displayName,
    required File coverImageFile,
    required File godImageFile,
    List<File> darshanImageFiles = const [],
    List<String> existingDarshanImages = const [],
    List<Map<String, dynamic>> existingDarshanImageVideos = const [],
    File? audioFile,
    List<File> voiceOptionFiles = const [],
    List<Map<String, dynamic>> voiceOptionMeta = const [],
    List<Map<String, dynamic>> existingVoiceOptions = const [],
    List<File> backgroundSongFiles = const [],
    List<String> backgroundSongNames = const [],
    List<Map<String, dynamic>> existingBackgroundSongs = const [],
    int targetCount = 108,
    String? particleShape,
    String? revealEffect,
    String? godCategory,
    String? shlokText,
    String? voiceText,
    String? backgroundMusic,
    bool voiceEnabled = true,
    bool musicEnabled = true,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/user/jap/create-custom');
      final request = http.MultipartRequest('POST', uri);

      request.headers['Authorization'] = 'Bearer $token';
      request.fields['name'] = name;
      request.fields['displayName'] =
          (displayName != null && displayName.trim().isNotEmpty) ? displayName.trim() : name;
      request.fields['fullName'] = name;
      request.fields['targetCount'] = targetCount.toString();
      request.fields['voiceEnabled'] = voiceEnabled.toString();
      request.fields['musicEnabled'] = musicEnabled.toString();
      if (backgroundMusic != null && backgroundMusic.isNotEmpty) {
        request.fields['backgroundMusic'] = backgroundMusic;
      }
      if (particleShape != null && particleShape.isNotEmpty) {
        request.fields['particleShape'] = particleShape;
      }
      if (revealEffect != null && revealEffect.isNotEmpty) {
        request.fields['revealEffect'] = revealEffect;
      }
      if (godCategory != null && godCategory.isNotEmpty) {
        request.fields['godCategory'] = godCategory;
      }
      if (shlokText != null && shlokText.isNotEmpty) {
        request.fields['shlokText'] = shlokText;
      }
      if (voiceText != null && voiceText.isNotEmpty) {
        request.fields['voiceText'] = voiceText;
      }
      if (existingDarshanImages.isNotEmpty) {
        request.fields['existingDarshanImages'] = jsonEncode(existingDarshanImages);
      }
      if (existingDarshanImageVideos.isNotEmpty) {
        request.fields['existingDarshanImageVideos'] = jsonEncode(existingDarshanImageVideos);
      }
      if (existingVoiceOptions.isNotEmpty) {
        request.fields['existingVoiceOptions'] = jsonEncode(existingVoiceOptions);
      }
      if (voiceOptionMeta.isNotEmpty) {
        request.fields['voiceOptionMeta'] = jsonEncode(voiceOptionMeta);
      }
      if (existingBackgroundSongs.isNotEmpty) {
        request.fields['existingBackgroundSongs'] = jsonEncode(existingBackgroundSongs);
      }
      if (backgroundSongNames.isNotEmpty) {
        request.fields['backgroundSongNames'] = jsonEncode(backgroundSongNames);
      }

      // Cover image
      if (coverImageFile.existsSync()) {
        request.files.add(await http.MultipartFile.fromPath('coverImage', coverImageFile.path));
      }

      // God image
      if (godImageFile.existsSync()) {
        request.files.add(await http.MultipartFile.fromPath('godImage', godImageFile.path));
      }

      // Multiple Darshan Images (up to 6)
      for (final f in darshanImageFiles.take(6)) {
        if (f.existsSync()) {
          request.files.add(await http.MultipartFile.fromPath('darshanImages', f.path));
        }
      }

      // Audio file
      if (audioFile != null && audioFile.existsSync()) {
        request.files.add(await http.MultipartFile.fromPath('audio', audioFile.path));
      }

      // Multiple Chant Voices
      for (final f in voiceOptionFiles.take(10)) {
        if (f.existsSync()) {
          request.files.add(await http.MultipartFile.fromPath('voiceOptionFiles', f.path));
        }
      }

      // Multiple Background Songs
      for (final f in backgroundSongFiles.take(10)) {
        if (f.existsSync()) {
          request.files.add(await http.MultipartFile.fromPath('backgroundSongs', f.path));
        }
      }

      _logApiCall('POST (Multipart)', uri, headers: request.headers);
      final streamedResponse = await request.send().timeout(const Duration(seconds: 60));
      final response = await http.Response.fromStream(streamedResponse);
      _logApiResponse('POST (Multipart)', uri, response);
      final res = _processResponse(response);
      return res['Data'] is Map ? Map<String, dynamic>.from(res['Data']) : {};
    } catch (e) {
      print('[API ERROR] createCustomJap | $e');
      rethrow;
    }
  }

  // GET /user/jap/my-custom-japs
  static Future<List<dynamic>> getMyCustomJaps(String token) async {
    try {
      final response = await _safeGet(
        Uri.parse('$baseUrl/user/jap/my-custom-japs'),
        headers: _authHeaders(token),
      );
      final processed = _processResponse(response);
      final data = processed['Data'];
      if (data is List) {
        return data;
      }
      return [];
    } catch (e) {
      print('[API ERROR] getMyCustomJaps | $e');
      return [];
    }
  }

  // POST /user/jap/start-session
  static Future<Map<String, dynamic>> startJapSession(String token, String japId, {String? sessionId}) async {
    final response = await _safePost(
      Uri.parse('$baseUrl/user/jap/start-session'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: json.encode({
        'japId': japId,
        if (sessionId != null) 'sessionId': sessionId,
      }),
    );
    return _processResponse(response)['Data'] ?? {};
  }

  // GET /user/jap/active-session/:id
  static Future<Map<String, dynamic>> getActiveJapSession(String token, String japId) async {
    final response = await _safeGet(
      Uri.parse('$baseUrl/user/jap/active-session/$japId'),
      headers: {
        'Authorization': 'Bearer $token',
      },
    );
    return _processResponse(response)['Data'] ?? {};
  }

  // POST /user/jap/complete-session
  static Future<Map<String, dynamic>> completeJapSession(String token, String japId) async {
    final response = await _safePost(
      Uri.parse('$baseUrl/user/jap/complete-session'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: json.encode({'japId': japId}),
    );
    return _processResponse(response)['Data'] ?? {};
  }

  // GET /user/darshan/list
  static Future<Map<String, dynamic>> getDarshansList({
    required String token,
    String? search,
    String? categoryId,
    String? state,
    String? city,
    int page = 1,
    int limit = 10,
  }) async {
    final queryParams = <String, String>{
      'page': page.toString(),
      'limit': limit.toString(),
    };
    if (search != null && search.trim().isNotEmpty) {
      queryParams['search'] = search.trim();
    }
    if (categoryId != null && categoryId.isNotEmpty && categoryId != 'All') {
      queryParams['categoryId'] = categoryId;
    }
    if (state != null && state.isNotEmpty && state != 'All') {
      queryParams['state'] = state;
    }
    if (city != null && city.isNotEmpty && city != 'All') {
      queryParams['city'] = city;
    }

    final uri = Uri.parse('$baseUrl/user/darshan/list').replace(queryParameters: queryParams);
    final response = await _safeGet(
      uri,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );
    return _processResponse(response)['Data'];
  }

  // GET /user/darshan/locations
  static Future<Map<String, dynamic>> getDarshanLocations(String token) async {
    final uri = Uri.parse('$baseUrl/user/darshan/locations');
    final response = await _safeGet(
      uri,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );
    return _processResponse(response)['Data'] ?? {};
  }

  // GET /user/darshan/details/:id
  static Future<Map<String, dynamic>> getDarshanDetails(String token, String id) async {
    final response = await _safeGet(
      Uri.parse('$baseUrl/user/darshan/details/$id'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );
    return _processResponse(response)['Data'];
  }

  // GET /user/darshan/categories
  static Future<List<dynamic>> getGodCategories(String token) async {
    final response = await http.get(
      Uri.parse('$baseUrl/user/darshan/categories'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );
    return _processResponse(response)['Data'];
  }

  // POST /user/darshan/favourite/toggle
  static Future<Map<String, dynamic>> toggleFavorite(String token, String darshanId) async {
    final response = await http.post(
      Uri.parse('$baseUrl/user/darshan/favourite/toggle'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: json.encode({'darshanId': darshanId}),
    );
    return _processResponse(response)['Data'];
  }

  // GET /user/darshan/favourites
  static Future<List<dynamic>> getFavorites(String token) async {
    final response = await http.get(
      Uri.parse('$baseUrl/user/darshan/favourites'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );
    return _processResponse(response)['Data'];
  }

  // GET /user/darshan/search/recent
  static Future<List<dynamic>> getRecentSearches(String token) async {
    final response = await http.get(
      Uri.parse('$baseUrl/user/darshan/search/recent'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );
    return _processResponse(response)['Data'];
  }

  // POST /user/darshan/search/save
  static Future<Map<String, dynamic>> saveSearchQuery(String token, String query) async {
    final response = await http.post(
      Uri.parse('$baseUrl/user/darshan/search/save'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: json.encode({'query': query}),
    );
    return _processResponse(response)['Data'];
  }

  // POST /user/darshan/search/clear
  static Future<Map<String, dynamic>> clearRecentSearches(String token) async {
    final response = await http.post(
      Uri.parse('$baseUrl/user/darshan/search/clear'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );
    return _processResponse(response)['Data'];
  }

  // GET /user/darshan/search/suggest
  static Future<List<dynamic>> getSearchSuggestions(String token, String query) async {
    final response = await http.get(
      Uri.parse('$baseUrl/user/darshan/search/suggest?q=$query'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );
    return _processResponse(response)['Data'];
  }

  // GET /user/live-darshan/status/:id
  static Future<Map<String, dynamic>> getLiveDarshanStatus(String token, String darshanId) async {
    final response = await http.get(
      Uri.parse('$baseUrl/user/live-darshan/status/$darshanId'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );
    return _processResponse(response)['Data'];
  }

  // GET /user/live-darshan/comments/:id
  static Future<Map<String, dynamic>> getLiveComments(String token, String darshanId, {int page = 1}) async {
    final response = await http.get(
      Uri.parse('$baseUrl/user/live-darshan/comments/$darshanId?page=$page&limit=20'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );
    return _processResponse(response)['Data'];
  }

  // POST /user/live-darshan/comment or /user/chat/live/comment
  static Future<Map<String, dynamic>> sendLiveComment(String token, String darshanId, String comment) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/live-darshan/comment'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: json.encode({
          'darshan_id': darshanId,
          'sessionId': darshanId,
          'comment': comment,
          'content': comment,
        }),
      );
      return _processResponse(response)['Data'] ?? {};
    } catch (e) {
      try {
        final response = await http.post(
          Uri.parse('$baseUrl/chat/live/comment'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: json.encode({
            'sessionId': darshanId,
            'darshan_id': darshanId,
            'content': comment,
            'comment': comment,
          }),
        );
        return _processResponse(response)['Data'] ?? {};
      } catch (err) {
        print('Error sending live comment via API: $err');
        return {};
      }
    }
  }

  // POST /user/live-darshan/details (joins stream and returns metadata)
  static Future<Map<String, dynamic>> getLiveDarshanDetails(String token, String darshanId) async {
    final response = await http.post(
      Uri.parse('$baseUrl/user/live-darshan/details'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: json.encode({'darshan_id': darshanId}),
    );
    return _processResponse(response)['Data'];
  }

  // POST /user/live-darshan/action (share trigger)
  static Future<Map<String, dynamic>> incrementShareCount(String token, String darshanId) async {
    final response = await http.post(
      Uri.parse('$baseUrl/user/live-darshan/action'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: json.encode({
        'darshan_id': darshanId,
        'type': 'share',
        'action': 'increment'
      }),
    );
    return _processResponse(response)['Data'];
  }

  // POST /user/live-darshan/join (Record unique user darshan view)
  static Future<Map<String, dynamic>> recordDarshanView(String token, String darshanId) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/user/live-darshan/join'),
        headers: {
          'Content-Type': 'application/json',
          if (token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
        body: json.encode({'darshan_id': darshanId}),
      );
      return _processResponse(response)['Data'] ?? {};
    } catch (e) {
      print('[ApiService] recordDarshanView error: $e');
      return {};
    }
  }

  // ==========================================
  // Bhajan Flow APIs (User)
  // ==========================================

  // GET /api/bhajan/home
  static Future<Map<String, dynamic>> getBhajanHome(String token) async {
    return _runBhajanApi('GET /api/bhajan/home', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/bhajan/home'),
        headers: _authHeaders(token),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // GET /api/god-category
  static Future<List<dynamic>> getBhajanGodCategories(String token) async {
    return _runBhajanApi('GET /api/god-category', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/god-category'),
        headers: _authHeaders(token),
      );
      return _processResponse(response)['Data'] ?? [];
    });
  }

  // GET /api/bhajan/category/:categoryId?page=&limit=
  static Future<Map<String, dynamic>> getBhajansByCategory(
    String token,
    String categoryId, {
    int page = 1,
    int limit = 10,
  }) async {
    return _runBhajanApi('GET /api/bhajan/category/:categoryId', () async {
      final uri = Uri.parse('$baseUrl/api/bhajan/category/$categoryId').replace(
        queryParameters: {
          'page': '$page',
          'limit': '$limit',
        },
      );
      final response = await _safeGet(uri, headers: _authHeaders(token));
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // GET /api/bhajan?page=&limit=&search=&categoryId=
  static Future<Map<String, dynamic>> getBhajanLibrary({
    required String token,
    int page = 1,
    int limit = 10,
    String search = '',
    String categoryId = '',
  }) async {
    return _runBhajanApi('GET /api/bhajan', () async {
      final uri = Uri.parse('$baseUrl/api/bhajan').replace(
        queryParameters: {
          'page': '$page',
          'limit': '$limit',
          'search': search,
          'categoryId': categoryId,
        },
      );
      final response = await _safeGet(uri, headers: _authHeaders(token));
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // GET /api/bhajan/:bhajanId
  static Future<Map<String, dynamic>> getBhajanDetails(String token, String bhajanId) async {
    return _runBhajanApi('GET /api/bhajan/:bhajanId', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/bhajan/$bhajanId'),
        headers: _authHeaders(token),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // GET /api/bhajan/stream/:bhajanId (fetches the actual streamable URL)
  static Future<String> fetchBhajanStreamUrl(String token, String bhajanId) async {
    return _runBhajanApi('GET /api/bhajan/stream/:bhajanId', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/bhajan/stream/$bhajanId'),
        headers: _authHeaders(token),
      );
      final data = _processResponse(response)['Data'];
      final streamUrl = data?['streamUrl'] as String?;
      if (streamUrl == null || streamUrl.isEmpty) {
        throw Exception('Stream URL not found in API response for bhajan $bhajanId.');
      }
      // The backend must return a direct, network-accessible URL.
      return resolveImageUrl(streamUrl);
    });
  }

  // POST /api/bhajan/:bhajanId/play
  static Future<Map<String, dynamic>> recordBhajanPlay(String bhajanId, {String token = ''}) async {
    return _runBhajanApi('POST /api/bhajan/:bhajanId/play', () async {
      final headers = <String, String>{
        'Content-Type': 'application/json',
        if (token.isNotEmpty) 'Authorization': 'Bearer $token',
      };
      final response = await _safePost(
        Uri.parse('$baseUrl/api/bhajan/$bhajanId/play'),
        headers: headers,
        body: jsonEncode({}),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // POST /api/bhajan/:bhajanId/like
  static Future<Map<String, dynamic>> likeBhajan(String token, String bhajanId) async {
    return _runBhajanApi('POST /api/bhajan/:bhajanId/like', () async {
      final response = await _safePost(
        Uri.parse('$baseUrl/api/bhajan/$bhajanId/like'),
        headers: _authHeaders(token),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // DELETE /api/bhajan/:bhajanId/like
  static Future<Map<String, dynamic>> unlikeBhajan(String token, String bhajanId) async {
    return _runBhajanApi('DELETE /api/bhajan/:bhajanId/like', () async {
      final response = await _safeDelete(
        Uri.parse('$baseUrl/api/bhajan/$bhajanId/like'),
        headers: _authHeaders(token),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // POST /api/bhajan/:bhajanId/favourite
  static Future<Map<String, dynamic>> addFavouriteBhajan(String token, String bhajanId) async {
    return _runBhajanApi('POST /api/bhajan/:bhajanId/favourite', () async {
      final response = await _safePost(
        Uri.parse('$baseUrl/api/bhajan/$bhajanId/favourite'),
        headers: _authHeaders(token),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // DELETE /api/bhajan/:bhajanId/favourite
  static Future<Map<String, dynamic>> removeFavouriteBhajan(String token, String bhajanId) async {
    return _runBhajanApi('DELETE /api/bhajan/:bhajanId/favourite', () async {
      final response = await _safeDelete(
        Uri.parse('$baseUrl/api/bhajan/$bhajanId/favourite'),
        headers: _authHeaders(token),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // GET /api/bhajan/favourites
  static Future<List<dynamic>> getFavouriteBhajans(String token) async {
    return _runBhajanApi('GET /api/bhajan/favourites', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/bhajan/favourites'),
        headers: _authHeaders(token),
      );
      return _processResponse(response)['Data'] ?? [];
    });
  }

  // POST /api/bhajan/:bhajanId/download
  static Future<Map<String, dynamic>> downloadBhajan(String token, String bhajanId) async {
    return _runBhajanApi('POST /api/bhajan/:bhajanId/download', () async {
      final response = await _safePost(
        Uri.parse('$baseUrl/api/bhajan/$bhajanId/download'),
        headers: _authHeaders(token),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // GET /api/bhajan/downloads
  static Future<List<dynamic>> getDownloadedBhajans(String token) async {
    return _runBhajanApi('GET /api/bhajan/downloads', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/bhajan/downloads'),
        headers: _authHeaders(token),
      );
      return _processResponse(response)['Data'] ?? [];
    });
  }

  // POST /api/bhajan/:bhajanId/share
  static Future<Map<String, dynamic>> shareBhajan(String token, String bhajanId) async {
    return _runBhajanApi('POST /api/bhajan/:bhajanId/share', () async {
      final response = await _safePost(
        Uri.parse('$baseUrl/api/bhajan/$bhajanId/share'),
        headers: _authHeaders(token),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // GET /api/bhajan/search?search=&page=&limit=
  static Future<Map<String, dynamic>> searchBhajans({
    required String token,
    required String search,
    int page = 1,
    int limit = 10,
  }) async {
    return _runBhajanApi('GET /api/bhajan/search', () async {
      final uri = Uri.parse('$baseUrl/api/bhajan/search').replace(
        queryParameters: {
          'search': search,
          'page': '$page',
          'limit': '$limit',
        },
      );
      final response = await _safeGet(uri, headers: _authHeaders(token));
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // POST /api/bhajan/history
  static Future<Map<String, dynamic>> saveBhajanHistory(
    String token,
    String bhajanId,
    int lastPosition,
  ) async {
    return _runBhajanApi('POST /api/bhajan/history', () async {
      final response = await _safePost(
        Uri.parse('$baseUrl/api/bhajan/history'),
        headers: _jsonHeaders(token: token),
        body: jsonEncode({
          'bhajanId': bhajanId,
          'lastPosition': lastPosition,
        }),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // GET /api/bhajan/history
  static Future<List<dynamic>> getBhajanHistory(String token) async {
    return _runBhajanApi('GET /api/bhajan/history', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/bhajan/history'),
        headers: _authHeaders(token),
      );
      return _processResponse(response)['Data'] ?? [];
    });
  }

  // GET /api/bhajan/continue-listening
  static Future<Map<String, dynamic>> getContinueListeningBhajan(String token) async {
    return _runBhajanApi('GET /api/bhajan/continue-listening', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/bhajan/continue-listening'),
        headers: _authHeaders(token),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // ==========================================
  // Bhajan Flow APIs (Admin)
  // ==========================================

  // GET /api/admin/bhajan?page=&limit=&search=&status=&popular=&categoryId=
  static Future<Map<String, dynamic>> adminGetBhajanList(
    String adminToken, {
    int page = 1,
    int limit = 10,
    String search = '',
    String status = '',
    String popular = '',
    String categoryId = '',
  }) async {
    return _runBhajanApi('GET /api/admin/bhajan', () async {
      final uri = Uri.parse('$baseUrl/api/admin/bhajan').replace(
        queryParameters: {
          'page': '$page',
          'limit': '$limit',
          'search': search,
          'status': status,
          'popular': popular,
          'categoryId': categoryId,
        },
      );
      final response = await _safeGet(uri, headers: _authHeaders(adminToken));
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // POST /api/admin/bhajan
  static Future<Map<String, dynamic>> adminAddBhajan(
    String adminToken,
    Map<String, dynamic> payload,
  ) async {
    return _runBhajanApi('POST /api/admin/bhajan', () async {
      final response = await _safePost(
        Uri.parse('$baseUrl/api/admin/bhajan'),
        headers: _jsonHeaders(token: adminToken),
        body: jsonEncode(payload),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // GET /api/admin/bhajan/edit/:bhajanId
  static Future<Map<String, dynamic>> adminGetBhajanEditData(String adminToken, String bhajanId) async {
    return _runBhajanApi('GET /api/admin/bhajan/edit/:bhajanId', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/admin/bhajan/edit/$bhajanId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // PUT /api/admin/bhajan/edit/:bhajanId
  static Future<Map<String, dynamic>> adminUpdateBhajan(
    String adminToken,
    String bhajanId,
    Map<String, dynamic> payload,
  ) async {
    return _runBhajanApi('PUT /api/admin/bhajan/edit/:bhajanId', () async {
      final response = await _safePut(
        Uri.parse('$baseUrl/api/admin/bhajan/edit/$bhajanId'),
        headers: _jsonHeaders(token: adminToken),
        body: jsonEncode(payload),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // GET /api/admin/bhajan/:bhajanId
  static Future<Map<String, dynamic>> adminGetBhajanDetails(String adminToken, String bhajanId) async {
    return _runBhajanApi('GET /api/admin/bhajan/:bhajanId', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/admin/bhajan/$bhajanId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // POST /api/admin/bhajan/upload-cover
  static Future<Map<String, dynamic>> adminUploadBhajanCover(String adminToken, File file) async {
    return _runBhajanApi('POST /api/admin/bhajan/upload-cover', () async {
      final request = http.MultipartRequest('POST', Uri.parse('$baseUrl/api/admin/bhajan/upload-cover'))
        ..headers.addAll(_authHeaders(adminToken))
        ..files.add(await http.MultipartFile.fromPath('file', file.path));

      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // POST /api/admin/bhajan/upload-audio
  static Future<Map<String, dynamic>> adminUploadBhajanAudio(String adminToken, File file) async {
    return _runBhajanApi('POST /api/admin/bhajan/upload-audio', () async {
      final request = http.MultipartRequest('POST', Uri.parse('$baseUrl/api/admin/bhajan/upload-audio'))
        ..headers.addAll(_authHeaders(adminToken))
        ..files.add(await http.MultipartFile.fromPath('file', file.path));

      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // POST /api/admin/bhajan/detect-duration
  static Future<Map<String, dynamic>> adminDetectBhajanDuration(
    String adminToken, {
    required String audioUrl,
    int? duration,
  }) async {
    return _runBhajanApi('POST /api/admin/bhajan/detect-duration', () async {
      final payload = <String, dynamic>{'audioUrl': audioUrl};
      if (duration != null) {
        payload['duration'] = duration;
      }

      final response = await _safePost(
        Uri.parse('$baseUrl/api/admin/bhajan/detect-duration'),
        headers: _jsonHeaders(token: adminToken),
        body: jsonEncode(payload),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // GET /api/admin/bhajan/dashboard
  static Future<Map<String, dynamic>> adminGetBhajanDashboard(String adminToken) async {
    return _runBhajanApi('GET /api/admin/bhajan/dashboard', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/admin/bhajan/dashboard'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // PATCH /api/admin/bhajan/status/:bhajanId
  static Future<Map<String, dynamic>> adminToggleBhajanStatus(String adminToken, String bhajanId) async {
    return _runBhajanApi('PATCH /api/admin/bhajan/status/:bhajanId', () async {
      final response = await _safePatch(
        Uri.parse('$baseUrl/api/admin/bhajan/status/$bhajanId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // PATCH /api/admin/bhajan/popular/:bhajanId
  static Future<Map<String, dynamic>> adminToggleBhajanPopular(String adminToken, String bhajanId) async {
    return _runBhajanApi('PATCH /api/admin/bhajan/popular/:bhajanId', () async {
      final response = await _safePatch(
        Uri.parse('$baseUrl/api/admin/bhajan/popular/$bhajanId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // DELETE /api/admin/bhajan/:bhajanId
  static Future<Map<String, dynamic>> adminDeleteBhajan(String adminToken, String bhajanId) async {
    return _runBhajanApi('DELETE /api/admin/bhajan/:bhajanId', () async {
      final response = await _safeDelete(
        Uri.parse('$baseUrl/api/admin/bhajan/$bhajanId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // ==========================================
  // Granth Flow APIs (User)
  // ==========================================

  // GET /api/home
  static Future<Map<String, dynamic>> getGranthHomeData({String? token}) async {
    return _runGranthApi('GET /api/home', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/home'),
        headers: _optionalAuthHeaders(token),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // GET /api/home/featured-granths
  static Future<Map<String, dynamic>> getFeaturedGranths({int page = 1, int limit = 10}) async {
    return _runGranthApi('GET /api/home/featured-granths', () async {
      final uri = Uri.parse('$baseUrl/api/home/featured-granths').replace(
        queryParameters: {'page': '$page', 'limit': '$limit'},
      );
      final response = await _safeGet(uri);
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // GET /api/home/popular-granths
  static Future<Map<String, dynamic>> getPopularGranths({int page = 1, int limit = 10}) async {
    return _runGranthApi('GET /api/home/popular-granths', () async {
      final uri = Uri.parse('$baseUrl/api/home/popular-granths').replace(
        queryParameters: {'page': '$page', 'limit': '$limit'},
      );
      final response = await _safeGet(uri);
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // GET /api/home/latest-granths
  static Future<Map<String, dynamic>> getLatestGranths({int page = 1, int limit = 10}) async {
    return _runGranthApi('GET /api/home/latest-granths', () async {
      final uri = Uri.parse('$baseUrl/api/home/latest-granths').replace(
        queryParameters: {'page': '$page', 'limit': '$limit'},
      );
      final response = await _safeGet(uri);
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // GET /api/granth-category
  static Future<List<dynamic>> getGranthCategories({String? token}) async {
    return _runGranthApi('GET /api/granth-category', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/granth-category'),
        headers: _optionalAuthHeaders(token), // Pass token if available
      );
      final data = _processResponse(response)['Data'];
      return data is List ? data : [];
    });
  }

  // GET /api/granth-category/:categoryId/granths
  static Future<Map<String, dynamic>> getGranthsByCategory(
    String categoryId, {
    String? token, // Add optional token parameter
    int page = 1,
    int limit = 10,
  }) async {
    return _runGranthApi('GET /api/granth-category/:categoryId/granths', () async {
      final uri = Uri.parse('$baseUrl/api/granth-category/$categoryId/granths').replace(
        queryParameters: {'page': '$page', 'limit': '$limit'},
      );
      final response = await _safeGet(uri, headers: _optionalAuthHeaders(token)); // Pass token
      final data = _processResponse(response)['Data'];
      return data is Map<String, dynamic> ? data : {'docs': []};
    });
  }

  // GET /api/granth
  static Future<Map<String, dynamic>> getGranthLibraryData({
    int page = 1,
    int limit = 10,
    String search = '',
    String categoryId = '',
    String language = '',
    String popular = '',
    String sortBy = '',
    String sortOrder = '',
  }) async {
    return _runGranthApi('GET /api/granth', () async {
      final params = <String, String>{'page': '$page', 'limit': '$limit'};
      if (search.trim().isNotEmpty) params['search'] = search.trim();
      if (categoryId.trim().isNotEmpty) params['categoryId'] = categoryId.trim();
      if (language.trim().isNotEmpty) params['language'] = language.trim();
      if (popular.trim().isNotEmpty) params['popular'] = popular.trim();
      if (sortBy.trim().isNotEmpty) params['sortBy'] = sortBy.trim();
      if (sortOrder.trim().isNotEmpty) params['sortOrder'] = sortOrder.trim();

      final uri = Uri.parse('$baseUrl/api/granth').replace(queryParameters: params);
      final response = await _safeGet(uri);
      final data = _processResponse(response)['Data'];
      return data is Map<String, dynamic> ? data : {'docs': []};
    });
  }

  // GET /api/granth/:granthId
  static Future<Map<String, dynamic>> getGranthDetails(String granthId) async {
    return _runGranthApi('GET /api/granth/:granthId', () async {
      final response = await _safeGet(Uri.parse('$baseUrl/api/granth/$granthId'));
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // GET /api/granth/:granthId/chapters
  static Future<List<dynamic>> getChaptersByGranth(String granthId) async {
    return _runGranthApi('GET /api/granth/:granthId/chapters', () async {
      final response = await _safeGet(Uri.parse('$baseUrl/api/granth/$granthId/chapters'));
      final data = _processResponse(response)['Data'];
      return data is List ? data : [];
    });
  }

  // GET /api/chapter/:chapterId
  static Future<Map<String, dynamic>> getChapterDetails(String chapterId) async {
    return _runGranthApi('GET /api/chapter/:chapterId', () async {
      final response = await _safeGet(Uri.parse('$baseUrl/api/chapter/$chapterId'));
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // GET /api/chapter/:chapterId/pages
  static Future<List<dynamic>> getPagesByChapter(String chapterId) async {
    return _runGranthApi('GET /api/chapter/:chapterId/pages', () async {
      final response = await _safeGet(Uri.parse('$baseUrl/api/chapter/$chapterId/pages'));
      return _processResponse(response)['Data'] ?? [];
    });
  }

  // GET /api/page/:pageId
  static Future<Map<String, dynamic>> getPageDetails(String pageId) async {
    return _runGranthApi('GET /api/page/:pageId', () async {
      final response = await _safeGet(Uri.parse('$baseUrl/api/page/$pageId'));
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // GET /api/page/:pageId/shlokas
  static Future<List<dynamic>> getShlokasByPage(String pageId) async {
    return _runGranthApi('GET /api/page/:pageId/shlokas', () async {
      final response = await _safeGet(Uri.parse('$baseUrl/api/page/$pageId/shlokas'));
      return _processResponse(response)['Data'] ?? [];
    });
  }

  // GET /api/shloka/:shlokaId
  static Future<Map<String, dynamic>> getShlokaDetails(String shlokaId) async {
    return _runGranthApi('GET /api/shloka/:shlokaId', () async {
      final response = await _safeGet(Uri.parse('$baseUrl/api/shloka/$shlokaId'));
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // GET /api/audio/chapter/:chapterId
  static Future<List<dynamic>> getAudioByChapter(String chapterId) async {
    return _runGranthApi('GET /api/audio/chapter/:chapterId', () async {
      final response = await _safeGet(Uri.parse('$baseUrl/api/audio/chapter/$chapterId'));
      return _processResponse(response)['Data'] ?? [];
    });
  }

  // GET /api/audio/:audioId
  static Future<Map<String, dynamic>> getAudioDetails(String audioId) async {
    return _runGranthApi('GET /api/audio/:audioId', () async {
      final response = await _safeGet(Uri.parse('$baseUrl/api/audio/$audioId'));
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // GET /api/search
  static Future<Map<String, dynamic>> searchGranthGlobal({
    required String search,
    int page = 1,
    int limit = 10,
  }) async {
    return _runGranthApi('GET /api/search', () async {
      final uri = Uri.parse('$baseUrl/api/search').replace(
        queryParameters: {'search': search, 'page': '$page', 'limit': '$limit'},
      );
      final response = await _safeGet(uri);
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // GET /api/popular-searches
  static Future<List<dynamic>> getPopularGranthSearches() async {
    return _runGranthApi('GET /api/popular-searches', () async {
      final response = await _safeGet(Uri.parse('$baseUrl/api/popular-searches'));
      return _processResponse(response)['Data'] ?? [];
    });
  }

  // GET /api/recommended-granths
  static Future<List<dynamic>> getRecommendedGranths({String? token}) async {
    return _runGranthApi('GET /api/recommended-granths', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/recommended-granths'),
        headers: _optionalAuthHeaders(token),
      );
      return _processResponse(response)['Data'] ?? [];
    });
  }

  // POST /api/recent-search
  static Future<Map<String, dynamic>> saveGranthRecentSearch(String token, String keyword) async {
    return _runGranthApi('POST /api/recent-search', () async {
      final response = await _safePost(
        Uri.parse('$baseUrl/api/recent-search'),
        headers: _jsonHeaders(token: token),
        body: jsonEncode({'keyword': keyword}),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // GET /api/recent-search
  static Future<List<dynamic>> getGranthRecentSearches(String token) async {
    return _runGranthApi('GET /api/recent-search', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/recent-search'),
        headers: _authHeaders(token),
      );
      return _processResponse(response)['Data'] ?? [];
    });
  }

  // DELETE /api/recent-search/:id
  static Future<Map<String, dynamic>> deleteGranthRecentSearch(String token, String id) async {
    return _runGranthApi('DELETE /api/recent-search/:id', () async {
      final response = await _safeDelete(
        Uri.parse('$baseUrl/api/recent-search/$id'),
        headers: _authHeaders(token),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // POST /api/reading-history
  static Future<Map<String, dynamic>> saveGranthReadingHistory(
    String token, {
    required String granthId,
    required String chapterId,
    required String pageId,
  }) async {
    return _runGranthApi('POST /api/reading-history', () async {
      final response = await _safePost(
        Uri.parse('$baseUrl/api/reading-history'),
        headers: _jsonHeaders(token: token),
        body: jsonEncode({
          'granthId': granthId,
          'chapterId': chapterId,
          'pageId': pageId,
        }),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // GET /api/continue-reading
  static Future<Map<String, dynamic>> getGranthContinueReading(String token) async {
    return _runGranthApi('GET /api/continue-reading', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/continue-reading'),
        headers: _authHeaders(token),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // ==========================================
  // Granth Flow APIs (Admin)
  // ==========================================

  // Granth Category (Admin)
  static Future<List<dynamic>> adminGetGranthCategoryDropdown(String adminToken) async {
    return _runGranthApi('GET /api/admin/granth-category/dropdown', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/admin/granth-category/dropdown'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? [];
    });
  }

  static Future<Map<String, dynamic>> adminGetGranthCategories(
    String adminToken, {
    int page = 1,
    int limit = 10,
    String search = '',
    String status = '',
    String sortBy = '',
    String sortOrder = '',
  }) async {
    return _runGranthApi('GET /api/admin/granth-category', () async {
      final params = <String, String>{'page': '$page', 'limit': '$limit'};
      if (search.trim().isNotEmpty) params['search'] = search.trim();
      if (status.trim().isNotEmpty) params['status'] = status.trim();
      if (sortBy.trim().isNotEmpty) params['sortBy'] = sortBy.trim();
      if (sortOrder.trim().isNotEmpty) params['sortOrder'] = sortOrder.trim();

      final uri = Uri.parse('$baseUrl/api/admin/granth-category').replace(queryParameters: params);
      final response = await _safeGet(uri, headers: _authHeaders(adminToken));
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminCreateGranthCategory(
    String adminToken,
    Map<String, dynamic> payload,
  ) async {
    return _runGranthApi('POST /api/admin/granth-category', () async {
      final response = await _safePost(
        Uri.parse('$baseUrl/api/admin/granth-category'),
        headers: _jsonHeaders(token: adminToken),
        body: jsonEncode(payload),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminUpdateGranthCategory(
    String adminToken,
    String categoryId,
    Map<String, dynamic> payload,
  ) async {
    return _runGranthApi('PUT /api/admin/granth-category/:id', () async {
      final response = await _safePut(
        Uri.parse('$baseUrl/api/admin/granth-category/$categoryId'),
        headers: _jsonHeaders(token: adminToken),
        body: jsonEncode(payload),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminDeleteGranthCategory(String adminToken, String categoryId) async {
    return _runGranthApi('DELETE /api/admin/granth-category/:id', () async {
      final response = await _safeDelete(
        Uri.parse('$baseUrl/api/admin/granth-category/$categoryId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminToggleGranthCategoryStatus(String adminToken, String categoryId) async {
    return _runGranthApi('PATCH /api/admin/granth-category/status/:id', () async {
      final response = await _safePatch(
        Uri.parse('$baseUrl/api/admin/granth-category/status/$categoryId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // Granth (Admin)
  static Future<List<dynamic>> adminGetGranthDropdown(String adminToken) async {
    return _runGranthApi('GET /api/admin/granth/dropdown', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/admin/granth/dropdown'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? [];
    });
  }

  static Future<Map<String, dynamic>> adminGetGranthStatistics(String adminToken) async {
    return _runGranthApi('GET /api/admin/granth/statistics', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/admin/granth/statistics'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminUploadGranthCover(String adminToken, File file) async {
    return _runGranthApi('POST /api/admin/granth/upload-cover', () async {
      final request = http.MultipartRequest('POST', Uri.parse('$baseUrl/api/admin/granth/upload-cover'))
        ..headers.addAll(_authHeaders(adminToken))
        ..files.add(await http.MultipartFile.fromPath('file', file.path));

      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminDeleteGranthCover(String adminToken, String coverId) async {
    return _runGranthApi('DELETE /api/admin/granth/upload-cover/:id', () async {
      final response = await _safeDelete(
        Uri.parse('$baseUrl/api/admin/granth/upload-cover/$coverId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminGetGranthList(
    String adminToken, {
    int page = 1,
    int limit = 10,
    String search = '',
    String categoryId = '',
    String status = '',
    String popular = '',
    String sortBy = '',
    String sortOrder = '',
  }) async {
    return _runGranthApi('GET /api/admin/granth', () async {
      final params = <String, String>{'page': '$page', 'limit': '$limit'};
      if (search.trim().isNotEmpty) params['search'] = search.trim();
      if (categoryId.trim().isNotEmpty) params['categoryId'] = categoryId.trim();
      if (status.trim().isNotEmpty) params['status'] = status.trim();
      if (popular.trim().isNotEmpty) params['popular'] = popular.trim();
      if (sortBy.trim().isNotEmpty) params['sortBy'] = sortBy.trim();
      if (sortOrder.trim().isNotEmpty) params['sortOrder'] = sortOrder.trim();

      final uri = Uri.parse('$baseUrl/api/admin/granth').replace(queryParameters: params);
      final response = await _safeGet(uri, headers: _authHeaders(adminToken));
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminGetGranthById(String adminToken, String granthId) async {
    return _runGranthApi('GET /api/admin/granth/:id', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/admin/granth/$granthId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminCreateGranth(
    String adminToken,
    Map<String, dynamic> payload,
  ) async {
    return _runGranthApi('POST /api/admin/granth', () async {
      final response = await _safePost(
        Uri.parse('$baseUrl/api/admin/granth'),
        headers: _jsonHeaders(token: adminToken),
        body: jsonEncode(payload),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminUpdateGranth(
    String adminToken,
    String granthId,
    Map<String, dynamic> payload,
  ) async {
    return _runGranthApi('PUT /api/admin/granth/:id', () async {
      final response = await _safePut(
        Uri.parse('$baseUrl/api/admin/granth/$granthId'),
        headers: _jsonHeaders(token: adminToken),
        body: jsonEncode(payload),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminDeleteGranth(String adminToken, String granthId) async {
    return _runGranthApi('DELETE /api/admin/granth/:id', () async {
      final response = await _safeDelete(
        Uri.parse('$baseUrl/api/admin/granth/$granthId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminToggleGranthStatus(String adminToken, String granthId) async {
    return _runGranthApi('PATCH /api/admin/granth/status/:id', () async {
      final response = await _safePatch(
        Uri.parse('$baseUrl/api/admin/granth/status/$granthId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminToggleGranthPopular(String adminToken, String granthId) async {
    return _runGranthApi('PATCH /api/admin/granth/popular/:id', () async {
      final response = await _safePatch(
        Uri.parse('$baseUrl/api/admin/granth/popular/$granthId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // Chapter (Admin)
  static Future<List<dynamic>> adminGetChapterByGranth(String adminToken, String granthId) async {
    return _runGranthApi('GET /api/admin/chapter/by-granth/:granthId', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/admin/chapter/by-granth/$granthId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? [];
    });
  }

  static Future<List<dynamic>> adminGetChapterDropdown(String adminToken, {String? granthId}) async {
    return _runGranthApi('GET /api/admin/chapter/dropdown', () async {
      final path = granthId != null && granthId.trim().isNotEmpty
          ? '$baseUrl/api/admin/chapter/dropdown/${granthId.trim()}'
          : '$baseUrl/api/admin/chapter/dropdown';
      final response = await _safeGet(Uri.parse(path), headers: _authHeaders(adminToken));
      return _processResponse(response)['Data'] ?? [];
    });
  }

  static Future<Map<String, dynamic>> adminGetChapterList(
    String adminToken, {
    int page = 1,
    int limit = 10,
    String search = '',
    String granthId = '',
    String status = '',
    String sortBy = '',
    String sortOrder = '',
  }) async {
    return _runGranthApi('GET /api/admin/chapter', () async {
      final params = <String, String>{'page': '$page', 'limit': '$limit'};
      if (search.trim().isNotEmpty) params['search'] = search.trim();
      if (granthId.trim().isNotEmpty) params['granthId'] = granthId.trim();
      if (status.trim().isNotEmpty) params['status'] = status.trim();
      if (sortBy.trim().isNotEmpty) params['sortBy'] = sortBy.trim();
      if (sortOrder.trim().isNotEmpty) params['sortOrder'] = sortOrder.trim();

      final uri = Uri.parse('$baseUrl/api/admin/chapter').replace(queryParameters: params);
      final response = await _safeGet(uri, headers: _authHeaders(adminToken));
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminGetChapterById(String adminToken, String chapterId) async {
    return _runGranthApi('GET /api/admin/chapter/:id', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/admin/chapter/$chapterId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminCreateChapter(
    String adminToken,
    Map<String, dynamic> payload,
  ) async {
    return _runGranthApi('POST /api/admin/chapter', () async {
      final response = await _safePost(
        Uri.parse('$baseUrl/api/admin/chapter'),
        headers: _jsonHeaders(token: adminToken),
        body: jsonEncode(payload),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminUpdateChapter(
    String adminToken,
    String chapterId,
    Map<String, dynamic> payload,
  ) async {
    return _runGranthApi('PUT /api/admin/chapter/:id', () async {
      final response = await _safePut(
        Uri.parse('$baseUrl/api/admin/chapter/$chapterId'),
        headers: _jsonHeaders(token: adminToken),
        body: jsonEncode(payload),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminDeleteChapter(String adminToken, String chapterId) async {
    return _runGranthApi('DELETE /api/admin/chapter/:id', () async {
      final response = await _safeDelete(
        Uri.parse('$baseUrl/api/admin/chapter/$chapterId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminToggleChapterStatus(String adminToken, String chapterId) async {
    return _runGranthApi('PATCH /api/admin/chapter/status/:id', () async {
      final response = await _safePatch(
        Uri.parse('$baseUrl/api/admin/chapter/status/$chapterId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // Page (Admin)
  static Future<List<dynamic>> adminGetPagesByChapter(String adminToken, String chapterId) async {
    return _runGranthApi('GET /api/admin/page/by-chapter/:chapterId', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/admin/page/by-chapter/$chapterId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? [];
    });
  }

  static Future<Map<String, dynamic>> adminReorderPages(
    String adminToken,
    Map<String, dynamic> payload,
  ) async {
    return _runGranthApi('PATCH /api/admin/page/reorder', () async {
      final response = await _safePatch(
        Uri.parse('$baseUrl/api/admin/page/reorder'),
        headers: _jsonHeaders(token: adminToken),
        body: jsonEncode(payload),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminGetPagePreview(String adminToken, String pageId) async {
    return _runGranthApi('GET /api/admin/page/preview/:id', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/admin/page/preview/$pageId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminGetPageList(
    String adminToken, {
    int page = 1,
    int limit = 10,
    String search = '',
    String chapterId = '',
    String sortBy = '',
    String sortOrder = '',
  }) async {
    return _runGranthApi('GET /api/admin/page', () async {
      final params = <String, String>{'page': '$page', 'limit': '$limit'};
      if (search.trim().isNotEmpty) params['search'] = search.trim();
      if (chapterId.trim().isNotEmpty) params['chapterId'] = chapterId.trim();
      if (sortBy.trim().isNotEmpty) params['sortBy'] = sortBy.trim();
      if (sortOrder.trim().isNotEmpty) params['sortOrder'] = sortOrder.trim();

      final uri = Uri.parse('$baseUrl/api/admin/page').replace(queryParameters: params);
      final response = await _safeGet(uri, headers: _authHeaders(adminToken));
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminGetPageById(String adminToken, String pageId) async {
    return _runGranthApi('GET /api/admin/page/:id', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/admin/page/$pageId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminCreatePage(
    String adminToken,
    Map<String, dynamic> payload,
  ) async {
    return _runGranthApi('POST /api/admin/page', () async {
      final response = await _safePost(
        Uri.parse('$baseUrl/api/admin/page'),
        headers: _jsonHeaders(token: adminToken),
        body: jsonEncode(payload),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminUpdatePage(
    String adminToken,
    String pageId,
    Map<String, dynamic> payload,
  ) async {
    return _runGranthApi('PUT /api/admin/page/:id', () async {
      final response = await _safePut(
        Uri.parse('$baseUrl/api/admin/page/$pageId'),
        headers: _jsonHeaders(token: adminToken),
        body: jsonEncode(payload),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminDeletePage(String adminToken, String pageId) async {
    return _runGranthApi('DELETE /api/admin/page/:id', () async {
      final response = await _safeDelete(
        Uri.parse('$baseUrl/api/admin/page/$pageId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // Shloka (Admin)
  static Future<List<dynamic>> adminGetShlokasByPage(String adminToken, String pageId) async {
    return _runGranthApi('GET /api/admin/shloka/by-page/:pageId', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/admin/shloka/by-page/$pageId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? [];
    });
  }

  static Future<Map<String, dynamic>> adminReorderShlokas(
    String adminToken,
    Map<String, dynamic> payload,
  ) async {
    return _runGranthApi('PATCH /api/admin/shloka/reorder', () async {
      final response = await _safePatch(
        Uri.parse('$baseUrl/api/admin/shloka/reorder'),
        headers: _jsonHeaders(token: adminToken),
        body: jsonEncode(payload),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminUploadShlokaImage(String adminToken, File file) async {
    return _runGranthApi('POST /api/admin/shloka/upload-image', () async {
      final request = http.MultipartRequest('POST', Uri.parse('$baseUrl/api/admin/shloka/upload-image'))
        ..headers.addAll(_authHeaders(adminToken))
        ..files.add(await http.MultipartFile.fromPath('file', file.path));

      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminUploadShlokaAudio(String adminToken, File file) async {
    return _runGranthApi('POST /api/admin/shloka/upload-audio', () async {
      final request = http.MultipartRequest('POST', Uri.parse('$baseUrl/api/admin/shloka/upload-audio'))
        ..headers.addAll(_authHeaders(adminToken))
        ..files.add(await http.MultipartFile.fromPath('file', file.path));

      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminGetShlokaList(
    String adminToken, {
    int page = 1,
    int limit = 10,
    String search = '',
    String pageId = '',
    String status = '',
    String sortBy = '',
    String sortOrder = '',
  }) async {
    return _runGranthApi('GET /api/admin/shloka', () async {
      final params = <String, String>{'page': '$page', 'limit': '$limit'};
      if (search.trim().isNotEmpty) params['search'] = search.trim();
      if (pageId.trim().isNotEmpty) params['pageId'] = pageId.trim();
      if (status.trim().isNotEmpty) params['status'] = status.trim();
      if (sortBy.trim().isNotEmpty) params['sortBy'] = sortBy.trim();
      if (sortOrder.trim().isNotEmpty) params['sortOrder'] = sortOrder.trim();

      final uri = Uri.parse('$baseUrl/api/admin/shloka').replace(queryParameters: params);
      final response = await _safeGet(uri, headers: _authHeaders(adminToken));
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminGetShlokaById(String adminToken, String shlokaId) async {
    return _runGranthApi('GET /api/admin/shloka/:id', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/admin/shloka/$shlokaId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminCreateShloka(
    String adminToken,
    Map<String, dynamic> payload,
  ) async {
    return _runGranthApi('POST /api/admin/shloka', () async {
      final response = await _safePost(
        Uri.parse('$baseUrl/api/admin/shloka'),
        headers: _jsonHeaders(token: adminToken),
        body: jsonEncode(payload),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminUpdateShloka(
    String adminToken,
    String shlokaId,
    Map<String, dynamic> payload,
  ) async {
    return _runGranthApi('PUT /api/admin/shloka/:id', () async {
      final response = await _safePut(
        Uri.parse('$baseUrl/api/admin/shloka/$shlokaId'),
        headers: _jsonHeaders(token: adminToken),
        body: jsonEncode(payload),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminDeleteShloka(String adminToken, String shlokaId) async {
    return _runGranthApi('DELETE /api/admin/shloka/:id', () async {
      final response = await _safeDelete(
        Uri.parse('$baseUrl/api/admin/shloka/$shlokaId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminToggleShlokaStatus(String adminToken, String shlokaId) async {
    return _runGranthApi('PATCH /api/admin/shloka/status/:id', () async {
      final response = await _safePatch(
        Uri.parse('$baseUrl/api/admin/shloka/status/$shlokaId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // Audio (Admin)
  static Future<Map<String, dynamic>> adminPreviewAudio(String adminToken, String audioId) async {
    return _runGranthApi('GET /api/admin/audio/preview/:id', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/admin/audio/preview/$audioId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminGetAudioList(
    String adminToken, {
    int page = 1,
    int limit = 10,
    String search = '',
    String chapterId = '',
    String language = '',
    String status = '',
    String sortBy = '',
    String sortOrder = '',
  }) async {
    return _runGranthApi('GET /api/admin/audio', () async {
      final params = <String, String>{'page': '$page', 'limit': '$limit'};
      if (search.trim().isNotEmpty) params['search'] = search.trim();
      if (chapterId.trim().isNotEmpty) params['chapterId'] = chapterId.trim();
      if (language.trim().isNotEmpty) params['language'] = language.trim();
      if (status.trim().isNotEmpty) params['status'] = status.trim();
      if (sortBy.trim().isNotEmpty) params['sortBy'] = sortBy.trim();
      if (sortOrder.trim().isNotEmpty) params['sortOrder'] = sortOrder.trim();

      final uri = Uri.parse('$baseUrl/api/admin/audio').replace(queryParameters: params);
      final response = await _safeGet(uri, headers: _authHeaders(adminToken));
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminGetAudioById(String adminToken, String audioId) async {
    return _runGranthApi('GET /api/admin/audio/:id', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/admin/audio/$audioId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminCreateAudio(
    String adminToken,
    Map<String, dynamic> payload,
  ) async {
    return _runGranthApi('POST /api/admin/audio', () async {
      final response = await _safePost(
        Uri.parse('$baseUrl/api/admin/audio'),
        headers: _jsonHeaders(token: adminToken),
        body: jsonEncode(payload),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminUpdateAudio(
    String adminToken,
    String audioId,
    Map<String, dynamic> payload,
  ) async {
    return _runGranthApi('PUT /api/admin/audio/:id', () async {
      final response = await _safePut(
        Uri.parse('$baseUrl/api/admin/audio/$audioId'),
        headers: _jsonHeaders(token: adminToken),
        body: jsonEncode(payload),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminDeleteAudio(String adminToken, String audioId) async {
    return _runGranthApi('DELETE /api/admin/audio/:id', () async {
      final response = await _safeDelete(
        Uri.parse('$baseUrl/api/admin/audio/$audioId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  static Future<Map<String, dynamic>> adminToggleAudioStatus(String adminToken, String audioId) async {
    return _runGranthApi('PATCH /api/admin/audio/status/:id', () async {
      final response = await _safePatch(
        Uri.parse('$baseUrl/api/admin/audio/status/$audioId'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // Shared Admin Granth APIs
  static Future<List<dynamic>> adminGetLanguageDropdown(String adminToken) async {
    return _runGranthApi('GET /api/admin/language/dropdown', () async {
      final response = await _safeGet(
        Uri.parse('$baseUrl/api/admin/language/dropdown'),
        headers: _authHeaders(adminToken),
      );
      return _processResponse(response)['Data'] ?? [];
    });
  }

  static Future<Map<String, dynamic>> adminUploadCommonAudio(String adminToken, File file) async {
    return _runGranthApi('POST /api/admin/upload/audio', () async {
      final request = http.MultipartRequest('POST', Uri.parse('$baseUrl/api/admin/upload/audio'))
        ..headers.addAll(_authHeaders(adminToken))
        ..files.add(await http.MultipartFile.fromPath('file', file.path));

      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      return _processResponse(response)['Data'] ?? {};
    });
  }

  // ==========================================
  // Yatra Flow APIs
  // ==========================================

  // ==========================================
  // Yatra Flow APIs (Repository Layer - Phase 1)
  // ==========================================

  // Memory cache for offline/instant fallback
  static Map<String, dynamic>? _popularCache;
  static Map<String, dynamic>? _continueCache;
  static DateTime? _popularCacheTime;

  /// GET /user/yatra/popular (Paginated Popular Yatras)
  static Future<ApiResponseModel<List<YatraModel>>> getPopularYatra({
    String? token,
    int page = 1,
    int limit = 10,
    String search = '',
    bool forceRefresh = false,
  }) async {
    final queryParams = <String, String>{
      'page': page.toString(),
      'limit': limit.toString(),
    };
    if (search.trim().isNotEmpty) {
      queryParams['search'] = search.trim();
    }

    final uri = Uri.parse('$baseUrl/user/yatra/popular').replace(queryParameters: queryParams);
    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    // Use memory cache if valid (< 5 mins), non-empty, and no search/refresh requested
    if (!forceRefresh && page == 1 && search.isEmpty && _popularCache != null && _popularCacheTime != null) {
      final cachedDocs = _popularCache!['Data']?['docs'] ?? _popularCache!['docs'];
      if (cachedDocs is List && cachedDocs.isNotEmpty) {
        if (DateTime.now().difference(_popularCacheTime!) < const Duration(minutes: 5)) {
          return ApiResponseModel<List<YatraModel>>.fromJson(_popularCache, (dataJson) {
            final docs = dataJson['docs'] is List ? (dataJson['docs'] as List) : [];
            return docs.map((d) => YatraModel.fromJson(d)).toList();
          });
        }
      }
    }

    try {
      final response = await _safeGet(uri, headers: headers);
      final jsonBody = _processResponse(response);

      final result = ApiResponseModel<List<YatraModel>>.fromJson(jsonBody, (dataJson) {
        final docs = dataJson['docs'] is List
            ? (dataJson['docs'] as List)
            : (dataJson is List ? dataJson : []);
        return docs.map((d) => YatraModel.fromJson(d)).toList();
      });

      if (page == 1 && search.isEmpty && result.data != null && result.data!.isNotEmpty) {
        _popularCache = jsonBody;
        _popularCacheTime = DateTime.now();
      } else if (page == 1 && search.isEmpty) {
        _popularCache = null;
        _popularCacheTime = null;
      }

      return result;
    } catch (e) {
      // Fallback to cache on network failure
      if (_popularCache != null) {
        return ApiResponseModel<List<YatraModel>>.fromJson(_popularCache, (dataJson) {
          final docs = dataJson['docs'] is List ? (dataJson['docs'] as List) : [];
          return docs.map((d) => YatraModel.fromJson(d)).toList();
        });
      }
      return ApiResponseModel<List<YatraModel>>(
        isSuccess: false,
        statusCode: 500,
        message: 'Failed to load Popular Yatras: ${e.toString().replaceAll("Exception: ", "")}',
        error: e.toString(),
      );
    }
  }

  /// Refetch Page 1 of Popular Yatras
  static Future<ApiResponseModel<List<YatraModel>>> refreshPopularYatra({
    String? token,
    int limit = 10,
  }) async {
    return getPopularYatra(token: token, page: 1, limit: limit, forceRefresh: true);
  }

  /// Search Popular Yatras with query
  static Future<ApiResponseModel<List<YatraModel>>> searchPopularYatra(
    String query, {
    String? token,
    int limit = 10,
  }) async {
    return getPopularYatra(token: token, page: 1, limit: limit, search: query, forceRefresh: true);
  }

  /// Load Next Page for Infinite Scroll
  static Future<ApiResponseModel<List<YatraModel>>> loadMorePopularYatra({
    required int nextPage,
    String? token,
    int limit = 10,
    String search = '',
  }) async {
    return getPopularYatra(token: token, page: nextPage, limit: limit, search: search);
  }

  /// GET /user/yatra/journey/current (Active Continue Yatra Progress)
  static Future<ApiResponseModel<ContinueYatraModel?>> getContinueYatra({
    String? token,
    bool forceRefresh = false,
  }) async {
    final uri = Uri.parse('$baseUrl/user/yatra/journey/current');
    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    if (!forceRefresh && _continueCache != null) {
      return ApiResponseModel<ContinueYatraModel?>.fromJson(_continueCache, (dataJson) {
        if (dataJson == null || dataJson == 0) return null;
        return ContinueYatraModel.fromJson(dataJson);
      });
    }

    try {
      final response = await _safeGet(uri, headers: headers);
      final jsonBody = _processResponse(response);
      _continueCache = jsonBody;

      return ApiResponseModel<ContinueYatraModel?>.fromJson(jsonBody, (dataJson) {
        if (dataJson == null || dataJson == 0) return null;
        return ContinueYatraModel.fromJson(dataJson);
      });
    } catch (e) {
      if (_continueCache != null) {
        return ApiResponseModel<ContinueYatraModel?>.fromJson(_continueCache, (dataJson) {
          if (dataJson == null || dataJson == 0) return null;
          return ContinueYatraModel.fromJson(dataJson);
        });
      }
      return ApiResponseModel<ContinueYatraModel?>(
        isSuccess: false,
        statusCode: 500,
        message: 'Failed to load active journey: ${e.toString().replaceAll("Exception: ", "")}',
        error: e.toString(),
      );
    }
  }

  // Legacy compatibility getters
  static Future<List<dynamic>> getPopularYatras(String token) async {
    final res = await getPopularYatra(token: token);
    if (res.isSuccess && res.data != null) {
      return res.data!.map((y) => y.toJson()).toList();
    }
    return [];
  }

  static Future<List<dynamic>> getContinueYatras(String token) async {
    final res = await getContinueYatra(token: token);
    if (res.isSuccess && res.data != null) {
      return [res.data!.toJson()];
    }
    return [];
  }

  // POST /user/yatra/journey/start
  static Future<Map<String, dynamic>> startYatra(String token, String yatraId) async {
    final response = await _safePost(
      Uri.parse('$baseUrl/user/yatra/journey/start'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: json.encode({'routeId': yatraId}),
    );
    return _processResponse(response)['Data'] ?? {};
  }

  // GET /user/yatra/progress/user
  static Future<Map<String, dynamic>> getUserProgress(String token) async {
    try {
      final response = await _safeGet(
        Uri.parse('$baseUrl/user/yatra/progress/user'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      return _processResponse(response)['Data'] ?? {};
    } catch (e) {
      print('Error fetching user progress: $e');
      return {};
    }
  }

  // GET /user/yatra/group/:groupId/members
  static Future<List<dynamic>> getGroupMembers(String token, String groupId) async {
    try {
      final response = await _safeGet(
        Uri.parse('$baseUrl/user/yatra/group/$groupId/members'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      return _processResponse(response)['Data'] ?? [];
    } catch (e) {
      print('Error fetching group members: $e');
      return [];
    }
  }

  // POST /user/yatra/group/start
  static Future<Map<String, dynamic>> createGroupJourney(String token, Map<String, dynamic> data) async {
    try {
      final response = await _safePost(
        Uri.parse('$baseUrl/user/yatra/group/start'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: json.encode(data),
      );
      return _processResponse(response)['Data'] ?? {};
    } catch (e) {
      print('Error creating group journey: $e');
      return {};
    }
  }

  // POST /user/yatra/journey/resume
  static Future<Map<String, dynamic>> resumeJourney(String token, String journeyId) async {
    try {
      final response = await _safePost(
        Uri.parse('$baseUrl/user/yatra/journey/resume'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: json.encode({'journeyId': journeyId}),
      );
      return _processResponse(response)['Data'] ?? {};
    } catch (e) {
      print('Error resuming journey: $e');
      rethrow;
    }
  }

  // POST /user/yatra/journey/stop
  static Future<Map<String, dynamic>> stopJourney(String token, String journeyId) async {
    try {
      final response = await _safePost(
        Uri.parse('$baseUrl/user/yatra/journey/stop'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: json.encode({'journeyId': journeyId}),
      );
      return _processResponse(response)['Data'] ?? {};
    } catch (e) {
      print('Error stopping journey: $e');
      return {};
    }
  }

  // POST /user/yatra/journey/complete
  static Future<Map<String, dynamic>> completeJourney(String token, String journeyId) async {
    try {
      final response = await _safePost(
        Uri.parse('$baseUrl/user/yatra/journey/complete'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: json.encode({'journeyId': journeyId}),
      );
      return _processResponse(response)['Data'] ?? {};
    } catch (e) {
      print('Error completing journey: $e');
      return {};
    }
  }

  // GET /user/yatra/journey/progress
  static Future<Map<String, dynamic>> getJourneyProgress(String token, String journeyId) async {
    try {
      final response = await _safeGet(
        Uri.parse('$baseUrl/user/yatra/journey/progress?journeyId=$journeyId'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      return _processResponse(response)['Data'] ?? {};
    } catch (e) {
      print('Error fetching journey progress: $e');
      return {};
    }
  }

  // GET /user/yatra/solo/nearby
  static Future<List<dynamic>> getNearbyDevotees(String token, {double? latitude, double? longitude}) async {
    try {
      final query = (latitude != null && longitude != null) ? '?lat=$latitude&lng=$longitude' : '';
      final response = await _safeGet(
        Uri.parse('$baseUrl/user/yatra/solo/nearby$query'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      return _processResponse(response)['Data'] ?? [];
    } catch (e) {
      print('Error fetching nearby devotees: $e');
      return [];
    }
  }

  // GET /user/yatra/journey/distance-remaining
  static Future<Map<String, dynamic>> getJourneyDistanceRemaining(String token, String journeyId) async {
    try {
      final response = await _safeGet(
        Uri.parse('$baseUrl/user/yatra/journey/distance-remaining?journeyId=$journeyId'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      return _processResponse(response)['Data'] ?? {};
    } catch (e) {
      print('Error fetching journey distance remaining: $e');
      return {};
    }
  }

  // POST /user/yatra/journey/location (Sync progress)
  static Future<bool> updateJourneyLocation(String token, String journeyId, int stepsIncrement, double distanceMeters) async {
    try {
      final response = await _safePost(
        Uri.parse('$baseUrl/user/yatra/journey/location'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'journeyId': journeyId,
          'latitude': 20.8880,
          'longitude': 70.4012,
          'stepsIncrement': stepsIncrement,
          'distanceIncrementMeters': distanceMeters,
        }),
      );
      final jsonResponse = _processResponse(response);
      return jsonResponse['IsSuccess'] ?? false;
    } catch (e) {
      print('Error updating journey location: $e');
      return false;
    }
  }

  // GET /user/yatra/solo/nearby
  static Future<List<dynamic>> getNearbyPilgrims(String token) async {
    try {
      final response = await _safeGet(
        Uri.parse('$baseUrl/user/yatra/solo/nearby'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      return _processResponse(response)['Data'] ?? [];
    } catch (e) {
      print('Error fetching nearby pilgrims: $e');
      return [];
    }
  }

  // GET /user/yatra/group-chat/:groupId/messages
  static Future<List<dynamic>> getGroupMessages(String token, String groupId) async {
    try {
      final response = await _safeGet(
        Uri.parse('$baseUrl/user/yatra/group-chat/$groupId/messages'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      return _processResponse(response)['Data'] ?? [];
    } catch (e) {
      print('Error fetching group messages: $e');
      return [];
    }
  }

  // GET /user/yatra/personal-chat/:chatId/messages
  static Future<List<dynamic>> getPersonalMessages(String token, String chatId) async {
    try {
      final response = await _safeGet(
        Uri.parse('$baseUrl/user/yatra/personal-chat/$chatId/messages'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      final body = _processResponse(response);
      final data = body['Data'];
      if (data is List) return data;
      if (data is Map && data['docs'] is List) return data['docs'] as List<dynamic>;
      return [];
    } catch (e) {
      print('Error fetching personal messages: $e');
      return [];
    }
  }

  // GET /user/yatra/personal-chat/conversations
  static Future<List<dynamic>> getPersonalConversations(String token) async {
    try {
      final response = await _safeGet(
        Uri.parse('$baseUrl/user/yatra/personal-chat/conversations'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      final body = _processResponse(response);
      final data = body['Data'];
      if (data is List) return data;
      return [];
    } catch (e) {
      print('Error fetching personal conversations: $e');
      return [];
    }
  }

  // POST /user/yatra/personal-chat/message
  static Future<Map<String, dynamic>> sendPersonalMessage(
    String token, {
    required String targetUserId,
    required String content,
    String yatraId = '',
    String journeyId = '',
    String messageType = 'text',
    String mediaUrl = '',
  }) async {
    try {
      final response = await _safePost(
        Uri.parse('$baseUrl/user/yatra/personal-chat/message'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: json.encode({
          'receiverId': targetUserId,
          'content': content,
          'yatraId': yatraId.isNotEmpty ? yatraId : null,
          'journeyId': journeyId.isNotEmpty ? journeyId : null,
          'messageType': messageType,
          'mediaUrl': mediaUrl,
        }),
      );
      final body = _processResponse(response);
      return body['Data'] is Map ? Map<String, dynamic>.from(body['Data']) : {};
    } catch (e) {
      print('Error sending personal message via HTTP: $e');
      return {};
    }
  }

  // POST /user/yatra/certificate/generate
  static Future<Map<String, dynamic>> generateCertificate(String token, String yatraId) async {
    try {
      final response = await _safePost(
        Uri.parse('$baseUrl/user/yatra/certificate/generate'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: json.encode({'yatraId': yatraId}),
      );
      return _processResponse(response)['Data'] ?? {};
    } catch (e) {
      print('Error generating certificate: $e');
      return {};
    }
  }

  // GET /user/yatra/journey/summary
  static Future<Map<String, dynamic>> getJourneySummary(String token) async {
    try {
      final response = await _safeGet(
        Uri.parse('$baseUrl/user/yatra/journey/summary'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      return _processResponse(response)['Data'] ?? {};
    } catch (e) {
      print('Error fetching journey summary: $e');
      return {};
    }
  }

  // GET /user/yatra/journey/timeline
  static Future<List<dynamic>> getJourneyTimeline(String token) async {
    try {
      final response = await _safeGet(
        Uri.parse('$baseUrl/user/yatra/journey/timeline'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      return _processResponse(response)['Data'] ?? [];
    } catch (e) {
      print('Error fetching journey timeline: $e');
      return [];
    }
  }

  // ==========================================
  // Phase 2: Create Yatra Group Flow APIs
  // ==========================================

  // GET /user/yatra-group/temples
  static Future<Map<String, dynamic>> getTemplesForGroup(String token, {String search = '', int page = 1, int limit = 1000}) async {
    try {
      final uri = Uri.parse('$baseUrl/user/yatra-group/temples').replace(
        queryParameters: {
          'search': search,
          'page': '$page',
          'limit': '$limit',
        },
      );
      final response = await _safeGet(uri, headers: _authHeaders(token));
      return _processResponse(response)['Data'] ?? {};
    } catch (e) {
      print('Error fetching temples for group: $e');
      return {};
    }
  }

  // POST /user/yatra-group/calculate-distance
  static Future<Map<String, dynamic>> calculateTempleDistance(
    String token, {
    required String templeId,
    String? startTempleId,
    double? startLat,
    double? startLng,
  }) async {
    try {
      final response = await _safePost(
        Uri.parse('$baseUrl/user/yatra-group/calculate-distance'),
        headers: _jsonHeaders(token: token),
        body: jsonEncode({
          'templeId': templeId,
          if (startTempleId != null) 'startTempleId': startTempleId,
          if (startLat != null) 'startLat': startLat,
          if (startLng != null) 'startLng': startLng,
        }),
      );
      return _processResponse(response)['Data'] ?? {};
    } catch (e) {
      print('Error calculating distance: $e');
      return {};
    }
  }

  // POST /user/yatra-group/contacts/sync
  static Future<Map<String, dynamic>> syncContacts(
    String token, {
    required List<dynamic> contacts,
    String? groupId,
  }) async {
    try {
      final response = await _safePost(
        Uri.parse('$baseUrl/user/yatra-group/contacts/sync'),
        headers: _jsonHeaders(token: token),
        body: jsonEncode({
          'contacts': contacts,
          if (groupId != null) 'groupId': groupId,
        }),
      );
      return _processResponse(response)['Data'] ?? {};
    } catch (e) {
      print('Error syncing contacts: $e');
      return {};
    }
  }

  // GET /user/yatra-group/my-groups
  static Future<dynamic> getMyYatraGroups(String token) async {
    try {
      final response = await _safeGet(
        Uri.parse('$baseUrl/user/yatra-group/my-groups'),
        headers: _authHeaders(token),
      );
      return _processResponse(response)['Data'] ?? {};
    } catch (e) {
      print('Error fetching my groups: $e');
      return {};
    }
  }

  // POST /user/yatra-group/create
  static Future<Map<String, dynamic>> createYatraGroup(String token, Map<String, dynamic> payload) async {
    final response = await _safePost(
      Uri.parse('$baseUrl/user/yatra-group/create'),
      headers: _jsonHeaders(token: token),
      body: jsonEncode(payload),
    );
    return _processResponse(response)['Data'] ?? {};
  }

  // POST /user/yatra-group/invite/send
  static Future<Map<String, dynamic>> sendGroupInvitations(
    String token, {
    required String groupId,
    required List<String> inviteeIds,
  }) async {
    try {
      final response = await _safePost(
        Uri.parse('$baseUrl/user/yatra-group/invite/send'),
        headers: _jsonHeaders(token: token),
        body: jsonEncode({
          'groupId': groupId,
          'inviteeIds': inviteeIds,
        }),
      );
      return _processResponse(response)['Data'] ?? {};
    } catch (e) {
      print('Error sending invitations: $e');
      return {};
    }
  }

  // GET /user/yatra-group/invitations
  static Future<List<dynamic>> getPendingInvitations(String token) async {
    try {
      final response = await _safeGet(
        Uri.parse('$baseUrl/user/yatra-group/invitations'),
        headers: _authHeaders(token),
      );
      return _processResponse(response)['Data'] ?? [];
    } catch (e) {
      print('Error fetching invitations: $e');
      return [];
    }
  }

  // POST /user/yatra-group/invite/accept
  static Future<Map<String, dynamic>> acceptGroupInvitation(
    String token, {
    String? groupId,
    String? inviteToken,
  }) async {
    try {
      final response = await _safePost(
        Uri.parse('$baseUrl/user/yatra-group/invite/accept'),
        headers: _jsonHeaders(token: token),
        body: jsonEncode({
          if (groupId != null) 'groupId': groupId,
          if (inviteToken != null) 'inviteToken': inviteToken,
        }),
      );
      return _processResponse(response)['Data'] ?? {};
    } catch (e) {
      print('Error accepting invitation: $e');
      return {};
    }
  }

  // POST /user/yatra-group/invite/reject
  static Future<Map<String, dynamic>> rejectGroupInvitation(
    String token, {
    String? groupId,
    String? inviteToken,
  }) async {
    try {
      final response = await _safePost(
        Uri.parse('$baseUrl/user/yatra-group/invite/reject'),
        headers: _jsonHeaders(token: token),
        body: jsonEncode({
          if (groupId != null) 'groupId': groupId,
          if (inviteToken != null) 'inviteToken': inviteToken,
        }),
      );
      return _processResponse(response)['Data'] ?? {};
    } catch (e) {
      print('Error rejecting invitation: $e');
      return {};
    }
  }

  // ─── Phase 3: Group Dashboard & Readiness APIs ───────────────────────────────

  // GET /user/yatra-group/dashboard/:id
  static Future<YatraGroupDashboardModel> getGroupDashboard(String token, String groupId) async {
    final response = await _safeGet(
      Uri.parse('$baseUrl/user/yatra-group/dashboard/$groupId'),
      headers: _authHeaders(token),
    );
    final res = _processResponse(response);
    return YatraGroupDashboardModel.fromJson(res['Data']);
  }

  // POST /user/yatra-group/ready-status
  static Future<Map<String, dynamic>> toggleMemberReadyStatus(
    String token, {
    required String groupId,
    required String readyStatus,
  }) async {
    final response = await _safePost(
      Uri.parse('$baseUrl/user/yatra-group/ready-status'),
      headers: _jsonHeaders(token: token),
      body: jsonEncode({
        'groupId': groupId,
        'readyStatus': readyStatus,
      }),
    );
    return _processResponse(response)['Data'] ?? {};
  }

  // POST /user/yatra-group/invite/resend
  static Future<Map<String, dynamic>> resendGroupInvitation(
    String token, {
    String? invitationId,
    String? groupId,
    String? receiverId,
  }) async {
    final response = await _safePost(
      Uri.parse('$baseUrl/user/yatra-group/invite/resend'),
      headers: _jsonHeaders(token: token),
      body: jsonEncode({
        if (invitationId != null) 'invitationId': invitationId,
        if (groupId != null) 'groupId': groupId,
        if (receiverId != null) 'receiverId': receiverId,
      }),
    );
    return _processResponse(response)['Data'] ?? {};
  }

  // POST /user/yatra-group/invite/cancel
  static Future<Map<String, dynamic>> cancelGroupInvitation(
    String token, {
    String? invitationId,
    String? groupId,
    String? receiverId,
  }) async {
    final response = await _safePost(
      Uri.parse('$baseUrl/user/yatra-group/invite/cancel'),
      headers: _jsonHeaders(token: token),
      body: jsonEncode({
        if (invitationId != null) 'invitationId': invitationId,
        if (groupId != null) 'groupId': groupId,
        if (receiverId != null) 'receiverId': receiverId,
      }),
    );
    return _processResponse(response)['Data'] ?? {};
  }

  // PUT /user/yatra-group/update/:id
  static Future<Map<String, dynamic>> updateYatraGroup(
    String token,
    String groupId,
    Map<String, dynamic> payload,
  ) async {
    final response = await _safePut(
      Uri.parse('$baseUrl/user/yatra-group/update/$groupId'),
      headers: _jsonHeaders(token: token),
      body: jsonEncode(payload),
    );
    return _processResponse(response)['Data'] ?? {};
  }

  // POST /user/yatra-group/validate-start/:id
  static Future<Map<String, dynamic>> validateGroupStart(String token, String groupId) async {
    final response = await _safePost(
      Uri.parse('$baseUrl/user/yatra-group/validate-start/$groupId'),
      headers: _authHeaders(token),
    );
    return _processResponse(response)['Data'] ?? {};
  }



  // POST /user/yatra-group/members/remove
  static Future<Map<String, dynamic>> removeGroupMember(
    String token,
    String groupId,
    String memberUserId,
  ) async {
    final response = await _safePost(
      Uri.parse('$baseUrl/user/yatra-group/members/remove'),
      headers: _jsonHeaders(token: token),
      body: jsonEncode({
        'groupId': groupId,
        'memberUserId': memberUserId,
        'userId': memberUserId,
      }),
    );
    return _processResponse(response)['Data'] ?? {};
  }

  // DELETE /user/yatra-group/delete/:id
  static Future<Map<String, dynamic>> deleteYatraGroup(
    String token,
    String groupId,
  ) async {
    final response = await _safeDelete(
      Uri.parse('$baseUrl/user/yatra-group/delete/$groupId'),
      headers: _authHeaders(token),
    );
    return _processResponse(response)['Data'] ?? {};
  }

  // POST /api/darshan_management/yatra/temple/arrive
  static Future<Map<String, dynamic>> verifyTempleArrival(
    String token, {
    required String journeyId,
    required String templeId,
    required double latitude,
    required double longitude,
  }) async {
    final response = await _safePost(
      Uri.parse('$baseUrl/api/darshan_management/yatra/temple/arrive'),
      headers: _jsonHeaders(token: token),
      body: jsonEncode({
        'journeyId': journeyId,
        'templeId': templeId,
        'latitude': latitude,
        'longitude': longitude,
      }),
    );
    return _processResponse(response)['Data'] ?? {};
  }

  // POST /api/darshan_management/yatra/temple/complete
  static Future<Map<String, dynamic>> markTempleCompleted(
    String token, {
    required String journeyId,
    required String templeId,
    required int visitDurationSeconds,
    required bool darshanWatched,
  }) async {
    final response = await _safePost(
      Uri.parse('$baseUrl/api/darshan_management/yatra/temple/complete'),
      headers: _jsonHeaders(token: token),
      body: jsonEncode({
        'journeyId': journeyId,
        'templeId': templeId,
        'visitDurationSeconds': visitDurationSeconds,
        'darshanWatched': darshanWatched,
      }),
    );
    return _processResponse(response)['Data'] ?? {};
  }

  // GET /api/festival-cards - Fetch home festival cards
  static Future<List<Map<String, dynamic>>> getFestivalCards() async {
    try {
      final uri = Uri.parse('$baseUrl/api/festival-cards');
      final response = await http.get(uri).timeout(const Duration(seconds: 4));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['IsSuccess'] == true && data['Data'] is List) {
          final list = (data['Data'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('cached_home_festival_cards', jsonEncode(list));
          return list;
        }
      }
    } catch (_) {}

    // Fallback to cache ONLY if network request failed (offline)
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString('cached_home_festival_cards');
      if (cached != null) {
        final decoded = jsonDecode(cached) as List;
        return decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (_) {}

    return [];
  }

  // GET /user/notifications/preferences
  static Future<Map<String, bool>> getNotificationPreferences(String token) async {
    final response = await _safeGet(
      Uri.parse('$baseUrl/user/notifications/preferences'),
      headers: _jsonHeaders(token: token),
    );
    final raw = _processResponse(response)['Data'];
    if (raw is Map) {
      return raw.map((k, v) => MapEntry(k.toString(), v == true));
    }
    return {};
  }

  // POST /user/notifications/preferences
  static Future<Map<String, bool>> updateNotificationPreferences(
    String token,
    Map<String, bool> preferences,
  ) async {
    final response = await _safePost(
      Uri.parse('$baseUrl/user/notifications/preferences'),
      headers: _jsonHeaders(token: token),
      body: jsonEncode(preferences),
    );
    final raw = _processResponse(response)['Data'];
    if (raw is Map) {
      return raw.map((k, v) => MapEntry(k.toString(), v == true));
    }
    return preferences;
  }

  // GET /user/cms/:slug (Dynamic Legal & Help CMS pages)
  static Future<Map<String, dynamic>> getCmsPage(String slug) async {
    final response = await _safeGet(
      Uri.parse('$baseUrl/user/cms/$slug'),
      headers: _jsonHeaders(),
    );
    final raw = _processResponse(response)['Data'];
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return {};
  }

  // POST /user/delete-account (Google Play Store Account Deletion)
  static Future<Map<String, dynamic>> deleteUserAccount(
    String token, {
    String reason = '',
  }) async {
    final response = await _safePost(
      Uri.parse('$baseUrl/user/delete-account'),
      headers: _jsonHeaders(token: token),
      body: jsonEncode({'reason': reason}),
    );
    return _processResponse(response);
  }

  // GET /user/profile-stats (Real Dynamic Total Jap, Unique Bhajans, Granths, Yatras)
  static Future<Map<String, dynamic>> getUserProfileStats(String token) async {
    final response = await _safeGet(
      Uri.parse('$baseUrl/user/profile-stats'),
      headers: _jsonHeaders(token: token),
    );
    final raw = _processResponse(response)['Data'];
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return {};
  }

  // GET /user/jap-dashboard (Date-wise Jap Records + 7-Day Graph)
  static Future<Map<String, dynamic>> getJapDashboard(String token) async {
    final response = await _safeGet(
      Uri.parse('$baseUrl/user/jap-dashboard'),
      headers: _jsonHeaders(token: token),
    );
    final raw = _processResponse(response)['Data'];
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return {};
  }

  // GET /user/bhajan-history (Unique Listened Bhajans)
  static Future<Map<String, dynamic>> getUserBhajanListeningHistory(String token) async {
    final response = await _safeGet(
      Uri.parse('$baseUrl/user/bhajan-history'),
      headers: _jsonHeaders(token: token),
    );
    final raw = _processResponse(response)['Data'];
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return {};
  }

  // GET /user/yatra-dashboard (Yatra Summary + Graph + User Yatras List)
  static Future<Map<String, dynamic>> getYatraDashboard(String token) async {
    final response = await _safeGet(
      Uri.parse('$baseUrl/user/yatra-dashboard'),
      headers: _jsonHeaders(token: token),
    );
    final raw = _processResponse(response)['Data'];
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return {};
  }

  // GET /user/granth-dashboard (Daily Granth Opens Graph + Date-wise Records)
  static Future<Map<String, dynamic>> getGranthDashboard(String token) async {
    final response = await _safeGet(
      Uri.parse('$baseUrl/user/granth-dashboard'),
      headers: _jsonHeaders(token: token),
    );
    final raw = _processResponse(response)['Data'];
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return {};
  }

  // POST /user/granth-log-open (Logs daily Granth open on backend)
  static Future<void> logGranthOpen(
    String token, {
    required String granthId,
    required String title,
    String image = '',
  }) async {
    if (token.isEmpty || granthId.isEmpty) return;
    try {
      await _safePost(
        Uri.parse('$baseUrl/user/granth-log-open'),
        headers: _jsonHeaders(token: token),
        body: jsonEncode({
          'granthId': granthId,
          'title': title,
          'image': image,
        }),
      );
    } catch (_) {}
  }

  // GET /user/favourites-all (Unified Liked/Favourite Granth, Darshan, Bhajan, Jap, Utsav)
  static Future<Map<String, List<Map<String, dynamic>>>> getAllUserFavourites(
    String token,
  ) async {
    final response = await _safeGet(
      Uri.parse('$baseUrl/user/favourites-all'),
      headers: _jsonHeaders(token: token),
    );
    final raw = _processResponse(response)['Data'];
    final result = <String, List<Map<String, dynamic>>>{
      'granth': [],
      'darshan': [],
      'bhajan': [],
      'jap': [],
      'utsav': [],
    };
    if (raw is Map) {
      for (final key in result.keys) {
        final list = raw[key];
        if (list is List) {
          result[key] = list
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      }
    }
    return result;
  }
}

