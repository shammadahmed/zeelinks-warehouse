import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'models.dart';

const defaultApiUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://zeelinks-warehouse.up.railway.app',
);

class ApiError implements Exception {
  const ApiError(
    this.message, {
    this.code = 'CLIENT_ERROR',
    this.status = 0,
    this.fields = const {},
    this.requestId,
    this.retryAfter,
  });
  final String message, code;
  final int status;
  final Map<String, String> fields;
  final String? requestId;
  final int? retryAfter;
  @override
  String toString() => message;
}

abstract class SessionStore {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> clear();
}

class SecureSessionStore implements SessionStore {
  static const _storage = FlutterSecureStorage();
  static const _key = 'warehouse_session';
  @override
  Future<String?> read() => _storage.read(key: _key);
  @override
  Future<void> write(String value) => _storage.write(key: _key, value: value);
  @override
  Future<void> clear() => _storage.delete(key: _key);
}

class WarehouseApi extends ChangeNotifier {
  WarehouseApi({
    http.Client? client,
    SessionStore? store,
    String baseUrl = defaultApiUrl,
  }) : _client = client ?? http.Client(),
       _store = store ?? SecureSessionStore(),
       baseUri = Uri.parse(baseUrl.endsWith('/') ? baseUrl : '$baseUrl/') {
    if (!['http', 'https'].contains(baseUri.scheme) ||
        baseUri.host.isEmpty ||
        baseUri.userInfo.isNotEmpty) {
      throw ArgumentError('API_BASE_URL must be an HTTP(S) server URL.');
    }
  }
  final http.Client _client;
  final SessionStore _store;
  final Uri baseUri;
  String? username;
  ApiError? sessionError;
  String? _cookie, _csrf;
  bool _disposed = false;
  final _photos = <String, Future<Uint8List>>{};

