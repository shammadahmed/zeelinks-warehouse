import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zeelinks_warehouse/data/api.dart';

import 'api_test.dart' show MemoryStore;

const integrationUrl = String.fromEnvironment('INTEGRATION_BASE_URL');

void main() {
  test(
    'native API client completes the FastAPI/SQLite/image lifecycle',
    () async {
      final api = WarehouseApi(baseUrl: integrationUrl, store: MemoryStore());
      addTearDown(api.dispose);
      await api.login('mobile-test', 'mobile-test-password');
      final created = await api.saveAsset(
        assetId: 'FLUTTER-TEST-001',
        category: 'Tools',
        photo: await File('../docs/demo/tools.jpg').readAsBytes(),
        filename: 'tools.jpg',
      );
      expect(created.source, 'manual');
      expect(
        created.createdAt.difference(DateTime.now().toUtc()).abs(),
        lessThan(const Duration(minutes: 1)),
      );
      expect((await api.loadPhoto(created.photoUrl)).length, greaterThan(100));
      final listing = await api.listAssets(
        query: 'FLUTTER-TEST-',
        category: 'Tools',
      );
      expect(listing.items.single.id, created.id);
      await expectLater(
        api.saveAsset(
          assetId: created.assetId,
          category: 'Tools',
          photo: await File('../docs/demo/tools.jpg').readAsBytes(),
          filename: 'tools.jpg',
        ),
        throwsA(
          isA<ApiError>().having(
            (error) => error.code,
            'code',
            'ASSET_ID_EXISTS',
          ),
        ),
      );
      final edited = await api.saveAsset(
        id: created.id,
        assetId: 'FLUTTER-EDITED-001',
        category: 'Equipment',
      );
      expect(edited.createdAt, created.createdAt);
      expect(edited.photoUrl, created.photoUrl);
      final replaced = await api.saveAsset(
        id: created.id,
        assetId: edited.assetId,
        category: edited.category,
        photo: await File('../docs/demo/camera.jpg').readAsBytes(),
        filename: 'camera.jpg',
      );
      expect(replaced.photoUrl, isNot(created.photoUrl));
      api.clearPhotoCache();
      await expectLater(
        api.loadPhoto(created.photoUrl),
        throwsA(isA<ApiError>().having((e) => e.status, 'status', 404)),
      );
      await api.deleteAsset(created.id);
      await expectLater(
        api.getAsset(created.id),
        throwsA(
          isA<ApiError>().having((e) => e.code, 'code', 'ASSET_NOT_FOUND'),
        ),
      );
      await api.logout();
      expect(api.username, isNull);
    },
    skip: integrationUrl.isEmpty
        ? 'Run with INTEGRATION_BASE_URL pointing to an isolated test server.'
        : false,
  );
}
