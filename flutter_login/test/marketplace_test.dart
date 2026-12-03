import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_login/api_client.dart';
import 'package:flutter_login/user/business_page.dart';
import 'package:flutter_login/user/marketplace_api.dart';
import 'package:flutter_login/user/orders_page.dart';
import 'package:flutter_login/user/store_catalog.dart';

import 'support/photo_picker.dart';

http.Response response(dynamic data, [int status = 200]) => http.Response(
  jsonEncode(data),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
MarketplaceApi fake(Future<http.Response> Function(http.Request) handle) =>
    MarketplaceApi(
      client: ApiClient(client: MockClient(handle), persistSession: false)
        ..token = 'test',
    );
const store = MapStore(
  id: 1,
  name: 'Засвар',
  category: 'Үйлчилгээ',
  address: 'Баянзүрх',
);
const goods = StoreProduct(id: 2, name: 'Цэнэглэгч', price: 10000);
const service = StoreProduct(
  id: 3,
  name: 'Оношилгоо',
  price: 20000,
  kind: 'service',
  durationMinutes: 30,
);

Map<String, dynamic> order({
  String status = 'pending',
  String payment = 'unpaid',
  bool provider = false,
}) => {
  'id': 1,
  'reference': 'HW-000001',
  'product_name': 'Цэнэглэгч',
  'organization_name': 'Засвар',
  'organization_phone': '99112233',
  'organization_address': 'Баянзүрх',
  'customer_name': 'Бат',
  'total_price': '10000',
  'quantity': 1,
  'status': status,
  'payment_status': payment,
  'is_provider': provider,
  'created_at': '2026-12-01T10:00:00Z',
  'scheduled_for': null,
  'contact_phone': '88112233',
  'address': '',
  'notes': '',
  'fulfillment': 'visit',
  'review': null,
  'can_review': false,
};

Future<void> phone(WidgetTester tester) async {
  tester.view.physicalSize = const Size(320, 740);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> reveal(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    final scrollable = find.byType(Scrollable).first;
    await tester.drag(scrollable, const Offset(0, 10000));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(finder, 250, scrollable: scrollable);
  } else {
    await tester.ensureVisible(finder);
  }
  await tester.pumpAndSettle();
}

Future<void> enter(WidgetTester tester, String label, String text) async {
  final field = find.widgetWithText(TextFormField, label);
  await reveal(tester, field);
  await tester.pumpAndSettle();
  await tester.enterText(field, text);
}

Future<void> present(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => child),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(installTestPhotoPicker);
  testWidgets(
    'A service booking requires phone and a future appointment before any request',
    (tester) async {
      await phone(tester);
      var calls = 0;
      final api = fake((request) async {
        calls++;
        return response(order(), 201);
      });
      await tester.pumpWidget(
        MaterialApp(
          home: OrderFormPage(store: store, product: service, api: api),
        ),
      );
      final submit = find.byKey(const ValueKey('order-submit'));
      await reveal(tester, submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(calls, 0);
      await enter(tester, 'Холбоо барих утас *', '99112233');
      await reveal(tester, submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(
        find.text('Үйлчлүүлэх ирээдүйн огноо, цагаа сонгоно уу.'),
        findsOneWidget,
      );
      expect(calls, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'An order remains saved if QPay is not configured, without showing a fake paid state',
    (tester) async {
      Map<String, dynamic>? submitted;
      final api = fake((request) async {
        if (request.url.path.endsWith('invoice/'))
          return response({'detail': 'QPay тохируулаагүй'}, 503);
        submitted = jsonDecode(request.body) as Map<String, dynamic>;
        return response(order(), 201);
      });
      await present(
        tester,
        OrderFormPage(store: store, product: goods, api: api),
      );
      await enter(tester, 'Холбоо барих утас *', '99112233');
      final submit = find.byKey(const ValueKey('order-submit'));
      await reveal(tester, submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.byType(PaymentPage), findsOneWidget);
      expect(find.text('QPay тохируулаагүй'), findsOneWidget);
      expect(find.text('Төлбөр баталгаажлаа'), findsNothing);
      expect(submitted!['product'], 2);
      expect(submitted!.containsKey('total_price'), isFalse);
      expect(find.textContaining('Миний захиалга'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Payment success is shown only after the server confirms it', (
    tester,
  ) async {
    var paid = false;
    final api = fake(
      (request) async => request.url.path.endsWith('payment/')
          ? response({'paid': paid})
          : response({
              'paid': false,
              'qr_image': 'aW1hZ2U=',
              'qr_text': 'TEST',
              'urls': [],
            }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: PaymentPage(order: order(), api: api),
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
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('A merchant can create a timed service on a narrow screen', (
    tester,
  ) async {
    await phone(tester);
    Map<String, dynamic>? submitted;
    final api = fake((request) async {
      if (request.url.path.endsWith('/images/'))
        return response({
          'id': 42,
          'url': 'https://images.example.test/photo.png',
        }, 201);
      submitted = jsonDecode(request.body) as Map<String, dynamic>;
      return response({'id': 3}, 201);
    });
    await present(tester, OfferFormPage(api: api, category: 'Үйлчилгээ'));
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Үйлчилгээ / цаг захиалга').last);
    await tester.pumpAndSettle();
    await enter(tester, 'Нэр *', 'Үс засах');
    await enter(tester, 'Үнэ *', '25000');
    await enter(tester, 'Үргэлжлэх хугацаа (минут) *', '45');
    final photo = find.widgetWithText(OutlinedButton, 'Зураг сонгох');
    await reveal(tester, photo);
    await tester.tap(photo);
    await tester.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, 'Хадгалах');
    await reveal(tester, save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(submitted!['kind'], 'service');
    expect(submitted!['duration_minutes'], 45);
    expect(submitted!['image'], 42);
    expect(submitted!.containsKey('organization'), isFalse);
    expect(find.text('Open'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Business registration sends its location and updates the signed-in business ID',
    (tester) async {
      Map<String, dynamic>? submitted;
      final api = fake((request) async {
        if (request.url.path.endsWith('/images/'))
          return response({
            'id': 43,
            'url': 'https://images.example.test/shop.png',
          }, 201);
        submitted = jsonDecode(request.body) as Map<String, dynamic>;
        return response({
          'organization': submitted,
          'qpay_ready': false,
          'user': {
            'id': 10,
            'name': 'Бат',
            'email': 'bat@example.com',
            'organization': 7,
          },
        }, 201);
      });
      await present(
        tester,
        BusinessFormPage(
          api: api,
          categories: const [AppCategory(name: 'Үйлчилгээ')],
        ),
      );
      await enter(tester, 'Байгууллагын нэр *', 'Манай засвар');
      await enter(tester, 'Дэлгэрэнгүй хаяг *', 'Баянзүрх 3-р хороо');
      await enter(tester, 'Холбоо барих утас *', '99112233');
      await enter(tester, 'Өргөрөг *', '47.9');
      await enter(tester, 'Уртраг *', '106.9');
      final save = find.widgetWithText(FilledButton, 'Хадгалах');
      await reveal(tester, save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(submitted, isNull);
      final logoPhoto = find.descendant(
        of: find.byKey(const ValueKey('business-logo-photo')),
        matching: find.byType(OutlinedButton),
      );
      await reveal(tester, logoPhoto);
      await tester.tap(logoPhoto);
      await tester.pumpAndSettle();
      await reveal(tester, save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(submitted!['latitude'], 47.9);
      expect(submitted!['logo_image'], 43);
      expect(api.client.organizationId, 7);
      expect(submitted!.containsKey('verification_status'), isFalse);
      expect(find.text('Open'), findsOneWidget);
    },
  );

  testWidgets('Received orders call the server to confirm then complete', (
    tester,
  ) async {
    var state = 'pending';
    final transitions = <String>[];
    final api = fake((request) async {
      if (request.method == 'PATCH') {
        state = (jsonDecode(request.body) as Map)['status'] as String;
        transitions.add(state);
        return response(order(status: state, provider: true, payment: 'paid'));
      }
      return response([order(status: state, provider: true, payment: 'paid')]);
    });
    api.client.organizationId = 1;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: OrdersPage(api: api, initialProvider: true)),
      ),
    );
    await tester.pumpAndSettle();
    await reveal(tester, find.text('Баталгаажуулах'));
    await tester.tap(find.text('Баталгаажуулах'));
    await tester.pumpAndSettle();
    await reveal(tester, find.widgetWithText(FilledButton, 'Гүйцэтгэсэн'));
    await tester.tap(find.widgetWithText(FilledButton, 'Гүйцэтгэсэн'));
    await tester.pumpAndSettle();
    expect(transitions, ['confirmed', 'completed']);
    expect(find.text('Баталгаажуулах'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'A provider rechecks an invoice using the server-confirmed state',
    (tester) async {
      var verified = false;
      final api = fake((request) async {
        if (request.url.path.endsWith('payment/'))
          return response({'paid': verified});
        return response([
          {
            ...order(provider: true, payment: verified ? 'paid' : 'unpaid'),
            'has_invoice': true,
          },
        ]);
      });
      api.client.organizationId = 1;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: OrdersPage(api: api, initialProvider: true)),
        ),
      );
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Төлбөр шалгах'));
      await tester.tap(find.text('Төлбөр шалгах'));
      await tester.pumpAndSettle();
      expect(find.text('Баталгаажуулах'), findsNothing);
      verified = true;
      await tester.tap(find.text('Төлбөр шалгах'));
      await tester.pumpAndSettle();
      expect(find.text('Баталгаажуулах'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Review errors preserve the comment, and retry sends the chosen rating',
    (tester) async {
      var fail = true;
      Map<String, dynamic>? submitted;
      final api = fake((request) async {
        submitted = jsonDecode(request.body) as Map<String, dynamic>;
        return fail
            ? response({'detail': 'Түр алдаа'}, 503)
            : response({'id': 1}, 201);
      });
      await present(
        tester,
        Scaffold(
          body: ReviewDialog(
            order: order(status: 'completed'),
            api: api,
          ),
        ),
      );
      await tester.tap(find.byTooltip('2 од'));
      await tester.enterText(
        find.widgetWithText(TextField, 'Сэтгэгдэл'),
        'Сэтгэгдэл',
      );
      await tester.tap(find.text('Нийтлэх'));
      await tester.pumpAndSettle();
      expect(find.text('Түр алдаа'), findsOneWidget);
      expect(find.text('Сэтгэгдэл'), findsWidgets);
      fail = false;
      await tester.tap(find.text('Нийтлэх'));
      await tester.pumpAndSettle();
      expect(submitted!['rating'], 2);
      expect(submitted!['text'], 'Сэтгэгдэл');
      expect(find.text('Open'), findsOneWidget);
    },
  );
}
