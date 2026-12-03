import 'package:flutter/material.dart';

import 'marketplace_images.dart';

import 'package:flutter/services.dart';

import '../api_client.dart';

import 'package:flutter_map/flutter_map.dart';
import 'package:url_launcher/url_launcher.dart';

import 'marketplace_api.dart';
import 'offer_detail_page.dart';
import 'business_page.dart';
import 'listing_detail_page.dart';
import 'shared_widgets.dart';
import 'store_catalog.dart';

class StoreDetailPage extends StatefulWidget {
  const StoreDetailPage({
    super.key,
    required this.store,
    required this.repository,
    required this.distanceLabel,
    this.initialQuery = '',
  });
  final MapStore store;
  final StoreRepository repository;

  /// Empty when the store was opened from search rather than the map.
  final String distanceLabel;

  /// Pre-fills the product search, e.g. with the feed search words.
  final String initialQuery;

  @override
  State<StoreDetailPage> createState() => _StoreDetailPageState();
}

class _StoreDetailPageState extends State<StoreDetailPage> {
  late MapStore store = widget.store;
  late final search = TextEditingController(text: widget.initialQuery);
  late String query = widget.initialQuery;
  final api = MarketplaceApi();
  List<Map<String, dynamic>> reviews = [];
  String? reviewsError;
  bool reviewsLoading = true;
  String offerKind = 'all';

  @override
  void initState() {
    super.initState();
    loadReviews();
  }

