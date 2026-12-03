import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_login/api_client.dart';
import 'package:flutter_login/user/workspace.dart';

const sampleAd = {
  'id': 1,
  'title': 'MacBook Air M2',
  'category': 'Электрон бараа',
  'price': 2400000,
  'address': 'Улаанбаатар',
  'description': 'Тайлбар',
  'owner': 'Техно дэлгүүр',
  'latitude': 47.9185,
  'longitude': 106.9177,
  'isMine': false,
};

Listing get sampleListing =>
    Listing.fromJson(Map<String, dynamic>.from(sampleAd));

// A server fixture shared by independently constructed clients; never used by the app.
class FakeBackend {
  final requests = <http.Request>[];
  final user = <String, dynamic>{
    'id': 10,
    'name': 'Бат',
    'email': 'bat@example.com',
    'phone': '',
    'bio': '',
  };
  final ads = <Map<String, dynamic>>[Map.from(sampleAd)];
  final saved = <int>{};
  final chats = <Map<String, dynamic>>[];
  bool failWrites = false;
  final businesses = <Map<String, dynamic>>[
    {
      'id': 1,
      'name': 'Nomin Fashion',
      'category': 'Хувцас',
      'category_icon': 'checkroom',
      'address': 'Сүхбаатар дүүрэг',
      'latitude': 47.92,
      'longitude': 106.91,
      'products': [
        {
          'id': 10,
          'organization': 1,
          'name': 'Хүрэм',
          'category': 'Хувцас',
          'price': '129000',
          'in_stock': true,
          'kind': 'product',
        },
      ],
    },
    {
      'id': 2,
      'name': 'Beauty Lab',
      'category': 'Гоо сайхан',
      'category_icon': 'spa',
      'address': 'Баянзүрх дүүрэг',
      'latitude': 47.92,
      'longitude': 106.91,
      'products': [
        {
          'id': 20,
          'organization': 2,
          'name': 'Нүүрний тос',
          'category': 'Гоо сайхан',
          'price': '45000',
          'in_stock': true,
          'kind': 'product',
        },
      ],
    },
  ];

  ApiClient client({bool persist = false}) => ApiClient(
    baseUrl: 'http://localhost:8000/api/',
    persistSession: persist,
    client: MockClient((request) async {
      requests.add(request);
      final path = request.url.path.replaceFirst('/api/', '');
      if (path == 'images/' && request.method == 'POST') {
        return http.Response(
          jsonEncode({
            'id': 42,
            'url': 'https://images.example.test/photo.png',
          }),
          201,
        );
      }
      final body = request.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(request.body) as Map<String, dynamic>;
      http.Response reply(dynamic data, [int code = 200]) => http.Response(
        code == 204 ? '' : jsonEncode(data),
        code,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
      if (failWrites && request.method != 'GET')
        return reply({'detail': 'Серверийн алдаа'}, 503);
      if (path == 'auth/login/') {
        if (body['password'] != 'Strong-pass-451!')
          return reply({'detail': 'Нууц үг буруу'}, 400);
        return reply({'token': 'test-token', 'user': user});
      }
      if (path == 'auth/register/') return reply(user, 201);
      if (path == 'auth/logout/') return reply(null, 204);
      if (path == 'search/') {
        final words = (request.url.queryParameters['q'] ?? '')
            .toLowerCase()
            .split(RegExp(r'\s+'))
            .where((word) => word.isNotEmpty);
        final selectedCategory =
            request.url.queryParameters['category'] ?? 'Бүгд';
        final selectedKind = request.url.queryParameters['kind'] ?? 'all';
        bool matches(Map<String, dynamic> row) =>
            (selectedCategory == 'Бүгд' ||
                row['category'] == selectedCategory) &&
            words.every(
              (word) => row.values.join(' ').toLowerCase().contains(word),
            );
        final stores = businesses.where(matches).toList();
        final products = <Map<String, dynamic>>[];
        final services = <Map<String, dynamic>>[];
        for (final business in businesses) {
          for (final item in (business['products'] as List)) {
            final offer = Map<String, dynamic>.from(item as Map);
            final row = {
              ...offer,
              'organization_name': business['name'],
              'organization_address': business['address'],
            };
            if (matches(row)) {
              (offer['kind'] == 'service' ? services : products).add(row);
            }
          }
        }
        final groups = <String, List<dynamic>>{
          'organizations': stores,
          'products': products,
          'services': services,
          'listings': ads.where(matches).toList(),
        };
        if (selectedKind != 'all') {
          for (final group in groups.keys.toList()) {
            if (group != selectedKind) groups[group] = [];
          }
        }
        final counts = {
          for (final entry in groups.entries) entry.key: entry.value.length,
        };
        return reply({
          ...groups,
          'counts': counts,
          'total': counts.values.fold<int>(0, (sum, count) => sum + count),
          'has_more': false,
        });
      }
      if (path.endsWith('/reviews/')) return reply([]);
      if (path == 'business/')
        return reply({'organization': null, 'qpay_ready': false});
      if (path == 'orders/') return reply([]);
      if (path == 'auth/me/') {
        if (request.method == 'PATCH') user.addAll(body);
        return reply(user);
      }
      if (path == 'workspace/')
        return reply({
          'user': user,
          'listings': ads,
          'saved': saved.toList(),
          'conversations': chats,
        });
      if (path == 'saved/' && request.method == 'POST') {
        saved.add(body['listing'] as int);
        return reply(body, 201);
      }
      if (path.startsWith('saved/') && request.method == 'DELETE') {
        saved.remove(int.parse(path.split('/')[1]));
        return reply(null, 204);
      }
      if (path == 'listings/' && request.method == 'POST') {
        final ad = {
          ...body,
          'id': ads.length + 1,
          'isMine': true,
          'owner': user['name'],
        };
        ads.add(ad);
        return reply(ad, 201);
      }
      if (path == 'conversations/' && request.method == 'POST') {
        if (chats.isEmpty)
          chats.add({
            'id': 7,
            'listing': sampleAd,
            'other_name': 'Техно дэлгүүр',
            'messages': <Map<String, dynamic>>[],
          });
        return reply(chats.first, 201);
      }
      if (path == 'conversations/7/messages/' && request.method == 'POST') {
        final message = {
          'id': (chats.first['messages'] as List).length + 1,
          'text': body['text'],
          'sender_name': user['name'],
          'is_mine': true,
          'created_at': '2026-11-30T12:00:00Z',
        };
        (chats.first['messages'] as List).add(message);
        return reply(message, 201);
      }
      return reply({'detail': 'Unknown test route $path'}, 404);
    }),
  );
}
