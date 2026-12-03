import 'dart:async';
import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../api_client.dart';
import 'workspace.dart';

String tugrik(num value) =>
    '${value.toStringAsFixed(0).replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (match) => '${match[1]} ')} ₮';

class StoreProduct {
  const StoreProduct({
    required this.id,
    required this.name,
    required this.price,
    this.category = '',
    this.description = '',
    this.sizes = '',
    this.colors = '',
    this.imageUrl = '',
    this.inStock = true,
    this.kind = 'product',
    this.durationMinutes = 60,
    this.isVip = false,
    this.recentOrders = 0,
  });
  final int id;
  final String name, category, description, sizes, colors, imageUrl;
  final double price;
  final bool inStock;
  final String kind;
  final int durationMinutes;
  final bool isVip;
  final int recentOrders;
  bool get isService => kind == 'service';

  factory StoreProduct.fromJson(Map<String, dynamic> json) => StoreProduct(
    id: json['id'] as int,
    name: json['name'] as String,
    price: double.parse(json['price'].toString()),
    category: json['category'] as String? ?? '',
    description: json['description'] as String? ?? '',
    sizes: json['sizes'] as String? ?? '',
    colors: json['colors'] as String? ?? '',
    imageUrl: json['image_url'] as String? ?? '',
    inStock: json['in_stock'] as bool? ?? true,
    kind: json['kind'] as String? ?? 'product',
    durationMinutes: json['duration_minutes'] as int? ?? 60,
    isVip: json['is_vip'] as bool? ?? false,
    recentOrders: json['recent_orders'] as int? ?? 0,
  );

  String get searchable =>
      '$name $category $description $sizes $colors'.toLowerCase();
}

/// Category managed in the Django admin (`/api/categories/`).
class AppCategory {
  const AppCategory({required this.name, this.icon = 'other'});
  final String name, icon;

  factory AppCategory.fromJson(Map<String, dynamic> json) => AppCategory(
    name: json['name'] as String,
    icon: json['icon'] as String? ?? 'other',
  );
}

class MapStore {
  const MapStore({
    required this.id,
    required this.name,
    required this.category,
    required this.address,
    this.categoryIcon = '',
    this.latitude,
    this.longitude,
    this.phone = '',
    this.description = '',
    this.openingHours = '',
    this.isDemo = false,
    this.products = const [],
    this.listings = const [],
    this.kind = 'store',
    this.district = '',
    this.keywords = '',
    this.coverImageUrl = '',
    this.logoImageUrl = '',
    this.logoImageId,
    this.coverImageId,
    this.verificationStatus = 'pending',
    this.averageRating = 0,
    this.reviewCount = 0,
    this.isVip = false,
  });
  final int id;
  final String name, category, categoryIcon, address, phone, description;
  final String openingHours;
  final double? latitude, longitude;
  final bool isDemo;
  final List<StoreProduct> products;
  final List<Listing> listings;
  final String kind, district, keywords, coverImageUrl, verificationStatus;
  final double averageRating;
  final int reviewCount;
  final bool isVip;
  bool get isFood => kind == 'food' || categoryIcon == 'restaurant';
  final String logoImageUrl;
  final int? logoImageId, coverImageId;
  bool get isVerified => verificationStatus == 'approved';

