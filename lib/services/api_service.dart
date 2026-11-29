import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'app_check_service.dart';
import 'config.dart';

class ApiException implements Exception {
  final String message;
  final int status;
  final String? code;

  ApiException(this.message, {this.status = 0, this.code});

  @override
  String toString() => message;
}

class ApiService {
  static String? _token;

  /// Fired on HTTP 401 when a member token is present (session expired/invalid).
  static VoidCallback? onUnauthorized;

  /// Fired on HTTP 403 with code == "MUST_CHANGE_PASSWORD".
  static VoidCallback? onMustChangePassword;

  /// Fired on HTTP 403 with code == "APP_CHECK_FAILED".
  static void Function(String message)? onAppCheckFailed;

  /// Fired on HTTP 403 with no code (e.g. mobile login disabled) when a member token is present.
  static void Function(String message)? onAccountDisabled;

  /// Fired on HTTP 429 (rate limited). Never triggers logout or automatic retry.
  static void Function(String message)? onRateLimited;

  /// Overrideable in tests to inject an App Check token without Firebase.
  @visibleForTesting
  static Future<String?> Function() appCheckTokenProvider = AppCheckService.getToken;

  /// Overrideable in tests to stub HTTP responses.
  @visibleForTesting
  static http.Client? testClient;

  static void setToken(String? token) {
    _token = token;
  }

  static Future<Map<String, String>> _buildHeaders(
    String path, {
    required bool includeJsonContentType,
  }) async {
    final headers = <String, String>{
      if (includeJsonContentType) 'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (_token != null && _token!.isNotEmpty) 'Authorization': 'Bearer $_token',
    };

    if (path.startsWith('/portal')) {
      try {
        final appCheckToken = await appCheckTokenProvider();
        if (appCheckToken != null && appCheckToken.isNotEmpty) {
          headers['X-Firebase-AppCheck'] = appCheckToken;
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[AppCheck] Failed to attach header (${e.runtimeType}).');
        }
      }
    }

    return headers;
  }

  static void _handleErrorStatus(
    int statusCode,
    String? code,
    String message,
  ) {
    if (statusCode == 401) {
      if (_token != null) {
        onUnauthorized?.call();
      }
      return;
    }

    if (statusCode == 403) {
      if (code == 'MUST_CHANGE_PASSWORD') {
        onMustChangePassword?.call();
        return;
      }
      if (code == 'APP_CHECK_FAILED') {
        onAppCheckFailed?.call(message);
        return;
      }
      if (code == null || code.isEmpty) {
        if (_token != null) {
          onAccountDisabled?.call(message);
        }
        return;
      }
    }

    if (statusCode == 429) {
      onRateLimited?.call(message);
    }
  }

  static String _extractErrorMessage(int statusCode, String? code, dynamic data) {
    if (data is Map && data['message'] != null && data['message'].toString().trim().isNotEmpty) {
      return data['message'].toString();
    }
    if (statusCode == 429) {
      return 'Too many attempts. Please try again in 15 minutes.';
    }
    if (statusCode == 403 && code == 'APP_CHECK_FAILED') {
      return 'Please update the app to continue.';
    }
    if (statusCode == 403 && code == 'MUST_CHANGE_PASSWORD') {
      return 'Please change your password to continue.';
    }
    return 'Request failed with status code $statusCode';
  }

  static Future<dynamic> request(
    String method,
    String path, {
    dynamic body,
  }) async {
    final url = Uri.parse('${AppConfig.apiUrl}$path');
    final client = testClient;
    http.Response response;

    try {
      final headers = await _buildHeaders(path, includeJsonContentType: true);
      final reqBody = body != null ? jsonEncode(body) : null;

      switch (method.toUpperCase()) {
        case 'GET':
          response = await (client != null
                  ? client.get(url, headers: headers)
                  : http.get(url, headers: headers))
              .timeout(const Duration(seconds: 15));
          break;
        case 'POST':
          response = await (client != null
                  ? client.post(url, headers: headers, body: reqBody)
                  : http.post(url, headers: headers, body: reqBody))
              .timeout(const Duration(seconds: 15));
          break;
        case 'PUT':
          response = await (client != null
                  ? client.put(url, headers: headers, body: reqBody)
                  : http.put(url, headers: headers, body: reqBody))
              .timeout(const Duration(seconds: 15));
          break;
        case 'DELETE':
          response = await (client != null
                  ? client.delete(url, headers: headers, body: reqBody)
                  : http.delete(url, headers: headers, body: reqBody))
              .timeout(const Duration(seconds: 15));
          break;
        default:
          throw ApiException('Unsupported HTTP method: $method');
      }

      dynamic data;
      try {
        data = response.body.isNotEmpty ? jsonDecode(response.body) : null;
      } catch (_) {
        data = null;
      }

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return data;
      }

      final code = (data is Map && data['code'] != null)
          ? data['code'].toString().trim()
          : null;
      final normalizedCode = (code != null && code.isNotEmpty) ? code : null;
      final msg = _extractErrorMessage(response.statusCode, normalizedCode, data);

      _handleErrorStatus(response.statusCode, normalizedCode, msg);

      throw ApiException(msg, status: response.statusCode, code: normalizedCode);
    } on SocketException {
      throw ApiException("Can't reach the server. Please check your network connection.");
    } on TimeoutException {
      throw ApiException('The server took too long to respond.');
    } on ApiException {
      rethrow;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ApiService] Unexpected request error on $method $path: ${e.runtimeType}');
      }
      throw ApiException('Something went wrong. Please try again.');
    }
  }

  /// Uploads one file as multipart/form-data and returns the decoded JSON response.
  static Future<dynamic> uploadFile(
    String path,
    String field,
    String filePath, {
    String mime = 'image/jpeg',
  }) async {
    final url = Uri.parse('${AppConfig.apiUrl}$path');
    try {
      final headers = await _buildHeaders(path, includeJsonContentType: false);
      final req = http.MultipartRequest('POST', url)
        ..headers.addAll(headers)
        ..files.add(
          await http.MultipartFile.fromPath(
            field,
            filePath,
            contentType: MediaType.parse(mime),
          ),
        );
      final streamed = await (testClient != null
              ? testClient!.send(req)
              : req.send())
          .timeout(const Duration(seconds: 60));
      final response = await http.Response.fromStream(streamed);
      dynamic data;
      try {
        data = response.body.isNotEmpty ? jsonDecode(response.body) : null;
      } catch (_) {
        data = null;
      }
      if (response.statusCode >= 200 && response.statusCode < 300) return data;

      final code = (data is Map && data['code'] != null)
          ? data['code'].toString().trim()
          : null;
      final normalizedCode = (code != null && code.isNotEmpty) ? code : null;
      final msg = _extractErrorMessage(response.statusCode, normalizedCode, data);

      _handleErrorStatus(response.statusCode, normalizedCode, msg);

      throw ApiException(msg, status: response.statusCode, code: normalizedCode);
    } on SocketException {
      throw ApiException("Can't reach the server. Please check your network connection.");
    } on TimeoutException {
      throw ApiException('The upload took too long. Please try again.');
    } on ApiException {
      rethrow;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ApiService] Photo upload error on $path: ${e.runtimeType}');
      }
      throw ApiException('Could not upload the photo. Please try again.');
    }
  }

  static Future<dynamic> get(String path) => request('GET', path);
  static Future<dynamic> post(String path, {dynamic body}) => request('POST', path, body: body);
  static Future<dynamic> put(String path, {dynamic body}) => request('PUT', path, body: body);
  static Future<dynamic> delete(String path) => request('DELETE', path);
}
