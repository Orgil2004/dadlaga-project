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

  ApiClient client({bool persist = false}) => ApiClient(
    baseUrl: 'http://localhost:8000/api/',
    persistSession: persist,
    client: MockClient((request) async {
      requests.add(request);
      final path = request.url.path.replaceFirst('/api/', '');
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
