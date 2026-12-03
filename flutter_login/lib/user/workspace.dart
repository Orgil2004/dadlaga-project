import 'package:flutter/foundation.dart';

import '../api_client.dart';
import '../user_data.dart';

const listingCategories = [
  'Бүгд',
  'Электрон бараа',
  'Гэр ахуй',
  'Хувцас',
  'Үйлчилгээ',
];

class Listing {
  const Listing({
    required this.id,
    required this.title,
    required this.category,
    required this.price,
    required this.address,
    required this.description,
    required this.owner,
    required this.latitude,
    required this.longitude,
    this.isMine = false,
    this.kind = 'goods',
    this.negotiable = false,
    this.imageUrl = '',
    this.imageId,
    this.sellerId,
    this.organizationId,
    this.organizationName = '',
    this.organizationAddress = '',
  });

  final String id, title, category, address, description, owner;
  final int price;
  final double latitude, longitude;
  final bool isMine;
  final String kind, imageUrl;
  final bool negotiable;
  final int? imageId;
  final int? sellerId, organizationId;
  final String organizationName, organizationAddress;

  String get priceLabel => negotiable
      ? 'Үнэ тохиролцоно'
      : '${price.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (match) => '${match[1]} ')} ₮';

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'category': category,
    'price': negotiable ? null : price,
    'kind': kind,
    'negotiable': negotiable,
    'image_url': imageId == null ? imageUrl : '',
    'image': imageId,
    'seller_id': sellerId,
    'organization': organizationId,
    'organization_name': organizationName,
    'organization_address': organizationAddress,
    'address': address,
    'description': description,
    'owner': owner,
    'latitude': latitude,
    'longitude': longitude,
    'isMine': isMine,
  };

  factory Listing.fromJson(Map<String, dynamic> json) => Listing(
    id: json['id'].toString(),
    title: json['title'] as String,
    category: json['category'] as String,
    price: (json['price'] as num?)?.toInt() ?? 0,
    kind: json['kind'] as String? ?? 'goods',
    negotiable: json['negotiable'] as bool? ?? false,
    imageUrl: json['image_url'] as String? ?? '',
    imageId: json['image'] as int?,
    sellerId: json['seller_id'] as int?,
    organizationId: json['organization'] as int?,
    organizationName: json['organization_name'] as String? ?? '',
    organizationAddress: json['organization_address'] as String? ?? '',
    address: json['address'] as String,
    description: json['description'] as String,
    owner: json['owner'] as String,
    latitude: (json['latitude'] as num).toDouble(),
    longitude: (json['longitude'] as num).toDouble(),
    isMine: json['isMine'] as bool? ?? false,
  );
}

class ChatMessage {
  ChatMessage.fromJson(Map<String, dynamic> json)
    : text = json['text'] as String,
      sender = json['sender_name'] as String,
      isMine = json['is_mine'] as bool,
      createdAt = DateTime.parse(json['created_at'] as String);
  final String text, sender;
  final bool isMine;
  final DateTime createdAt;
}

class ChatConversation {
  ChatConversation.fromJson(Map<String, dynamic> json)
    : id = json['id'].toString(),
      listing = Listing.fromJson(
        Map<String, dynamic>.from(json['listing'] as Map),
      ),
      otherName = json['other_name'] as String,
      messages = (json['messages'] as List)
          .map(
            (item) =>
                ChatMessage.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList();
  final String id, otherName;
  final Listing listing;
  final List<ChatMessage> messages;
}

class UserWorkspace extends ChangeNotifier {
  UserWorkspace({required this.account, bool persist = true, ApiClient? api})
    : api = api ?? ApiClient.instance,
      _remote = persist || api != null;

  String account;
  final ApiClient api;
  // persist:false supports isolated in-memory UI fixtures only.
  final bool _remote;
  final List<Listing> listings = [];
  final Set<String> savedIds = {};
  final List<ChatConversation> conversations = [];
  List<String> categories = listingCategories.skip(1).toList();
  String name = UserData.name, phone = '', bio = '';
  String? storageError;
  bool _disposed = false;
  bool _loading = false;
  int _revision = 0;
  Future<void> _pendingWrite = Future.value();
  List<Listing> get savedListings =>
      listings.where((ad) => savedIds.contains(ad.id)).toList();
  List<Listing> get myListings => listings.where((ad) => ad.isMine).toList();

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _profile(Map<String, dynamic> user) {
    account = user['email'] as String;
    name = user['name'] as String;
    phone = user['phone'] as String? ?? '';
    bio = user['bio'] as String? ?? '';
    api.setUser(user);
  }

