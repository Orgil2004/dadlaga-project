import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'user_data.dart';

Uri apiBaseUrl([String? override]) {
  final configured =
      override ?? const String.fromEnvironment('MAP_API_BASE_URL');
  final value = configured.trim().isEmpty
      ? 'http://127.0.0.1:8000/api/'
      : configured.trim();
  final uri = Uri.base.resolve(value.endsWith('/') ? value : '$value/');
  if (uri.scheme != 'http' && uri.scheme != 'https') {
    throw ArgumentError('API URL must use HTTP or HTTPS');
  }
  return uri;
}

class ApiException implements Exception {
  const ApiException(this.message, [this.status]);
  final String message;
  final int? status;
  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({http.Client? client, String? baseUrl, this.persistSession = true})
    : _client = client ?? http.Client(),
      baseUrl = apiBaseUrl(baseUrl);

  static ApiClient instance = ApiClient();
  final http.Client _client;
  final Uri baseUrl;
  final bool persistSession;
  String? token;
  int? userId;
  int? organizationId;
  bool isStaff = false;
  bool get authenticated => token != null;

  Future<dynamic> request(
    String method,
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    final request = http.Request(method, baseUrl.resolve(path));
    request.headers['Accept'] = 'application/json';
    if (token != null) request.headers['Authorization'] = 'Token $token';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    return _send(request);
  }

  Future<Map<String, dynamic>> uploadImage(
    Uint8List bytes,
    String filename,
  ) async {
    if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
      throw const ApiException('Зургийн хэмжээ 5 МБ-аас ихгүй байна.');
    }
    final request = http.MultipartRequest('POST', baseUrl.resolve('images/'));
    request.headers['Accept'] = 'application/json';
    if (token != null) request.headers['Authorization'] = 'Token $token';
    request.files.add(
      http.MultipartFile.fromBytes('file', bytes, filename: filename),
    );
    return Map<String, dynamic>.from(
      await _send(request, timeout: const Duration(seconds: 60)) as Map,
    );
  }

  Future<dynamic> _send(
    http.BaseRequest request, {
    Duration timeout = const Duration(seconds: 12),
  }) async {
    try {
      final response = await http.Response.fromStream(
        await _client.send(request).timeout(timeout),
      ).timeout(timeout);
      dynamic data;
      if (response.bodyBytes.isNotEmpty) {
        try {
          data = jsonDecode(utf8.decode(response.bodyBytes));
        } catch (_) {
          throw ApiException(
            'Серверийн хариуг уншиж чадсангүй.',
            response.statusCode,
          );
        }
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        if (response.statusCode == 401) {
          await clearSession();
          throw const ApiException(
            'Нэвтрэх хугацаа дууссан байна. Дахин нэвтэрнэ үү.',
            401,
          );
        }
        throw ApiException(_errorText(data), response.statusCode);
      }
      return data;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException(
        'Сервер хариу өгөхгүй байна. Дахин оролдоно уу.',
      );
    } catch (_) {
      throw const ApiException(
        'Сервертэй холбогдож чадсангүй. Интернет болон серверээ шалгана уу.',
      );
    }
  }

  String _errorText(dynamic data) {
    if (data is String) return data;
    if (data is List) return data.map(_errorText).join('\n');
    if (data is Map) return data.values.map(_errorText).join('\n');
    return 'Хүсэлтийг гүйцэтгэж чадсангүй.';
  }

  void setUser(Map<String, dynamic> user) {
    userId = user['id'] as int;
    organizationId = user['organization'] as int?;
    isStaff = user['is_staff'] as bool? ?? false;
    UserData.name = user['name'] as String;
    UserData.email = user['email'] as String;
  }

  Future<void> login(
    String email,
    String password, {
    bool organization = false,
  }) async {
    final data = await request('POST', 'auth/login/', {
      'email': email.trim(),
      'password': password,
      'organization': organization,
    }) as Map<String, dynamic>;
    token = data['token'] as String;
    setUser(Map<String, dynamic>.from(data['user'] as Map));
    if (persistSession) {
      await SharedPreferencesAsync().setString('haana_api_token', token!);
    }
  }

  Future<void> register(String name, String email, String password) async {
    await request('POST', 'auth/register/', {
      'name': name.trim(),
      'email': email.trim(),
      'password': password,
    });
  }

  Future<void> restoreSession() async {
    if (!persistSession) return;
    token = await SharedPreferencesAsync().getString('haana_api_token');
    if (token == null) return;
    try {
      setUser(
        Map<String, dynamic>.from(await request('GET', 'auth/me/') as Map),
      );
    } on ApiException catch (error) {
      if (error.status == 401) await clearSession();
      // Keep a valid stored session during temporary connection failures.
    }
  }

  Future<void> clearSession() async {
    token = null;
    userId = null;
    organizationId = null;
    isStaff = false;
    UserData.name = '';
    UserData.email = '';
    if (persistSession) {
      await SharedPreferencesAsync().remove('haana_api_token');
    }
  }

  Future<void> logout() async {
    if (authenticated) await request('POST', 'auth/logout/');
    await clearSession();
  }

  void dispose() => _client.close();
}
