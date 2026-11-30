import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_login/api_client.dart';
import 'package:flutter_login/user/workspace.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'support/fake_backend.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  test('Server data restores in an independent workspace with authenticated requests', () async {
    final server = FakeBackend();
    final api = server.client();
    await api.login('bat@example.com', 'Strong-pass-451!');
    final first = UserWorkspace(account: 'bat@example.com', api: api);
    await first.load();
    await first.addListing(
      Listing(
        id: '',
        title: 'Утас',
        category: 'Электрон бараа',
        price: 100000,
        address: 'Улаанбаатар',
        description: 'Тайлбар',
        owner: '',
        latitude: 47.9,
        longitude: 106.9,
        isMine: true,
      ),
    );
    await first.toggleSaved(first.myListings.single);
    final conversation = await first.startChat(sampleListing);
    await first.addMessage(conversation!, 'Байгаа юу?');
    await first.updateProfile('Бат-Эрдэнэ', '99112233', 'Миний тухай');
    final freshApi = server.client()..token = 'test-token';
    final restored = UserWorkspace(account: 'bat@example.com', api: freshApi);
    await restored.load();
    expect(restored.myListings.single.id, '2');
    expect(restored.savedListings.single.title, 'Утас');
    expect(restored.conversations.single.messages.single.text, 'Байгаа юу?');
    expect(
      [restored.name, restored.phone, restored.bio],
      ['Бат-Эрдэнэ', '99112233', 'Миний тухай'],
    );
    expect(
      server.requests
          .where((r) => !r.url.path.endsWith('login/'))
          .every((r) => r.headers['Authorization'] == 'Token test-token'),
      isTrue,
    );
  });

  test(
    'Failed writes keep the existing data and expose the server error',
    () async {
      final server = FakeBackend();
      final workspace = UserWorkspace(
        account: 'bat@example.com',
        api: server.client(),
      );
      await workspace.load();
      server.failWrites = true;
      await workspace.toggleSaved(sampleListing);
      expect(workspace.savedIds, isEmpty);
      expect(workspace.storageError, 'Серверийн алдаа');
      await workspace.updateProfile('Changed', '', '');
      expect(workspace.name, 'Бат');
      expect(workspace.storageError, isNotNull);
    },
  );

  test('Rapid bookmark changes are sent to the server in order', () async {
    final server = FakeBackend();
    final workspace = UserWorkspace(
      account: 'bat@example.com',
      api: server.client(),
    );
    await Future.wait([
      workspace.toggleSaved(sampleListing),
      workspace.toggleSaved(sampleListing),
      workspace.toggleSaved(sampleListing),
    ]);
    expect(server.requests.map((r) => r.method), ['POST', 'DELETE', 'POST']);
    final restored = UserWorkspace(
      account: 'bat@example.com',
      api: server.client(),
    );
    await restored.load();
    expect(restored.savedIds, {'1'});
  });

  test('Session restores from token only and logout removes it', () async {
    final server = FakeBackend();
    final api = server.client(persist: true);
    await api.login('bat@example.com', 'Strong-pass-451!');
    expect(
      await SharedPreferencesAsync().getString('haana_api_token'),
      'test-token',
    );
    final restored = server.client(persist: true);
    await restored.restoreSession();
    expect(restored.authenticated, isTrue);
    expect(restored.userId, 10);
    await restored.logout();
    expect(restored.authenticated, isFalse);
    expect(await SharedPreferencesAsync().getString('haana_api_token'), isNull);
  });

  test('Wrong password never creates a local authenticated session', () async {
    final api = FakeBackend().client();
    await expectLater(
      api.login('bat@example.com', 'wrong'),
      throwsA(isA<ApiException>()),
    );
    expect(api.authenticated, isFalse);
  });

  test('API configuration accepts a URL without a trailing slash or an empty define', () {
    expect(
      apiBaseUrl('https://example.com/api').resolve('auth/login/').toString(),
      'https://example.com/api/auth/login/',
    );
    expect(apiBaseUrl('').toString(), 'http://127.0.0.1:8000/api/');
  });
}
