// Run only against an isolated test database, never a production server:
// flutter test test/live_api_test.dart --dart-define=RUN_LIVE_API_TEST=true
//   --dart-define=MAP_API_BASE_URL=http://127.0.0.1:8001/api/
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/io_client.dart';
import 'package:flutter_login/api_client.dart';
import 'package:flutter_login/user/workspace.dart';

void main() {
  const enabled = bool.fromEnvironment('RUN_LIVE_API_TEST');
  test(
    'Flutter clients persist listings, bookmarks, profiles and two-way chat through Django HTTP',
    () async {
      final seller = ApiClient(
        client: IOClient(HttpClient()),
        persistSession: false,
      );
      final buyer = ApiClient(
        client: IOClient(HttpClient()),
        persistSession: false,
      );
      final fresh = ApiClient(
        client: IOClient(HttpClient()),
        persistSession: false,
      );
      addTearDown(() {
        seller.dispose();
        buyer.dispose();
        fresh.dispose();
      });
      final suffix = DateTime.now().microsecondsSinceEpoch;
      final sellerEmail = 'seller-$suffix@example.com';
      final buyerEmail = 'buyer-$suffix@example.com';
      const password = 'Integration-strong-652!';
      await seller.register('Seller', sellerEmail, password);
      await buyer.register('Buyer', buyerEmail, password);
      await seller.login(sellerEmail, password);
      await buyer.login(buyerEmail, password);
      final categories = await seller.request('GET', 'categories/') as List;
      expect(categories, isNotEmpty);
      final sellerWorkspace = UserWorkspace(account: sellerEmail, api: seller);
      await sellerWorkspace.load();
      await sellerWorkspace.addListing(
        Listing(
          id: '',
          title: 'Integration $suffix',
          category: categories.first['name'] as String,
          price: 125000,
          address: 'Ulaanbaatar',
          description: 'HTTP integration check',
          owner: '',
          latitude: 47.9,
          longitude: 106.9,
          isMine: true,
        ),
      );
      expect(sellerWorkspace.storageError, isNull);
      final created = sellerWorkspace.myListings.firstWhere(
        (ad) => ad.title == 'Integration $suffix',
      );
      final buyerWorkspace = UserWorkspace(account: buyerEmail, api: buyer);
      await buyerWorkspace.load();
      final publicAd = buyerWorkspace.listings.firstWhere(
        (ad) => ad.id == created.id,
      );
      expect(publicAd.isMine, isFalse);
      await buyerWorkspace.toggleSaved(publicAd);
      await buyerWorkspace.updateProfile(
        'Updated buyer',
        '99112233',
        'Stored on server',
      );
      final conversation = await buyerWorkspace.startChat(publicAd);
      expect(conversation, isNotNull);
      await buyerWorkspace.addMessage(conversation!, 'Is it available?');
      expect(buyerWorkspace.storageError, isNull);
      await sellerWorkspace.load();
      final sellerChat = sellerWorkspace.conversations.firstWhere(
        (chat) => chat.id == conversation,
      );
      expect(sellerChat.messages.single.text, 'Is it available?');
      expect(sellerChat.messages.single.isMine, isFalse);
      await sellerWorkspace.addMessage(conversation, 'Yes, it is.');
      await fresh.login(buyerEmail, password);
      final restored = UserWorkspace(account: buyerEmail, api: fresh);
      await restored.load();
      expect(restored.storageError, isNull);
      expect(restored.savedIds, contains(created.id));
      expect(restored.name, 'Updated buyer');
      expect(restored.phone, '99112233');
      expect(
        restored.conversations.single.messages.map((message) => message.text),
        ['Is it available?', 'Yes, it is.'],
      );
      await fresh.logout();
      expect(fresh.authenticated, isFalse);
      await expectLater(
        buyer.request('GET', 'auth/me/'),
        throwsA(isA<ApiException>()),
      );
      await seller.logout();
      sellerWorkspace.dispose();
      buyerWorkspace.dispose();
      restored.dispose();
    },
    skip: !enabled,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
