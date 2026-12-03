import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_login/api_client.dart';
import 'package:flutter_login/user/directory_page.dart';
import 'package:flutter_login/user/listing_detail_page.dart';
import 'package:flutter_login/user/marketplace_api.dart';
import 'package:flutter_login/user/offer_detail_page.dart';
import 'package:flutter_login/user/orders_page.dart';
import 'package:flutter_login/user/promotions_page.dart';
import 'package:flutter_login/user/store_catalog.dart';
import 'package:flutter_login/user/store_detail_page.dart';
import 'package:flutter_login/user/workspace.dart';

const primary = StoreProduct(id: 1, name: 'Үндсэн бараа', price: 10000);
const other = StoreProduct(id: 2, name: 'Бусад бараа', price: 20000);
const shop = MapStore(
  id: 1,
  name: 'Манай дэлгүүр',
  category: 'Хувцас',
  address: 'ДЭЛГҮҮРИЙН ҮНДСЭН ХАЯГ',
  products: [primary, other],
);

http.Response reply(dynamic data) => http.Response(
  jsonEncode(data),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
ApiClient client(Future<http.Response> Function(http.Request) handler) =>
    ApiClient(client: MockClient(handler), persistSession: false)
      ..token = 'test';
StoreRepository repository() =>
    StoreRepository(client: MockClient((_) async => reply([])));

Map<String, dynamic> offer(
  int id,
  String name, {
  bool vip = false,
  int recent = 0,
}) => {
  'id': id,
  'organization': 1,
  'name': name,
  'price': '10000',
  'kind': 'product',
  'organization_name': 'Манай дэлгүүр',
  'organization_address': shop.address,
  'is_vip': vip,
  'recent_orders': recent,
};

Map<String, dynamic> directory({
  List<Map<String, dynamic>> stores = const [],
  List<Map<String, dynamic>> products = const [],
  List<Map<String, dynamic>> vip = const [],
  List<Map<String, dynamic>> trending = const [],
  List<Map<String, dynamic>> fresh = const [],
}) => {
  'organizations': stores,
  'products': products,
  'services': [],
  'listings': [],
  'total': stores.length + products.length,
  'counts': {
    'organizations': stores.length,
    'products': products.length,
    'services': 0,
    'listings': 0,
  },
  'has_more': false,
  'home_vip': vip,
  'home_trending': trending,
  'home_new': fresh,
  'restaurants': [],
};

Future<void> phone(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(375, 812);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> reveal(WidgetTester tester, Finder finder) async {
  final scroll = find.byType(Scrollable).first;
  if (finder.evaluate().isEmpty) {
    await tester.drag(scroll, const Offset(0, 10000));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(finder, 200, scrollable: scroll);
  } else {
    await tester.ensureVisible(finder);
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'An offer exposes the primary shop address and opens all of its products',
    (tester) async {
      await phone(tester);
      ApiClient.instance = client((_) async => reply([]));
      final repo = repository();
      await tester.pumpWidget(
        MaterialApp(
          home: OfferDetailPage(
            store: shop,
            product: primary,
            repository: repo,
          ),
        ),
      );
      final link = find.byKey(const ValueKey('offer-store-link'));
      await reveal(tester, link);
      expect(
        find.text('Дэлгүүрийн үндсэн хаяг: ${shop.address}'),
        findsOneWidget,
      );
      await tester.tap(link);
      await tester.pumpAndSettle();
      await reveal(tester, find.text(other.name));
      expect(find.text(primary.name), findsOneWidget);
      expect(find.text(other.name), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      repo.dispose();
    },
  );

  testWidgets('A personal ad links to the sellers other public ads', (
    tester,
  ) async {
    await phone(tester);
    final first = Listing(
      id: '1',
      title: 'Эхний зар',
      category: 'Хувцас',
      price: 10000,
      address: 'Зарын хаяг',
      description: 'Тайлбар',
      owner: 'Бат',
      latitude: 47.9,
      longitude: 106.9,
      sellerId: 10,
    );
    final second = Listing(
      id: '2',
      title: 'Худалдагчийн өөр зар',
      category: 'Хувцас',
      price: 20000,
      address: 'Хаяг',
      description: 'Тайлбар',
      owner: 'Бат',
      latitude: 47.9,
      longitude: 106.9,
      sellerId: 10,
    );
    final api = client(
      (request) async => reply({
        'id': 10,
        'name': 'Бат',
        'organization': null,
        'listings': [first.toJson(), second.toJson()],
      }),
    );
    ApiClient.instance = api;
    final workspace = UserWorkspace(account: 'test', api: api);
    final repo = repository();
    await tester.pumpWidget(
      MaterialApp(
        home: ListingDetailPage(
          listing: first,
          workspace: workspace,
          repository: repo,
        ),
      ),
    );
    final link = find.byKey(const ValueKey('listing-store-link'));
    await reveal(tester, link);
    await tester.tap(link);
    await tester.pumpAndSettle();
    await reveal(tester, find.text(second.title));
    expect(find.text('Бат · Хувийн дэлгүүр'), findsOneWidget);
    expect(find.text(second.title), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    workspace.dispose();
    repo.dispose();
  });

  testWidgets(
    'Home places paid VIP before trending and fresh offers without duplicate cards',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 3000);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final vip = offer(1, 'VIP бараа', vip: true),
          trending = offer(2, 'Тренд бараа', recent: 3),
          fresh = offer(3, 'Шинэ бараа');
      final api = client(
        (_) async => reply(
          directory(
            products: [vip, trending, fresh],
            vip: [vip],
            trending: [trending],
            fresh: [fresh],
          ),
        ),
      );
      ApiClient.instance = api;
      final workspace = UserWorkspace(account: 'test', api: api);
      final repo = repository();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DirectoryPage(
              workspace: workspace,
              repository: repo,
              onOpen: (_) {},
              onMap: () {},
              onOrders: () {},
              onBusiness: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('VIP бараа'), findsOneWidget);
      expect(find.text('Тренд бараа'), findsOneWidget);
      expect(find.text('Шинэ бараа'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('VIP бараа')).dy,
        lessThan(tester.getTopLeft(find.text('Тренд бараа')).dy),
      );
      expect(
        tester.getTopLeft(find.text('Тренд бараа')).dy,
        lessThan(tester.getTopLeft(find.text('Шинэ бараа')).dy),
      );
      expect(find.text('VIP · Төлбөртэй'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      workspace.dispose();
      repo.dispose();
    },
  );

  testWidgets(
    'A restaurant owner can add menu items directly from the public storefront',
    (tester) async {
      await phone(tester);
      ApiClient.instance = client((_) async => reply([]))..organizationId = 9;
      final repo = repository();
      await tester.pumpWidget(
        MaterialApp(
          home: StoreDetailPage(
            store: const MapStore(
              id: 9,
              name: 'Манай кафе',
              category: 'Хоол',
              address: 'Кафены хаяг',
              kind: 'food',
            ),
            repository: repo,
            distanceLabel: '',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Хоол нэмэх'));
      await tester.pumpAndSettle();
      expect(find.text('Менюд хоол нэмэх'), findsOneWidget);
      expect(find.text('Хоол / ундаа'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      repo.dispose();
    },
  );

  testWidgets(
    'VIP payment uses the platform endpoints and waits for server verification',
    (tester) async {
      await phone(tester);
      bool paid = false;
      final paths = <String>[];
      final api = MarketplaceApi(
        client: client((request) async {
          paths.add(request.url.path);
          if (request.url.path.endsWith('/payment/'))
            return reply({'paid': paid});
          return reply({
            'paid': false,
            'qr_image': 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aD1sAAAAASUVORK5CYII=',
            'qr_text': 'QR',
            'urls': [],
          });
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: PaymentPage(
            promotion: true,
            api: api,
            order: {
              'id': 5,
              'reference': 'VIP-5',
              'organization_name': 'Платформ',
              'product_name': 'VIP бараа',
              'total_price': '20000',
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      final check = find.text('Төлбөр шалгах');
      await reveal(tester, check);
      await tester.tap(check);
      await tester.pumpAndSettle();
      expect(find.text('Төлбөр баталгаажлаа'), findsNothing);
      paid = true;
      await tester.tap(check);
      await tester.pumpAndSettle();
      expect(find.text('Төлбөр баталгаажлаа'), findsOneWidget);
      expect(
        paths.every((path) => path.startsWith('/api/business/promotions/5/')),
        isTrue,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'VIP purchases stay disabled until platform payment configuration is ready',
    (tester) async {
      await phone(tester);
      final api = MarketplaceApi(
        client: client(
          (_) async => reply({
            'plans': [
              {
                'id': 1,
                'name': 'Долоо хоног',
                'price': '20000',
                'duration_days': 7,
              },
            ],
            'promotions': [],
            'qpay_ready': false,
          }),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: PromotionsPage(
            api: api,
            offers: [
              {'id': 1, 'name': 'Бараа', 'is_active': true},
            ],
            initialProduct: 1,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('QPay холболт хараахан бэлэн'),
        findsOneWidget,
      );
      await reveal(
        tester,
        find.widgetWithText(FilledButton, 'VIP багц сонгох'),
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'VIP багц сонгох'),
            )
            .onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