  Future<void> loadReviews() async {
    setState(() {
      reviewsLoading = true;
      reviewsError = null;
    });
    try {
      final data = await api.reviews(store.id);
      if (mounted) setState(() => reviews = data);
    } catch (failure) {
      if (mounted) setState(() => reviewsError = failure.toString());
    } finally {
      if (mounted) setState(() => reviewsLoading = false);
    }
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  bool onlyInStock = false, refreshing = false;
  String? error;

  Future<void> refresh() async {
    if (refreshing) return;
    setState(() {
      refreshing = true;
      error = null;
    });
    try {
      final fresh = await widget.repository.fetchStore(store.id);
      if (mounted) setState(() => store = fresh);
      await loadReviews();
    } catch (_) {
      if (mounted)
        setState(
          () => error =
              'Дэлгүүрийн мэдээллийг шинэчилж чадсангүй. Дахин оролдоно уу.',
        );
    } finally {
      if (mounted) setState(() => refreshing = false);
    }
  }

  void productDetails(StoreProduct product) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => OfferDetailPage(
        store: store,
        product: product,
        repository: widget.repository,
      ),
    ),
  );

  Future<void> addOffer() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => OfferFormPage(
          api: api,
          category: store.category,
          isFood: store.isFood,
        ),
      ),
    );
    if (saved == true && mounted) await refresh();
  }

  @override
  Widget build(BuildContext context) {
    final words = searchWords(query);
    final products = store.products
        .where(
          (p) =>
              words.every(p.searchable.contains) &&
              (!onlyInStock || p.inStock) &&
              (offerKind == 'all' || p.kind == offerKind),
        )
        .toList();
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        title: Row(
          children: [
            StoreAvatar(store: store, radius: 16),
            const SizedBox(width: 10),
            Expanded(child: Text(store.name)),
          ],
        ),
        actions: [
          if (ApiClient.instance.organizationId == store.id)
            IconButton(
              tooltip: store.isFood ? 'Хоол нэмэх' : 'Бараа нэмэх',
              onPressed: addOffer,
              icon: const Icon(Icons.add_circle_outline),
            ),
          IconButton(
            tooltip: 'Барааг шинэчлэх',
            onPressed: refreshing ? null : refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: refresh,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            if (marketplaceImageUrl(store.coverImageUrl) != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Image.network(
                  marketplaceImageUrl(store.coverImageUrl)!,
                  height: 200,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
              const SizedBox(height: 16),
            ],
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StoreAvatar(store: store, radius: 32),
                        Text(
                          store.name,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        if (store.isDemo)
                          const Chip(label: Text('Жишээ байгууллага')),
                        if (store.isVerified)
                          const Chip(
                            avatar: Icon(
                              Icons.verified,
                              color: Colors.indigo,
                              size: 18,
                            ),
                            label: Text('Баталгаажсан'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      widget.distanceLabel.isEmpty
                          ? store.category
                          : '${store.category} · ${widget.distanceLabel} зайд',
                    ),
                    const SizedBox(height: 12),
                    Text('Хаяг: ${store.address}'),
                    if (store.reviewCount > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          '★ ${store.averageRating.toStringAsFixed(1)} · ${store.reviewCount} үнэлгээ',
                          style: const TextStyle(
                            color: Colors.indigo,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    if (store.phone.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: SelectableText('Утас: ${store.phone}'),
                      ),
                    if (store.openingHours.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text('Ажиллах цаг: ${store.openingHours}'),
                      ),
                    if (store.description.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Text(store.description),
                      ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        if (store.hasLocation)
                          OutlinedButton.icon(
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => StoreMapPage(store: store),
                              ),
                            ),
                            icon: const Icon(Icons.map_outlined),
                            label: const Text('Газрын зурагт харах'),
                          ),
                        if (store.phone.isNotEmpty)
                          OutlinedButton.icon(
                            onPressed: () async {
                              try {
                                if (!await launchUrl(
                                  Uri(scheme: 'tel', path: store.phone),
                                )) {
                                  throw const FormatException();
                                }
                              } catch (_) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Холбоо барих утас: ${store.phone}',
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                            icon: const Icon(Icons.phone_outlined),
                            label: const Text('Залгах'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (refreshing) const LinearProgressIndicator(),
            if (error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  error!,
                  style: const TextStyle(color: Colors.deepOrange),
                ),
              ),
            const SizedBox(height: 24),
            PageHeading(
              store.isFood ? 'Хоолны меню' : 'Бараа, үйлчилгээ',
              '${products.length} үр дүн · ${store.isFood ? 'Энэ газрын хоол, ундаа.' : 'Байгууллагын санал болгож буй бараа, үйлчилгээ.'}',
            ),
            if (ApiClient.instance.organizationId == store.id)
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  onPressed: addOffer,
                  icon: const Icon(Icons.add),
                  label: Text(
                    store.isFood
                        ? 'Менюд хоол нэмэх'
                        : 'Дэлгүүрт бараа, үйлчилгээ нэмэх',
                  ),
                ),
              ),
            TextField(
              controller: search,
              decoration: InputDecoration(
                labelText: store.isFood
                    ? 'Менюгээс хайх'
                    : 'Энэ дэлгүүрээс хайх',
                hintText: store.isFood
                    ? 'Хоол, ундааны нэр…'
                    : 'Бараа, үйлчилгээний нэр…',
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: (value) => setState(() => query = value),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in const {
                  'all': 'Бүгд',
                  'product': 'Бараа',
                  'service': 'Үйлчилгээ',
                }.entries)
                  ChoiceChip(
                    label: Text(
                      store.isFood && entry.key == 'product'
                          ? 'Хоол / ундаа'
                          : entry.value,
                    ),
                    selected: offerKind == entry.key,
                    onSelected: (_) => setState(() => offerKind = entry.key),
                  ),
              ],
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: FilterChip(
                label: const Text('Зөвхөн захиалга авах боломжтой'),
                selected: onlyInStock,
                onSelected: (value) => setState(() => onlyInStock = value),
              ),
            ),
            const SizedBox(height: 20),
            if (products.isEmpty)
              EmptyState(
                icon: Icons.checkroom_outlined,
                title: store.products.isEmpty
                    ? 'Бараа, үйлчилгээ хараахан нэмээгүй байна'
                    : 'Тохирох бараа, үйлчилгээ олдсонгүй',
                subtitle: store.products.isEmpty
                    ? 'Байгууллага бараа, үйлчилгээгээ нэмэхэд энд харагдана.'
                    : 'Хайлтын үг, шүүлтүүрээ өөрчилнө үү.',
              )
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 1000
                      ? 4
                      : constraints.maxWidth >= 680
                      ? 3
                      : constraints.maxWidth >= 440
                      ? 2
                      : 1;
                  final width =
                      (constraints.maxWidth - (columns - 1) * 16) / columns;
                  return Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(
                              text: Uri.base
                                  .replace(
                                    fragment: '/organizations/${store.id}',
                                  )
                                  .toString(),
                            ),
                          );
                          if (context.mounted)
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Байгууллагын холбоос хууллаа.'),
                              ),
                            );
                        },
                        icon: const Icon(Icons.share_outlined),
                        label: const Text('Хуваалцах'),
                      ),
                      for (final product in products)
                        SizedBox(
                          width: width,
                          child: Card(
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () => productDetails(product),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    height: 170,
                                    width: double.infinity,
                                    child: ProductImage(product: product),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          product.name,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 17,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        if (product.isService)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 8,
                                            ),
                                            child: Text(
                                              'Үйлчилгээ · ${product.durationMinutes} минут',
                                              style: const TextStyle(
                                                color: Colors.blueGrey,
                                              ),
                                            ),
                                          ),
                                        Text(
                                          tugrik(product.price),
                                          style: const TextStyle(
                                            fontSize: 20,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.indigo,
                                          ),
                                        ),
                                        if (product.sizes.isNotEmpty)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              top: 8,
                                            ),
                                            child: Text(
                                              'Размер: ${product.sizes}',
                                            ),
                                          ),
                                        const SizedBox(height: 8),
                                        Text(
                                          product.inStock
                                              ? (product.isService
                                                    ? 'Цаг захиалах'
                                                    : 'Бэлэн байгаа · Захиалах')
                                              : 'Дууссан',
                                          style: TextStyle(
                                            color: product.inStock
                                                ? Colors.teal
                                                : Colors.blueGrey,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            const SizedBox(height: 32),
            if (store.listings.isNotEmpty) ...[
              const PageHeading(
                'Дэлгүүрийн зарууд',
                'Энэ байгууллагын нийтэлсэн зар, бараа.',
              ),
              for (final ad in store.listings)
                Card(
                  child: ListTile(
                    leading: SizedBox(
                      width: 56,
                      height: 56,
                      child: MarketplacePhoto(
                        url: ad.imageUrl,
                        label: ad.title,
                      ),
                    ),
                    title: Text(ad.title),
                    subtitle: Text(ad.priceLabel),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ListingDetailPage(
                          listing: ad,
                          repository: widget.repository,
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 24),
            ],
            const PageHeading(
              'Үнэлгээ, сэтгэгдэл',
              'Зөвхөн гүйцэтгэсэн захиалгын хэрэглэгчид үнэлгээ үлдээнэ.',
            ),
            if (reviewsLoading) const LinearProgressIndicator(),
            if (reviewsError != null) ...[
              Text(
                reviewsError!,
                style: const TextStyle(color: Colors.deepOrange),
              ),
              TextButton(
                onPressed: loadReviews,
                child: const Text('Сэтгэгдэл дахин ачаалах'),
              ),
            ],
            if (!reviewsLoading && reviewsError == null && reviews.isEmpty)
              const Text(
                'Одоогоор үнэлгээ, сэтгэгдэл алга.',
                style: TextStyle(color: Colors.blueGrey),
              ),
            for (final review in reviews)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '★ ${review['rating']} · ${review['customer_name']}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        Text(review['text'] as String),
                        const SizedBox(height: 8),
                        Text(
                          '${review['product_name']} · ${dateLabel(review['created_at'] as String?)}',
                          style: const TextStyle(
                            color: Colors.blueGrey,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class ProductImage extends StatelessWidget {
  const ProductImage({super.key, required this.product});
  final StoreProduct product;

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: Colors.indigo.shade50,
      child: Center(
        child: Icon(
          product.isService
              ? Icons.design_services_outlined
              : Icons.shopping_bag_outlined,
          size: 64,
          color: Colors.indigo.shade300,
        ),
      ),
    );
    final url = marketplaceImageUrl(product.imageUrl);
    return url != null
        ? Image.network(
            url,
            fit: BoxFit.contain,
            semanticLabel: product.name,
            errorBuilder: (context, error, stack) => placeholder,
          )
        : placeholder;
  }
}

class StoreMapPage extends StatelessWidget {
  const StoreMapPage({super.key, required this.store});
  final MapStore store;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(store.name)),
    body: Column(
      children: [
        Padding(padding: const EdgeInsets.all(16), child: Text(store.address)),
        Expanded(
          child: FlutterMap(
            options: MapOptions(initialCenter: store.point, initialZoom: 15),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'mn.haanave.app',
              ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: store.point,
                    width: 48,
                    height: 48,
                    child: const Icon(
                      Icons.location_pin,
                      color: Colors.indigo,
                      size: 48,
                    ),
                  ),
                ],
              ),
              const RichAttributionWidget(
                attributions: [
                  TextSourceAttribution('OpenStreetMap contributors'),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
