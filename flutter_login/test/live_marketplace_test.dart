// The QPay upstream must be simulated by an isolated test server for this test.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/io_client.dart';
import 'package:flutter_login/api_client.dart';
import 'package:flutter_login/user/marketplace_api.dart';

void main() {
  const enabled = bool.fromEnvironment('RUN_LIVE_MARKETPLACE_TEST');
  test(
    'Business, search, order, verified payment and review persist through real HTTP',
    () async {
      final provider = ApiClient(
        client: IOClient(HttpClient()),
        persistSession: false,
      );
      final customer = ApiClient(
        client: IOClient(HttpClient()),
        persistSession: false,
      );
      final stranger = ApiClient(
        client: IOClient(HttpClient()),
        persistSession: false,
      );
      addTearDown(() {
        provider.dispose();
        customer.dispose();
        stranger.dispose();
      });
      final suffix = DateTime.now().microsecondsSinceEpoch;
      const password = 'Http-integration-482!';
      for (final entry in {
        provider: 'provider',
        customer: 'customer',
        stranger: 'stranger',
      }.entries) {
        final email = '${entry.value}-$suffix@example.com';
        await entry.key.register(entry.value, email, password);
        await entry.key.login(email, password);
      }
      final seller = MarketplaceApi(client: provider),
          buyer = MarketplaceApi(client: customer);
      final registered = await seller.saveBusiness({
        'name': 'Компьютер төв $suffix',
        'category': 'Компьютер, утас засвар',
        'kind': 'service',
        'address': 'Баянзүрх 3-р хороо',
        'phone': '99112233',
        'district': 'Баянзүрх',
        'latitude': 47.9,
        'longitude': 106.9,
        'description': 'HTTP test business',
      }, create: true);
      final organizationId = registered['organization']['id'] as int;
      expect(provider.organizationId, organizationId);
      await seller.saveOffer({
        'name': 'Цэнэглэгч $suffix',
        'kind': 'product',
        'price': '10000',
        'description': 'Компьютерийн цэнэглэгч',
      });
      await seller.saveOffer({
        'name': 'Оношилгоо $suffix',
        'kind': 'service',
        'price': '20000',
        'duration_minutes': 30,
      });
      final offers = await seller.offers();
      final goods = offers.firstWhere((item) => item['kind'] == 'product');
      final service = offers.firstWhere((item) => item['kind'] == 'service');
      final found = await buyer.search(
        query: 'КОМПЬЮТЕР $suffix',
        location: 'БАЯНЗҮРХ',
      );
      expect(found.stores.single.id, organizationId);
      expect(found.products.single['id'], goods['id']);
      expect(found.services.single['id'], service['id']);
      await customer.request('POST', 'listings/', {
        'title': 'Ажлын байр $suffix',
        'category': 'Ажлын байр',
        'kind': 'job',
        'negotiable': true,
        'price': null,
        'address': 'Баянзүрх',
        'description': 'Засварчин ажилд авна',
        'latitude': 47.9,
        'longitude': 106.9,
      });
      expect(
        (await buyer.search(
          query: '$suffix',
          kind: 'listings',
        )).listings.single.negotiable,
        isTrue,
      );
      final order = await buyer.createOrder({
        'product': goods['id'],
        'quantity': 2,
        'contact_phone': '88112233',
        'total_price': 1,
      });
      expect(order['total_price'], '20000');
      expect(order['payment_status'], 'unpaid');
      final id = order['id'] as int;
      final invoice = await buyer.invoice(id);
      expect(invoice['qr_image'], isNotEmpty);
      expect(await buyer.checkPayment(id), isTrue);
      expect(
        (await seller.orders(provider: true)).single['payment_status'],
        'paid',
      );
      expect(await MarketplaceApi(client: stranger).orders(), isEmpty);
      await expectLater(
        MarketplaceApi(client: stranger).checkPayment(id),
        throwsA(isA<ApiException>()),
      );
      await seller.orderStatus(id, 'confirmed');
      await seller.orderStatus(id, 'completed');
      expect((await buyer.orders()).single['can_review'], isTrue);
      await buyer.review(id, 5, 'Гүйцэтгэсэн захиалгын сэтгэгдэл');
      await expectLater(
        buyer.review(id, 1, 'Duplicate'),
        throwsA(isA<ApiException>()),
      );
      final freshStore = jsonObject(
        await customer.request('GET', 'organizations/$organizationId/'),
      );
      expect(freshStore['average_rating'], 5);
      expect(freshStore['review_count'], 1);
      expect(
        (await buyer.reviews(organizationId)).single['text'],
        'Гүйцэтгэсэн захиалгын сэтгэгдэл',
      );
      final slot = DateTime.now()
          .add(const Duration(days: 2))
          .toUtc()
          .toIso8601String();
      final booking = await buyer.createOrder({
        'product': service['id'],
        'contact_phone': '88112233',
        'scheduled_for': slot,
      });
      await expectLater(
        buyer.createOrder({
          'product': service['id'],
          'contact_phone': '88112233',
          'scheduled_for': slot,
        }),
        throwsA(isA<ApiException>()),
      );
      await buyer.orderStatus(booking['id'] as int, 'cancelled');
      await expectLater(
        provider.request('PATCH', 'business/offers/${goods['id']}/', {
          'organization': 999999,
        }),
        completes,
      );
      expect(
        (await seller.offers()).firstWhere(
          (item) => item['id'] == goods['id'],
        )['organization'],
        organizationId,
      );
      await provider.logout();
      await customer.logout();
      await stranger.logout();
    },
    skip: !enabled,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