  Map<String, String> get photoHeaders =>
      _cookie == null ? {} : {'Cookie': _cookie!};
  Uri photoUri(String path) {
    final uri = baseUri.resolve(path);
    if (uri.origin != baseUri.origin || !uri.path.startsWith('/uploads/')) {
      throw const ApiError(
        'The server returned an invalid photograph URL.',
        code: 'INVALID_RESPONSE',
      );
    }
    return uri;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> restore() async {
    final saved = await _store.read();
    if (saved == null) return;
    try {
      final record = jsonDecode(saved) as Map<String, dynamic>;
      if (DateTime.parse(record['expiresAt'] as String)
          .isBefore(DateTime.now().toUtc())) {
        await _clear();
        return;
      }
      _cookie = record['cookie'] as String;
    } on FormatException {
      await _clear();
      return;
    } on TypeError {
      await _clear();
      return;
    }
    try {
      final result =
          await _request('GET', '/api/auth/me') as Map<String, dynamic>;
      username = result['username'] as String;
      _csrf = result['csrfToken'] as String;
      sessionError = null;
      _notify();
    } on ApiError catch (error) {
      if (error.status != 401) rethrow;
    }
  }

  Future<void> login(String username, String password) async {
    final response = await _send(
      http.Request('POST', baseUri.resolve('/api/auth/login'))
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode({
          'username': username.trim(),
          'password': password,
        }),
    );
    final result =
        await _decode(response, '/api/auth/login') as Map<String, dynamic>;
    final setCookie = response.headers['set-cookie'];
    final match = setCookie == null
        ? null
        : RegExp(r'(?:^|,\s*)warehouse_session=([^;\s,]+)')
              .firstMatch(setCookie);
    if (match == null ||
        result['csrfToken'] is! String ||
        result['username'] is! String) {
      throw const ApiError(
        'The server returned an invalid login response.',
        code: 'INVALID_RESPONSE',
      );
    }
    _cookie = 'warehouse_session=${match.group(1)}';
    _csrf = result['csrfToken'] as String;
    final maxAge =
        int.tryParse(
          RegExp(r'[Mm]ax-[Aa]ge=(\d+)').firstMatch(setCookie!)?.group(1) ?? '',
        ) ??
        43200;
    try {
      await _store.write(
        jsonEncode({
          'cookie': _cookie,
          'expiresAt': DateTime.now()
              .toUtc()
              .add(Duration(seconds: maxAge))
              .toIso8601String(),
        }),
      );
    } catch (_) {
      // Revoke a session if secure persistence failed, rather than silently
      // pretending a device login was stored successfully.
      try {
        await _request('POST', '/api/auth/logout');
      } catch (_) {
        /* Best effort. */
      }
      _cookie = _csrf = null;
      throw const ApiError(
        'Could not securely store your session. Please try again.',
        code: 'SESSION_STORAGE_ERROR',
      );
    }
    this.username = result['username'] as String;
    sessionError = null;
    _notify();
  }

  Future<void> logout() async {
    await _request('POST', '/api/auth/logout');
    await _clear();
  }

  Future<void> _clear({ApiError? error}) async {
    _cookie = _csrf = username = null;
    _photos.clear();
    sessionError = error;
    try {
      await _store.clear();
    } finally {
      _notify();
    }
  }

  Future<http.Response> _send(http.BaseRequest request) async {
    request.headers.addAll(photoHeaders);
    if (!['GET', 'HEAD'].contains(request.method)) {
      request.headers['X-Warehouse-Request'] = 'true';
      if (_csrf != null) request.headers['X-CSRF-Token'] = _csrf!;
    }
    request.followRedirects = false;
    try {
      final response = await _client
          .send(request)
          .timeout(const Duration(seconds: 45));
      return await http.Response.fromStream(response)
          .timeout(const Duration(seconds: 45));
    } on TimeoutException {
      throw const ApiError(
        'The server took too long to respond. Please try again.',
        code: 'NETWORK_ERROR',
      );
    } on http.ClientException {
      throw const ApiError(
        'Check your network connection and make sure the server is running, then try again.',
        code: 'NETWORK_ERROR',
      );
    }
  }

  Future<dynamic> _decode(http.Response response, String path) async {
    if (response.statusCode == 204) return null;
    dynamic data;
    try {
      data = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw ApiError(
        'The server returned an unexpected response. Please try again.',
        code: 'INVALID_RESPONSE',
        status: response.statusCode,
        requestId: response.headers['x-request-id'],
      );
    }
    if (response.statusCode >= 400 ||
        response.statusCode < 200 ||
        response.statusCode >= 300) {
      final body = data is Map ? data['error'] : null;
      final rawFields = body is Map ? body['fields'] : null;
      final error = ApiError(
        body is Map && body['message'] is String
            ? body['message'] as String
            : 'The request failed. Please try again.',
        status: response.statusCode,
        code: body is Map && body['code'] is String
            ? body['code'] as String
            : 'HTTP_ERROR',
        fields: rawFields is Map
            ? {
                for (final entry in rawFields.entries)
                  if (entry.key is String && entry.value is String)
                    entry.key as String: entry.value as String,
              }
            : {},
        requestId: body is Map && body['requestId'] is String
            ? body['requestId'] as String
            : response.headers['x-request-id'],
        retryAfter: int.tryParse(response.headers['retry-after'] ?? ''),
      );
      if (error.status == 401 && path != '/api/auth/login') {
        await _clear(error: error);
      }
      throw error;
    }
    return data;
  }

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, String>? query,
  }) async {
    final uri = baseUri.resolve(path).replace(queryParameters: query);
    final response = await _send(http.Request(method, uri));
    return _decode(response, path);
  }

  Future<AssetPage> listAssets({
    String query = '',
    String category = '',
    String sort = 'newest',
    int page = 1,
  }) async {
    final json = await _request(
      'GET',
      '/api/assets',
      query: {
        'q': query,
        'category': category,
        'sort': sort,
        'page': '$page',
        'limit': '12',
      },
    );
    return _parse(() => AssetPage.fromJson(json as Map<String, dynamic>));
  }

  Future<Asset> getAsset(int id) async {
    final json = await _request('GET', '/api/assets/$id');
    return _parse(() => Asset.fromJson(json as Map<String, dynamic>));
  }

  T _parse<T>(T Function() parse) {
    try {
      return parse();
    } on FormatException {
      throw const ApiError(
        'The server returned an invalid record.',
        code: 'INVALID_RESPONSE',
      );
    } on TypeError {
      throw const ApiError(
        'The server returned an invalid record.',
        code: 'INVALID_RESPONSE',
      );
    }
  }

  Future<Asset> saveAsset({
    int? id,
    required String assetId,
    required String category,
    Uint8List? photo,
    String filename = 'asset.jpg',
  }) async {
    final path = id == null ? '/api/assets' : '/api/assets/$id';
    final request = http.MultipartRequest(
      id == null ? 'POST' : 'PUT',
      baseUri.resolve(path),
    )..fields.addAll({'assetId': assetId.trim(), 'category': category.trim()});
    if (photo != null) {
      request.files.add(
        http.MultipartFile.fromBytes('photo', photo, filename: filename),
      );
    }
    final json = await _decode(await _send(request), path);
    return _parse(() => Asset.fromJson(json as Map<String, dynamic>));
  }

  Future<Uint8List> loadPhoto(String path) {
    if (_photos.length >= 48 && !_photos.containsKey(path)) {
      _photos.remove(_photos.keys.first);
    }
    return _photos.putIfAbsent(path, () async {
      try {
        final response = await _send(http.Request('GET', photoUri(path)));
        if (response.statusCode != 200) await _decode(response, path);
        if (response.statusCode != 200 ||
            !(response.headers['content-type'] ?? '').startsWith('image/')) {
          throw const ApiError(
            'The photograph could not be loaded.',
            code: 'INVALID_RESPONSE',
          );
        }
        return response.bodyBytes;
      } catch (_) {
        _photos.remove(path);
        rethrow;
      }
    });
  }

  void clearPhotoCache() {
    _photos.clear();
  }

  Future<void> deleteAsset(int id) async {
    await _request('DELETE', '/api/assets/$id');
  }

  @override
  void dispose() {
    _disposed = true;
    _client.close();
    super.dispose();
  }
}
