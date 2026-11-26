import 'dart:async';
import 'dart:convert';

import 'package:audit_tool/auth/session.dart';
import 'package:audit_tool/core/api_config.dart';
import 'package:audit_tool/services/auth_service.dart';
import 'package:http/http.dart' as http;

class ApiClient {
  ApiClient._();

  static final instance = ApiClient._();

  final http.Client _client = http.Client();

  Map<String, String> _headers({required bool auth}) {
    final session = SessionStore.current;

    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'X-App-Token': ApiConfig.appToken,
      if (auth && session != null) 'Authorization': session.authorizationHeader,
    };
  }

  Future<http.Response> get(
    String url, {
    Map<String, String>? queryParameters,
    bool auth = true,
    Duration timeout = const Duration(seconds: 15),
  }) {
    final uri = Uri.parse(url).replace(queryParameters: queryParameters);

    return _request('GET', uri, auth: auth, timeout: timeout);
  }

  Future<http.Response> post(
    String url, {
    Object? body,
    bool auth = false,
    Duration timeout = const Duration(seconds: 20),
  }) {
    return _request(
      'POST',
      Uri.parse(url),
      body: body,
      auth: auth,
      timeout: timeout,
    );
  }

  Future<http.Response> put(
    String url, {
    Object? body,
    bool auth = true,
    Duration timeout = const Duration(seconds: 20),
  }) {
    return _request(
      'PUT',
      Uri.parse(url),
      body: body,
      auth: auth,
      timeout: timeout,
    );
  }

  Future<http.Response> patch(
    String url, {
    Object? body,
    bool auth = true,
    Duration timeout = const Duration(seconds: 20),
  }) {
    return _request(
      'PATCH',
      Uri.parse(url),
      body: body,
      auth: auth,
      timeout: timeout,
    );
  }

  Future<http.Response> delete(
    String url, {
    Object? body,
    bool auth = true,
    Duration timeout = const Duration(seconds: 20),
  }) {
    return _request(
      'DELETE',
      Uri.parse(url),
      body: body,
      auth: auth,
      timeout: timeout,
    );
  }

  Future<http.Response> _request(
    String method,
    Uri uri, {
    Object? body,
    required bool auth,
    required Duration timeout,
  }) async {
    final request = http.Request(method, uri)
      ..headers.addAll(_headers(auth: auth));

    if (body != null) {
      request.body = body is String ? body : jsonEncode(body);
    }

    final streamed = await _client.send(request).timeout(timeout);

    final response = await http.Response.fromStream(streamed);

    await _handleUnauthorized(response, auth);

    return response;
  }

  Future<void> _handleUnauthorized(http.Response response, bool auth) async {
    if (auth && response.statusCode == 401) {
      await AuthService.logout();
    }
  }

  void dispose() {
    _client.close();
  }
}
