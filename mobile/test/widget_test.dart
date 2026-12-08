import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zeelinks_warehouse/data/api.dart';
import 'package:zeelinks_warehouse/data/models.dart';
import 'package:zeelinks_warehouse/main.dart';
import 'package:zeelinks_warehouse/ui/asset_dialogs.dart';
import 'package:zeelinks_warehouse/ui/common.dart';

import 'api_test.dart' show MemoryStore, asset, session, errorResponse;

final page = {
  'items': [asset],
  'total': 1,
  'page': 1,
  'limit': 12,
  'totalPages': 1,
  'stats': {'totalAssets': 1, 'totalCategories': 1, 'addedToday': 1},
  'categories': [
    {'category': 'Tools', 'count': 1},
  ],
};
final pixel = File('../docs/demo/tools.jpg').readAsBytesSync();
final screenshotKey = GlobalKey();

Future<void> capture(WidgetTester tester, String name) async {
  if (!const bool.fromEnvironment('CAPTURE_SCREENSHOTS')) return;
  await tester.pumpAndSettle();
  final images = tester
      .widgetList<Image>(find.byType(Image))
      .map((image) => image.image)
      .toList();
  await tester.runAsync(() async {
    await Future.wait(
      images.map(
        (image) => precacheImage(image, screenshotKey.currentContext!),
      ),
    );
  });
  await tester.pumpAndSettle();
  await tester.runAsync(() async {
    final boundary =
        screenshotKey.currentContext!.findRenderObject()
            as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory('screenshots').create(recursive: true);
    await File('screenshots/$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

Future<void> size(
  WidgetTester tester, {
  double width = 390,
  double height = 844,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget app(WarehouseApi api) => RepaintBoundary(
  key: screenshotKey,
  child: WarehouseApp(api: api),
);
Future<WarehouseApi> authenticated({
  Future<http.Response> Function(http.Request)? override,
}) async {
  final api = WarehouseApi(
    store: MemoryStore(),
    client: MockClient((request) async {
      final replacement = override;
      if (request.url.path == '/api/auth/login' ||
          request.url.path == '/api/auth/me') {
        return session();
      }
      if (replacement != null) return replacement(request);
      if (request.url.path.startsWith('/uploads/')) {
        return http.Response.bytes(
          pixel,
          200,
          headers: {'content-type': 'image/png'},
        );
      }
      if (request.url.path == '/api/assets/1') {
        return http.Response(jsonEncode(asset), 200);
      }
      return http.Response(jsonEncode(page), 200);
    }),
  );
  await api.login('operator', 'password');
  return api;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final font = FontLoader('DM Sans')
      ..addFont(rootBundle.load('assets/DMSans.ttf'));
    await font.load();
    final icons = FontLoader('Lucide')
      ..addFont(rootBundle.load('assets/lucide.ttf'));
    await icons.load();
  });
  testWidgets(
    'login matches branding, retains inputs, and shows error references',
    (tester) async {
      await size(tester);
      final api = WarehouseApi(
        store: MemoryStore(),
        client: MockClient(
          (_) async => errorResponse(401, 'INVALID_CREDENTIALS'),
        ),
      );
      await tester.pumpWidget(app(api));
      await tester.pumpAndSettle();
      expect(find.text('Zee links'), findsOneWidget);
      expect(find.text('Warehouse'), findsOneWidget);
      expect(find.text('Use your warehouse operator account.'), findsOneWidget);
      await capture(tester, 'login');
      await tester.enterText(find.byKey(const Key('username')), 'operator');
      await tester.enterText(find.byKey(const Key('password')), 'wrong');
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();
      expect(find.text('Error message'), findsOneWidget);
      expect(find.text('Request reference: request-test'), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('username')))
            .controller!
            .text,
        'operator',
      );
      expect(api.username, isNull);
      await tester.pumpWidget(const SizedBox());
      api.dispose();
    },
  );
  testWidgets(
    'dashboard has summary, grid/list, debounced search, and details',
    (tester) async {
      await size(tester);
      final requests = <http.Request>[];
      final api = await authenticated(
        override: (request) async {
          requests.add(request);
          if (request.url.path.startsWith('/uploads/')) {
            return http.Response.bytes(
              pixel,
              200,
              headers: {'content-type': 'image/png'},
            );
          }
          if (request.url.path == '/api/assets/1') {
            return http.Response(jsonEncode(asset), 200);
          }
          return http.Response(jsonEncode(page), 200);
        },
      );
      await tester.pumpWidget(app(api));
      await tester.pumpAndSettle();
      expect(find.text('Total assets'), findsOneWidget);
      expect(find.text('All assets'), findsOneWidget);
      expect(find.text('WH-001'), findsOneWidget);
      await capture(tester, 'dashboard');
      await tester.enterText(find.byKey(const Key('asset-search')), 'WH-');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(requests.last.url.queryParameters['q'], 'WH-');
      await tester.tap(find.byTooltip('List view'));
      await tester.pumpAndSettle();
      expect(find.byType(DataTable), findsOneWidget);
      await tester.tap(find.byTooltip('Grid view'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('WH-001'));
      await tester.pumpAndSettle();
      expect(find.text('Registration details and photograph.'), findsOneWidget);
      expect(find.text('Manual entry'), findsOneWidget);
      await capture(tester, 'asset-detail');
      await tester.pumpWidget(const SizedBox());
      api.dispose();
    },
  );
  testWidgets('dashboard renders on a narrow phone without overflow', (
    tester,
  ) async {
    await size(tester, width: 320, height: 700);
    final api = await authenticated();
    await tester.pumpWidget(app(api));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Zee links'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    api.dispose();
  });
  testWidgets('phone header, stats and FAB accommodate enlarged system text', (
    tester,
  ) async {
    await size(tester, width: 360, height: 800);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final api = await authenticated();
    await tester.pumpWidget(app(api));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Sign out'), findsNothing);
    expect(find.byKey(const Key('add-asset-fab')), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const Key('asset-summary'))).height,
      lessThan(200),
    );
    await capture(tester, 'dashboard-large-text');
    await tester.tap(find.byKey(const Key('add-asset-fab')));
    await tester.pumpAndSettle();
    expect(find.byType(AssetFormDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Close dialog'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Account menu'));
    await tester.pumpAndSettle();
    expect(find.text('Sign out'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    api.dispose();
  });
  testWidgets('selected category survives removal by another operator', (
    tester,
  ) async {
    await size(tester);
    final api = await authenticated(
      override: (request) async {
        if (request.url.queryParameters['category'] == 'Tools') {
          return http.Response(
            jsonEncode({...page, 'items': [], 'total': 0, 'categories': []}),
            200,
          );
        }
        return http.Response(jsonEncode(page), 200);
      },
    );
    await tester.pumpWidget(app(api));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All categories'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tools (1)').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Tools (0)'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    api.dispose();
  });
  testWidgets(
    'asset form keeps ID, custom category, and existing photo when an edit fails',
    (tester) async {
      await size(tester);
      final api = await authenticated(
        override: (request) async {
          if (request.url.path.startsWith('/uploads/')) {
            return http.Response.bytes(
              pixel,
              200,
              headers: {'content-type': 'image/png'},
            );
          }
          return errorResponse(
            409,
            'ASSET_ID_EXISTS',
            fields: {'assetId': 'Choose a unique Asset ID.'},
          );
        },
      );
      await tester.pumpWidget(
        RepaintBoundary(
          key: screenshotKey,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: warehouseTheme(),
            home: Scaffold(
              body: AssetFormDialog(
                api: api,
                categories: const ['Tools'],
                asset: Asset.fromJson(asset),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await capture(tester, 'asset-form');
      await tester.enterText(find.byKey(const Key('asset-id')), 'DUPLICATE');
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Save changes'),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save changes'));
      await tester.pumpAndSettle();
      expect(find.text('Choose a unique Asset ID.'), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('asset-id')))
            .controller!
            .text,
        'DUPLICATE',
      );
      expect(find.byType(AssetFormDialog), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      api.dispose();
    },
  );
  testWidgets(
    'canceling deletion sends no request; explicit deletion can be retried',
    (tester) async {
      await size(tester);
      var deletes = 0;
      final api = await authenticated(
        override: (request) async {
          if (request.method == 'DELETE') {
            deletes++;
            return deletes == 1
                ? errorResponse(500, 'INTERNAL_ERROR')
                : http.Response('', 204);
          }
          return http.Response(jsonEncode(page), 200);
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: warehouseTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                child: const Text('Open'),
                onPressed: () => showDialog<bool>(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) =>
                      DeleteAssetDialog(api: api, asset: Asset.fromJson(asset)),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Delete asset?'), findsOneWidget);
      expect(deletes, 0);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(deletes, 0);
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete asset'));
      await tester.pumpAndSettle();
      expect(find.text('Error message'), findsOneWidget);
      expect(find.byType(DeleteAssetDialog), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete asset'));
      await tester.pumpAndSettle();
      expect(deletes, 2);
      expect(find.byType(DeleteAssetDialog), findsNothing);
      await tester.pumpWidget(const SizedBox());
      api.dispose();
    },
  );
  testWidgets('expired session closes a detail dialog and returns to login', (
    tester,
  ) async {
    await size(tester);
    final api = await authenticated(
      override: (request) async {
        if (request.url.path.startsWith('/uploads/')) {
          return http.Response.bytes(
            pixel,
            200,
            headers: {'content-type': 'image/png'},
          );
        }
        if (request.url.path == '/api/assets/1') {
          return errorResponse(401, 'SESSION_EXPIRED');
        }
        return http.Response(jsonEncode(page), 200);
      },
    );
    await tester.pumpWidget(app(api));
    await tester.pumpAndSettle();
    await tester.tap(find.text('WH-001'));
    await tester.pumpAndSettle();
    expect(find.byType(AssetDetailDialog), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
    expect(find.text('Error message'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    api.dispose();
  });
}
