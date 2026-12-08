import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zeelinks_warehouse/data/api.dart';

class MemoryStore implements SessionStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String value) async {
    this.value = value;
  }

  @override
  Future<void> clear() async {
    value = null;
  }
}

final asset = {
  'id': 1,
  'assetId': 'WH-001',
  'category': 'Tools',
  'photoUrl': '/uploads/photo.jpg',
  'createdAt': '2026-12-08T10:00:00Z',
  'source': 'manual',
};
http.Response session() => http.Response(
  jsonEncode({'username': 'operator', 'csrfToken': 'csrf-test'}),
  200,
  headers: {
    'set-cookie': 'warehouse_session=test-token; HttpOnly; Secure; Max-Age=43200; SameSite=strict',
  },
);
http.Response errorResponse(
  int status,
  String code, {
  Map<String, String> fields = const {},
}) => http.Response(
  jsonEncode({
    'error': {
      'code': code,
      'message': 'Error message',
      'fields': fields,
      'requestId': 'request-test',
    },
  }),
  status,
);

void main() {
  test('uses Railway backend by default', () {
    final api = WarehouseApi(store: MemoryStore());
    expect(api.baseUri.origin, 'https://zeelinks-warehouse.up.railway.app');
    api.dispose();
  });
  test(
    'login saves only session cookie and sends credentials with login header',
    () async {
      final store = MemoryStore();
      final api = WarehouseApi(
        store: store,
        client: MockClient((request) async {
          expect(request.url.path, '/api/auth/login');
          expect(request.headers['X-Warehouse-Request'], 'true');
          expect(jsonDecode(request.body), {
            'username': 'operator',
            'password': 'my-password',
          });
          return session();
        }),
      );
      await api.login(' operator ', 'my-password');
      expect(api.username, 'operator');
      expect(api.photoHeaders, {'Cookie': 'warehouse_session=test-token'});
      expect(store.value, isNot(contains('my-password')));
      expect(store.value, isNot(contains('csrf-test')));
      api.dispose();
    },
  );
  test('restores a stored session and reacquires CSRF token', () async {
    final store = MemoryStore()
      ..value = jsonEncode({
        'cookie': 'warehouse_session=existing',
        'expiresAt': DateTime.now()
            .toUtc()
            .add(const Duration(hours: 1))
            .toIso8601String(),
      });
    final api = WarehouseApi(
      store: store,
      client: MockClient((request) async {
        if (request.url.path == '/api/auth/me') {
          expect(request.headers['Cookie'], 'warehouse_session=existing');
          return http.Response(
            jsonEncode({'username': 'operator', 'csrfToken': 'restored-csrf'}),
            200,
          );
        }
        expect(request.headers['X-CSRF-Token'], 'restored-csrf');
        return http.Response('', 204);
      }),
    );
    await api.restore();
    expect(api.username, 'operator');
    await api.deleteAsset(1);
    api.dispose();
  });
  test('expired local session is deleted without a network request', () async {
    final store = MemoryStore()
      ..value = jsonEncode({
        'cookie': 'warehouse_session=expired',
        'expiresAt': DateTime.now()
            .toUtc()
            .subtract(const Duration(hours: 1))
            .toIso8601String(),
      });
    final api = WarehouseApi(
      store: store,
      client: MockClient((_) async => throw StateError('must not send')),
    );
    await api.restore();
    expect(store.value, isNull);
    expect(api.username, isNull);
    api.dispose();
  });
  test(
    'server expiry clears secure storage and notifies the auth gate',
    () async {
      final store = MemoryStore();
      final api = WarehouseApi(
        store: store,
        client: MockClient(
          (request) async => request.url.path == '/api/auth/login'
              ? session()
              : errorResponse(401, 'SESSION_EXPIRED'),
        ),
      );
      await api.login('operator', 'password');
      var notified = false;
      api.addListener(() => notified = true);
      await expectLater(
        api.listAssets(),
        throwsA(
          isA<ApiError>().having((e) => e.code, 'code', 'SESSION_EXPIRED'),
        ),
      );
      expect(notified, isTrue);
      expect(api.username, isNull);
      expect(store.value, isNull);
      api.dispose();
    },
  );
  test('invalid credentials do not discard another valid session', () async {
    var loggedIn = false;
    final api = WarehouseApi(
      store: MemoryStore(),
      client: MockClient((_) async {
        if (!loggedIn) {
          loggedIn = true;
          return session();
        }
        return errorResponse(401, 'INVALID_CREDENTIALS');
      }),
    );
    await api.login('operator', 'password');
    await expectLater(api.login('operator', 'wrong'), throwsA(isA<ApiError>()));
    expect(api.username, 'operator');
    api.dispose();
  });
  test(
    'multipart creation and edits send cookies, CSRF, and optional photo',
    () async {
      final requests = <http.Request>[];
      final api = WarehouseApi(
        store: MemoryStore(),
        client: MockClient((request) async {
          if (request.url.path == '/api/auth/login') return session();
          requests.add(request);
          expect(request.headers['Cookie'], 'warehouse_session=test-token');
          expect(request.headers['X-CSRF-Token'], 'csrf-test');
          return http.Response(
            jsonEncode(asset),
            request.method == 'POST' ? 201 : 200,
          );
        }),
      );
      await api.login('operator', 'password');
      await api.saveAsset(
        assetId: 'WH-001',
        category: 'Tools',
        photo: Uint8List.fromList([1, 2, 3]),
        filename: 'photo.png',
      );
      await api.saveAsset(id: 1, assetId: 'WH-EDITED', category: 'Equipment');
      expect(requests[0].body, contains('filename="photo.png"'));
      expect(requests[0].body, contains('WH-001'));
      expect(requests[1].method, 'PUT');
      expect(requests[1].body, isNot(contains('filename=')));
      api.dispose();
    },
  );
  test(
    'search parameters are escaped and pagination stays server-side',
    () async {
      final api = WarehouseApi(
        store: MemoryStore(),
        client: MockClient((request) async {
          expect(request.url.queryParameters, {
            'q': 'WH/&?',
            'category': 'Tools & Parts',
            'sort': 'oldest',
            'page': '2',
            'limit': '12',
          });
          return http.Response(
            jsonEncode({
              'items': [asset],
              'total': 13,
              'page': 2,
              'limit': 12,
              'totalPages': 2,
              'stats': {
                'totalAssets': 13,
                'totalCategories': 1,
                'addedToday': 2,
              },
              'categories': [
                {'category': 'Tools', 'count': 13},
              ],
            }),
            200,
          );
        }),
      );
      final result = await api.listAssets(
        query: 'WH/&?',
        category: 'Tools & Parts',
        sort: 'oldest',
        page: 2,
      );
      expect(result.items.first.assetId, 'WH-001');
      expect(result.totalPages, 2);
      api.dispose();
    },
  );
  test(
    'field errors, request reference, and retry delay survive decoding',
    () async {
      final api = WarehouseApi(
        store: MemoryStore(),
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'error': {
                'code': 'ASSET_ID_EXISTS',
                'message': 'Choose a unique ID.',
                'fields': {'assetId': 'Already used.'},
                'requestId': 'reference',
              },
            }),
            409,
            headers: {'retry-after': '900'},
          ),
        ),
      );
      await expectLater(
        api.saveAsset(assetId: 'WH-001', category: 'Tools'),
        throwsA(
          isA<ApiError>()
              .having((e) => e.fields['assetId'], 'field', 'Already used.')
              .having((e) => e.requestId, 'reference', 'reference')
              .having((e) => e.retryAfter, 'retry', 900),
        ),
      );
      api.dispose();
    },
  );
  test('network and invalid JSON errors are readable', () async {
    final api = WarehouseApi(
      store: MemoryStore(),
      client: MockClient((_) async => throw http.ClientException('offline')),
    );
    await expectLater(
      api.listAssets(),
      throwsA(isA<ApiError>().having((e) => e.code, 'code', 'NETWORK_ERROR')),
    );
    api.dispose();
    final invalid = WarehouseApi(
      store: MemoryStore(),
      client: MockClient(
        (_) async => http.Response('<html>proxy failure</html>', 502),
      ),
    );
    await expectLater(
      invalid.listAssets(),
      throwsA(
        isA<ApiError>().having((e) => e.code, 'code', 'INVALID_RESPONSE'),
      ),
    );
    invalid.dispose();
  });
  test(
    'photos require session cookie and never allow another origin',
    () async {
      final api = WarehouseApi(
        store: MemoryStore(),
        client: MockClient((request) async {
          if (request.url.path == '/api/auth/login') return session();
          expect(request.headers['Cookie'], 'warehouse_session=test-token');
          expect(request.followRedirects, isFalse);
          return http.Response.bytes(
            [1, 2, 3],
            200,
            headers: {'content-type': 'image/jpeg'},
          );
        }),
      );
      await api.login('operator', 'password');
      expect(await api.loadPhoto('/uploads/photo.jpg'), [1, 2, 3]);
      expect(
        () => api.photoUri('https://other.example/uploads/photo.jpg'),
        throwsA(isA<ApiError>()),
      );
      api.dispose();
    },
  );
  test(
    'logout accepts 204, revokes locally, and clears stored credentials',
    () async {
      final store = MemoryStore();
      final api = WarehouseApi(
        store: store,
        client: MockClient((request) async {
          if (request.url.path == '/api/auth/login') return session();
          expect(request.method, 'POST');
          expect(request.headers['X-CSRF-Token'], 'csrf-test');
          return http.Response('', 204);
        }),
      );
      await api.login('operator', 'password');
      await api.logout();
      expect(api.username, isNull);
      expect(api.photoHeaders, isEmpty);
      expect(store.value, isNull);
      api.dispose();
    },
  );
}