  Future<void> load() async {
    if (!_remote || _loading || _disposed) return;
    _loading = true;
    try {
      // Finish writes before fetching the next server snapshot.
      await _pendingWrite;
      final revision = _revision;
      final data =
          await api.request('GET', 'workspace/') as Map<String, dynamic>;
      if (_disposed || revision != _revision) return;
      final ads = (data['listings'] as List)
          .map(
            (item) => Listing.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList();
      final chats = (data['conversations'] as List)
          .map(
            (item) => ChatConversation.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList();
      _profile(Map<String, dynamic>.from(data['user'] as Map));
      listings
        ..clear()
        ..addAll(ads);
      savedIds
        ..clear()
        ..addAll((data['saved'] as List).map((id) => id.toString()));
      conversations
        ..clear()
        ..addAll(chats);
      storageError = null;
    } catch (error) {
      if (!_disposed) storageError = error.toString();
    } finally {
      _loading = false;
      _notify();
    }
  }

  Future<void> _write(Future<void> Function() action) {
    _pendingWrite = _pendingWrite.then((_) async {
      if (_disposed) return;
      _revision++;
      storageError = null;
      try {
        await action();
      } catch (error) {
        storageError = error.toString();
      }
      _notify();
    });
    return _pendingWrite;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void setCategories(List<String> names) {
    final clean = names
        .map((name) => name.trim())
        .where((name) => name.isNotEmpty)
        .toList();
    if (listEquals(clean, categories)) return;
    categories = clean;
    _notify();
  }

  List<String> get filterCategories => [
    'Бүгд',
    ...categories,
    ...{
      for (final ad in listings)
        if (!categories.contains(ad.category)) ad.category,
    },
  ];

  Future<void> toggleSaved(Listing ad) => _write(() async {
    final saved = savedIds.contains(ad.id);
    if (_remote) {
      await api.request(
        saved ? 'DELETE' : 'POST',
        saved ? 'saved/${ad.id}/' : 'saved/',
        saved ? null : {'listing': int.parse(ad.id)},
      );
    }
    if (saved) {
      savedIds.remove(ad.id);
    } else {
      savedIds.add(ad.id);
    }
  });

  Future<void> addListing(Listing ad) => _write(() async {
    var created = ad;
    if (_remote) {
      final data = ad.toJson()
        ..remove('id')
        ..remove('owner')
        ..remove('isMine');
      created = Listing.fromJson(
        Map<String, dynamic>.from(
          await api.request('POST', 'listings/', data) as Map,
        ),
      );
    }
    listings.insert(0, created);
  });

  Future<String?> startChat(Listing ad) async {
    String? id;
    await _write(() async {
      if (!_remote) return;
      final chat = ChatConversation.fromJson(
        Map<String, dynamic>.from(
          await api.request('POST', 'conversations/', {
            'listing': int.parse(ad.id),
          }) as Map,
        ),
      );
      conversations.removeWhere((item) => item.id == chat.id);
      conversations.insert(0, chat);
      id = chat.id;
    });
    return id;
  }

  Future<void> addMessage(String conversationId, String text) =>
      _write(() async {
        if (text.trim().isEmpty || !_remote) return;
        final data = await api.request(
          'POST',
          'conversations/$conversationId/messages/',
          {'text': text.trim()},
        );
        final chat = conversations
            .where((item) => item.id == conversationId)
            .firstOrNull;
        chat?.messages.add(
          ChatMessage.fromJson(Map<String, dynamic>.from(data as Map)),
        );
      });

  Future<void> updateProfile(String newName, String newPhone, String newBio) =>
      _write(() async {
        if (_remote) {
          _profile(
            Map<String, dynamic>.from(
              await api.request('PATCH', 'auth/me/', {
                'name': newName.trim(),
                'phone': newPhone.trim(),
                'bio': newBio.trim(),
              }) as Map,
            ),
          );
        } else {
          name = newName.trim();
          phone = newPhone.trim();
          bio = newBio.trim();
        }
      });
}
