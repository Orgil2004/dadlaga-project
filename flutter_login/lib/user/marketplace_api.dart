import '../api_client.dart';
import 'store_catalog.dart';
import 'workspace.dart';

Map<String, dynamic> jsonObject(dynamic data) =>
    Map<String, dynamic>.from(data as Map);
List<Map<String, dynamic>> jsonRows(dynamic data) =>
    (data as List).map(jsonObject).toList();

String dateLabel(String? value) {
  final date = DateTime.tryParse(value ?? '')?.toLocal();
  if (date == null) return '';
  return '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')} '
      '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
}

const listingKinds = {
  'goods': 'Бараа',
  'service': 'Үйлчилгээ',
  'property': 'Үл хөдлөх',
  'job': 'Ажлын байр',
  'vehicle': 'Тээврийн хэрэгсэл',
  'other': 'Бусад',
};
const orderStatuses = {
  'pending': 'Хүлээгдэж байгаа',
  'confirmed': 'Баталгаажсан',
  'completed': 'Гүйцэтгэсэн',
  'cancelled': 'Цуцалсан',
};

class DirectoryResult {
  DirectoryResult.merge(DirectoryResult previous, DirectoryResult next)
    : stores = {
        for (final item in [...previous.stores, ...next.stores]) item.id: item,
      }.values.toList(),
      products = {
        for (final item in [...previous.products, ...next.products])
          item['id']: item,
      }.values.toList(),
      services = {
        for (final item in [...previous.services, ...next.services])
          item['id']: item,
      }.values.toList(),
      listings = {
        for (final item in [...previous.listings, ...next.listings])
          item.id: item,
      }.values.toList(),
      counts = next.counts,
      homeVip = previous.homeVip,
      homeTrending = previous.homeTrending,
      homeNew = previous.homeNew,
      restaurants = previous.restaurants,
      total = next.total,
      hasMore = next.hasMore;
  DirectoryResult.fromJson(Map<String, dynamic> json)
    : stores = jsonRows(json['organizations']).map(MapStore.fromJson).toList(),
      products = jsonRows(json['products']),
      services = jsonRows(json['services']),
      listings = jsonRows(json['listings']).map(Listing.fromJson).toList(),
      counts = Map<String, int>.from(json['counts'] as Map),
      homeVip = jsonRows(json['home_vip'] ?? []),
      homeTrending = jsonRows(json['home_trending'] ?? []),
      homeNew = jsonRows(json['home_new'] ?? []),
      restaurants = jsonRows(json['restaurants'] ?? [])
          .map(MapStore.fromJson)
          .toList(),
      total = json['total'] as int,
      hasMore = json['has_more'] as bool;
  final List<MapStore> stores;
  final List<Map<String, dynamic>> products, services;
  final List<Listing> listings;
  final Map<String, int> counts;
  final List<Map<String, dynamic>> homeVip, homeTrending, homeNew;
  final List<MapStore> restaurants;
  final int total;
  final bool hasMore;
}

class MarketplaceApi {
  MarketplaceApi({ApiClient? client}) : client = client ?? ApiClient.instance;
  final ApiClient client;
  Future<Map<String, dynamic>> seller(int id) async =>
      jsonObject(await client.request('GET', 'sellers/$id/'));
  Future<Map<String, dynamic>> promotions() async =>
      jsonObject(await client.request('GET', 'business/promotions/'));
  Future<Map<String, dynamic>> createPromotion(int product, int plan) async =>
      jsonObject(
        await client.request('POST', 'business/promotions/', {
          'product': product,
          'plan': plan,
        }),
      );
  Future<Map<String, dynamic>> promotionInvoice(int id) async => jsonObject(
    await client.request('POST', 'business/promotions/$id/invoice/'),
  );
  Future<bool> checkPromotionPayment(int id) async =>
      jsonObject(
        await client.request('POST', 'business/promotions/$id/payment/'),
      )['paid'] ==
      true;
  Future<void> cancelPromotion(int id) async {
    await client.request('POST', 'business/promotions/$id/cancel/');
  }

  Future<DirectoryResult> search({
    String query = '',
    String category = 'Бүгд',
    String location = '',
    String kind = 'all',
    int page = 1,
  }) async {
    final params = Uri(
      queryParameters: {
        'q': query,
        'category': category,
        'location': location,
        'kind': kind,
        'page': '$page',
      },
    ).query;
    return DirectoryResult.fromJson(
      jsonObject(await client.request('GET', 'search/?$params')),
    );
  }

  Future<Map<String, dynamic>> business() async =>
      jsonObject(await client.request('GET', 'business/'));
  Future<Map<String, dynamic>> saveBusiness(
    Map<String, dynamic> body, {
    required bool create,
  }) async {
    final data = jsonObject(
      await client.request(create ? 'POST' : 'PATCH', 'business/', body),
    );
    if (data['user'] != null) client.setUser(jsonObject(data['user']));
    return data;
  }

  Future<List<Map<String, dynamic>>> offers() async =>
      jsonRows(await client.request('GET', 'business/offers/'));
  Future<void> saveOffer(Map<String, dynamic> body, {int? id}) async {
    await client.request(
      id == null ? 'POST' : 'PATCH',
      id == null ? 'business/offers/' : 'business/offers/$id/',
      body,
    );
  }

  Future<void> hideOffer(int id) async {
    await client.request('DELETE', 'business/offers/$id/');
  }

  Future<List<Map<String, dynamic>>> orders({bool provider = false}) async =>
      jsonRows(
        await client.request(
          'GET',
          'orders/?role=${provider ? 'provider' : 'customer'}',
        ),
      );
  Future<Map<String, dynamic>> createOrder(Map<String, dynamic> body) async =>
      jsonObject(await client.request('POST', 'orders/', body));
  Future<void> orderStatus(int id, String status) async {
    await client.request('PATCH', 'orders/$id/status/', {'status': status});
  }

  Future<List<Map<String, dynamic>>> reviews(int organization) async =>
      jsonRows(
        await client.request('GET', 'organizations/$organization/reviews/'),
      );
  Future<void> review(int order, int rating, String text) async {
    await client.request('POST', 'reviews/', {
      'order': order,
      'rating': rating,
      'text': text,
    });
  }

  Future<Map<String, dynamic>> invoice(int order) async =>
      jsonObject(await client.request('POST', 'orders/$order/invoice/'));
  Future<bool> checkPayment(int order) async =>
      jsonObject(
        await client.request('POST', 'orders/$order/payment/'),
      )['paid'] ==
      true;
}