  factory MapStore.fromJson(Map<String, dynamic> json) => MapStore(
    id: json['id'] as int,
    name: json['name'] as String,
    category: json['category'] as String,
    address: json['address'] as String,
    categoryIcon: json['category_icon'] as String? ?? '',
    latitude: (json['latitude'] as num?)?.toDouble(),
    longitude: (json['longitude'] as num?)?.toDouble(),
    phone: json['phone'] as String? ?? '',
    description: json['description'] as String? ?? '',
    openingHours: json['opening_hours'] as String? ?? '',
    isDemo: json['is_demo'] as bool? ?? false,
    kind: json['kind'] as String? ?? 'store',
    district: json['district'] as String? ?? '',
    keywords: json['keywords'] as String? ?? '',
    coverImageUrl: json['cover_image_url'] as String? ?? '',
    logoImageUrl: json['logo_image_url'] as String? ?? '',
    logoImageId: json['logo_image'] as int?,
    coverImageId: json['cover_image'] as int?,
    verificationStatus: json['verification_status'] as String? ?? 'pending',
    averageRating: (json['average_rating'] as num?)?.toDouble() ?? 0,
    reviewCount: json['review_count'] as int? ?? 0,
    isVip: json['is_vip'] as bool? ?? false,
    products: (json['products'] as List? ?? [])
        .map(
          (item) =>
              StoreProduct.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList(),
    listings: (json['listings'] as List? ?? [])
        .map((item) => Listing.fromJson(Map<String, dynamic>.from(item as Map)))
        .toList(),
  );

  bool get hasLocation =>
      latitude != null &&
      longitude != null &&
      latitude!.isFinite &&
      longitude!.isFinite &&
      latitude!.abs() <= 85 &&
      longitude!.abs() <= 180;
  LatLng get point => LatLng(latitude!, longitude!);
  String get searchable =>
      '$name $category $address $district $keywords $description ${products.map((p) => p.searchable).join(' ')}'
          .toLowerCase();

  /// Products whose own text contains every query word.
  List<StoreProduct> productsMatching(String query) {
    final words = searchWords(query);
    if (words.isEmpty) return const [];
    return products.where((p) => words.every(p.searchable.contains)).toList();
  }
}

List<String> searchWords(String query) => query
    .toLowerCase()
    .trim()
    .split(RegExp(r'\s+'))
    .where((word) => word.isNotEmpty)
    .toList();

/// Text search over stores regardless of map location (used by the feed).
List<MapStore> filterStores(
  List<MapStore> stores, {
  String query = '',
  String category = 'Бүгд',
}) {
  final words = searchWords(query);
  return [
    for (final store in stores)
      if ((category == 'Бүгд' || store.category == category) &&
          words.every(store.searchable.contains))
        store,
  ];
}

class StoreMatch {
  const StoreMatch(this.store, this.kilometers);
  final MapStore store;
  final double kilometers;
  String get distanceLabel => kilometers < 1
      ? '${(kilometers * 1000).round()} м'
      : '${kilometers.toStringAsFixed(1)} км';
}

List<StoreMatch> searchStores(
  List<MapStore> stores, {
  required LatLng center,
  String query = '',
  String category = 'Бүгд',
  double? radiusKm,
}) {
  final words = searchWords(query);
  final matches = <StoreMatch>[];
  for (final store in stores) {
    if (!store.hasLocation ||
        (category != 'Бүгд' && store.category != category) ||
        !words.every(store.searchable.contains))
      continue;
    final km = const Distance()(center, store.point) / 1000;
    if (radiusKm == null || km <= radiusKm) matches.add(StoreMatch(store, km));
  }
  matches.sort((a, b) {
    final distance = a.kilometers.compareTo(b.kilometers);
    return distance == 0 ? a.store.id.compareTo(b.store.id) : distance;
  });
  return matches;
}

class StoreRepository {
  StoreRepository({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      baseUrl = apiBaseUrl(baseUrl);
  final http.Client _client;
  final Uri baseUrl;

  Future<dynamic> _get(Uri uri) async {
    final response = await _client
        .get(uri)
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200)
      throw StateError('API ${response.statusCode}');
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  Future<List<MapStore>> fetchStores() async {
    var next = baseUrl.resolve('organizations/');
    final stores = <MapStore>[];
    final seen = <Uri>{};
    while (seen.add(next)) {
      final json = await _get(next);
      final rows = json is List
          ? json
          : (json as Map<String, dynamic>)['results'] as List;
      stores.addAll(
        rows.map(
          (row) => MapStore.fromJson(Map<String, dynamic>.from(row as Map)),
        ),
      );
      if (json is List || json['next'] == null) return stores;
      final nextPage = next.resolve(json['next'] as String);
      if (nextPage.origin != baseUrl.origin)
        throw const FormatException('Invalid API pagination origin');
      next = nextPage;
    }
    throw const FormatException('Repeated API page');
  }

  Future<List<AppCategory>> fetchCategories() async {
    final json = await _get(baseUrl.resolve('categories/'));
    final rows = json is List
        ? json
        : (json as Map<String, dynamic>)['results'] as List;
    return [
      for (final row in rows)
        AppCategory.fromJson(Map<String, dynamic>.from(row as Map)),
    ];
  }

  Future<MapStore> fetchStore(int id) async => MapStore.fromJson(
    Map<String, dynamic>.from(
      await _get(baseUrl.resolve('organizations/$id/')) as Map,
    ),
  );
  void dispose() => _client.close();
}

class MapLocationException implements Exception {
  const MapLocationException(this.message);
  final String message;
}

Future<LatLng> locateMapUser() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const MapLocationException(
        'Төхөөрөмжийн байршлын үйлчилгээг асаана уу.',
      );
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied)
      permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw const MapLocationException(
        'Байршлын зөвшөөрөл олгосонгүй. Газрын зургаа хөдөлгөөд «Энэ орчмоос хайх» товчийг ашиглаж болно.',
      );
    }
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 15),
      ),
    );
    return LatLng(position.latitude, position.longitude);
  } on MapLocationException {
    rethrow;
  } on TimeoutException {
    throw const MapLocationException(
      'Байршил тогтоох хугацаа дууслаа. Дахин оролдоно уу.',
    );
  } catch (_) {
    throw const MapLocationException(
      'Байршил тогтоож чадсангүй. Хөтөчийн байршлын зөвшөөрлийг шалгана уу.',
    );
  }
}
