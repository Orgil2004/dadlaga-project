import 'dart:async';

import 'package:flutter/material.dart';

import 'marketplace_images.dart';

import 'marketplace_api.dart';
import 'shared_widgets.dart';
import 'store_catalog.dart';
import 'store_detail_page.dart';
import 'offer_detail_page.dart';
import 'workspace.dart';

class DirectoryPage extends StatefulWidget {
  const DirectoryPage({
    super.key,
    required this.workspace,
    required this.repository,
    required this.onOpen,
    required this.onMap,
    required this.onOrders,
    required this.onBusiness,
  });
  final UserWorkspace workspace;
  final StoreRepository repository;
  final ValueChanged<Listing> onOpen;
  final VoidCallback onMap, onOrders, onBusiness;

  @override
  State<DirectoryPage> createState() => _DirectoryPageState();
}

class _DirectoryPageState extends State<DirectoryPage> {
  late final api = MarketplaceApi(client: widget.workspace.api);
  final search = TextEditingController(), location = TextEditingController();
  String category = 'Бүгд', kind = 'all';
  int page = 1, generation = 0;
  bool loading = false;
  String? error;
  DirectoryResult? result;
  Timer? debounce;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    debounce?.cancel();
    search.dispose();
    location.dispose();
    super.dispose();
  }

  void scheduleSearch() {
    debounce?.cancel();
    generation++;
    debounce = Timer(const Duration(milliseconds: 350), () => load());
  }

  Future<void> load({bool more = false}) async {
    final revision = ++generation;
    final nextPage = more ? page + 1 : 1;
    setState(() {
      loading = true;
      error = null;
      if (!more) result = null;
    });
    try {
      final next = await api.search(
        query: search.text.trim(),
        category: category,
        location: location.text.trim(),
        kind: kind,
        page: nextPage,
      );
      if (!mounted || revision != generation) return;
      setState(() {
        result = more && result != null
            ? DirectoryResult.merge(result!, next)
            : next;
        page = nextPage;
      });
    } catch (failure) {
      if (mounted && revision == generation)
        setState(() => error = failure.toString());
    } finally {
      if (mounted && revision == generation) setState(() => loading = false);
    }
  }

  Future<void> openStore(MapStore store, {String query = ''}) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => StoreDetailPage(
          store: store,
          repository: widget.repository,
          distanceLabel: '',
          initialQuery: query,
        ),
      ),
    );
    if (mounted) load();
  }

  Future<void> openOffer(Map<String, dynamic> offer) async {
    try {
      final store = await widget.repository.fetchStore(
        offer['organization'] as int,
      );
      final product = store.products
          .where((item) => item.id == offer['id'])
          .firstOrNull;
      if (product == null)
        throw StateError(
          'Энэ бараа одоогоор нийтэд харагдахгүй байна. Хайлтаа шинэчилнэ үү.',
        );
      if (mounted)
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => OfferDetailPage(
              store: store,
              product: product,
              repository: widget.repository,
            ),
          ),
        );
      if (mounted) load();
    } catch (failure) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(failure.toString())));
    }
  }

  Widget grid(List<Widget> children) => LayoutBuilder(
    builder: (context, size) {
      final columns = size.maxWidth >= 1050
          ? 3
          : size.maxWidth >= 650
          ? 2
          : 1;
      final width = (size.maxWidth - 16 * (columns - 1)) / columns;
      return Wrap(
        spacing: 16,
        runSpacing: 16,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
        ],
      );
    },
  );

  Widget section(String title, String key, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: 28),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '$title (${result!.counts[key] ?? 0})',
          style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 14),
        grid(children),
      ],
    ),
  );

  Widget highlights(
    String title,
    String subtitle,
    List<Map<String, dynamic>> offers,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 28),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        Text(subtitle, style: const TextStyle(color: Colors.blueGrey)),
        const SizedBox(height: 14),
        grid(offers.map(offerCard).toList()),
      ],
    ),
  );

  Widget storeCard(MapStore store) {
    final sportsDemo =
        store.isDemo &&
        store.name.toLowerCase().contains('active') &&
        store.categoryIcon == 'sports';
    final ImageProvider<Object>? background =
        marketplaceImageUrl(store.coverImageUrl) != null
        ? NetworkImage(marketplaceImageUrl(store.coverImageUrl)!)
        : sportsDemo
        ? const AssetImage('assets/images/active-sport-training-pants.png')
        : null;
    return Card(
      key: ValueKey('directory-store-${store.id}'),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          if (background != null) ...[
            Positioned.fill(
              child: Image(
                image: background,
                fit: BoxFit.cover,
                alignment: Alignment.centerRight,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) =>
                    const ColoredBox(color: Colors.white),
              ),
            ),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      Color(0xFAFFFFFF),
                      Color(0xF0FFFFFF),
                      Color(0x3DFFFFFF),
                    ],
                    stops: [0, 0.50, 1],
                  ),
                ),
              ),
            ),
          ],
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => openStore(store),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        StoreAvatar(store: store),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            store.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (store.isVerified)
                          const Tooltip(
                            message: 'Баталгаажсан байгууллага',
                            child: Icon(
                              Icons.verified,
                              color: Colors.indigo,
                              size: 20,
                            ),
                          ),
                        if (store.isVip) const Chip(label: Text('VIP')),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      store.category,
                      style: const TextStyle(color: Colors.indigo),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      store.address,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 6,
                      children: [
                        Text(
                          store.reviewCount == 0
                              ? 'Үнэлгээ хараахан алга'
                              : '★ ${store.averageRating.toStringAsFixed(1)} · ${store.reviewCount} үнэлгээ',
                          style: const TextStyle(color: Colors.blueGrey),
                        ),
                        Text(
                          '${store.products.length} бараа, үйлчилгээ',
                          style: const TextStyle(color: Colors.blueGrey),
                        ),
                        if (store.isDemo)
                          const Text(
                            'Жишээ байгууллага',
                            style: TextStyle(color: Colors.orange),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget offerCard(Map<String, dynamic> offer) {
    final service = offer['kind'] == 'service';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openOffer(offer),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: 160,
                  width: double.infinity,
                  child: MarketplacePhoto(
                    url: offer['image_url'] as String? ?? '',
                    label: offer['name'] as String,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              if (offer['is_vip'] == true)
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Chip(label: Text('VIP · Төлбөртэй')),
                ),
              if ((offer['recent_orders'] as int? ?? 0) > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    'Тренд · 7 хоногт ${offer['recent_orders']} гүйцэтгэсэн захиалга',
                    style: const TextStyle(color: Colors.deepOrange),
                  ),
                ),
              Row(
                children: [
                  Icon(
                    service
                        ? Icons.design_services_outlined
                        : Icons.shopping_bag_outlined,
                    color: Colors.indigo,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      offer['name'] as String,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                tugrik(num.parse(offer['price'].toString())),
                style: const TextStyle(
                  fontSize: 20,
                  color: Colors.indigo,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(offer['organization_name'] as String),
              const SizedBox(height: 5),
              Text(
                offer['organization_address'] as String,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.blueGrey),
              ),
              const SizedBox(height: 12),
              Text(
                service
                    ? '${offer['duration_minutes']} минут · Цаг захиалах'
                    : 'Дэлгэрэнгүй, захиалах',
                style: const TextStyle(color: Colors.indigo),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final categories = widget.workspace.filterCategories;
    if (!categories.contains(category)) category = 'Бүгд';
    final isHome =
        kind == 'all' &&
        category == 'Бүгд' &&
        search.text.trim().isEmpty &&
        location.text.trim().isEmpty;
    final featuredIds = isHome && result != null
        ? {
            ...result!.homeVip,
            ...result!.homeTrending,
            ...result!.homeNew,
          }.map((item) => item['id']).toSet()
        : <dynamic>{};
    final normalProducts =
        result?.products
            .where((item) => !featuredIds.contains(item['id']))
            .toList() ??
        [];
    final normalServices =
        result?.services
            .where((item) => !featuredIds.contains(item['id']))
            .toList() ??
        [];
    return RefreshIndicator(
      onRefresh: () => load(),
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF112A50), Color(0xFF3155AA)],
              ),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'ХААНА ВЭ? · НЭГДСЭН ЛАВЛАХ',
                  style: TextStyle(
                    color: Color(0xFFB9CCFF),
                    fontSize: 13,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Хайсан бүхэн нэг дор.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 31,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Сайн байна уу, ${widget.workspace.name}!',
                  style: const TextStyle(color: Colors.white70, fontSize: 16),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Байгууллага, бараа, үйлчилгээ, зар хайж олоод шууд захиалаарай.',
                  style: TextStyle(color: Colors.white70, height: 1.5),
                ),
                const SizedBox(height: 20),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: () {
                    setState(() => kind = 'food');
                    load();
                  },
                  icon: const Icon(Icons.restaurant_outlined),
                  label: const Text('Хоолны газар, меню үзэх'),
                ),
                if (MediaQuery.sizeOf(context).width >= 650)
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: widget.onMap,
                        icon: const Icon(Icons.map_outlined),
                        label: const Text('Газрын зураг'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: widget.onOrders,
                        icon: const Icon(Icons.receipt_long_outlined),
                        label: const Text('Миний захиалга'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: widget.onBusiness,
                        icon: const Icon(Icons.storefront_outlined),
                        label: const Text('Миний байгууллага'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          TextField(
            key: const ValueKey('feed-search'),
            controller: search,
            textInputAction: TextInputAction.search,
            onChanged: (_) => scheduleSearch(),
            onSubmitted: (_) => load(),
            decoration: InputDecoration(
              labelText: 'Бараа, үйлчилгээ, байгууллага, зар хайх',
              hintText: 'Компьютер засвар, үсчин, хоол…',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Хайлт цэвэрлэх',
                      onPressed: () {
                        search.clear();
                        load();
                      },
                      icon: const Icon(Icons.close),
                    ),
            ),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, box) {
              final width = box.maxWidth >= 650
                  ? (box.maxWidth - 16) / 2
                  : box.maxWidth;
              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  SizedBox(
                    width: width,
                    child: DropdownButtonFormField<String>(
                      key: ValueKey(category),
                      initialValue: category,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Ангилал',
                        prefixIcon: Icon(Icons.category_outlined),
                      ),
                      items: [
                        for (final item in categories)
                          DropdownMenuItem(
                            value: item,
                            child: Text(item, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (value) {
                        setState(() => category = value!);
                        load();
                      },
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: TextField(
                      controller: location,
                      onChanged: (_) => scheduleSearch(),
                      onSubmitted: (_) => load(),
                      decoration: const InputDecoration(
                        labelText: 'Дүүрэг, хот, байршил',
                        hintText: 'Баянзүрх, Дархан…',
                        prefixIcon: Icon(Icons.place_outlined),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final entry in const {
                  'all': 'Бүгд',
                  'organizations': 'Байгууллага',
                  'products': 'Бараа',
                  'services': 'Үйлчилгээ',
                  'listings': 'Зар',
                  'food': 'Хоол, кафе',
                }.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(entry.value),
                      selected: kind == entry.key,
                      onSelected: (_) {
                        setState(() => kind = entry.key);
                        load();
                      },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          if (loading) const LinearProgressIndicator(),
          if (error != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Text(error!),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => load(),
                      child: const Text('Дахин оролдох'),
                    ),
                  ],
                ),
              ),
            ),
          if (result != null) ...[
            if (isHome && result!.homeVip.isNotEmpty)
              highlights(
                'VIP бараа, үйлчилгээ',
                'Төлбөртэй байршуулалт · Хугацаа нь идэвхтэй санал',
                result!.homeVip,
              ),
            if (isHome && result!.homeTrending.isNotEmpty)
              highlights(
                'Тренд болж буй бараа',
                'Сүүлийн 7 хоногийн гүйцэтгэсэн захиалгаар',
                result!.homeTrending,
              ),
            if (isHome && result!.homeNew.isNotEmpty)
              highlights(
                'Шинээр нэмэгдсэн',
                'Дэлгүүрүүдийн бараа, үйлчилгээ, хоол',
                result!.homeNew,
              ),
            if (isHome && result!.restaurants.isNotEmpty) ...[
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Хоолны газрууд',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() => kind = 'food');
                      load();
                    },
                    child: const Text('Бүгдийг үзэх'),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              grid(result!.restaurants.map(storeCard).toList()),
              const SizedBox(height: 28),
            ],
            Text(
              'Нийт ${result!.total} үр дүн',
              style: const TextStyle(color: Colors.blueGrey),
            ),
            const SizedBox(height: 18),
            if (result!.stores.isNotEmpty)
              section(
                'Байгууллага',
                'organizations',
                result!.stores
                    .where(
                      (store) =>
                          !isHome ||
                          !result!.restaurants.any(
                            (food) => food.id == store.id,
                          ),
                    )
                    .map(storeCard)
                    .toList(),
              ),
            if (normalServices.isNotEmpty)
              section(
                'Үйлчилгээ',
                'services',
                normalServices.map(offerCard).toList(),
              ),
            if (normalProducts.isNotEmpty)
              section(
                kind == 'food' ? 'Хоол, меню' : 'Бараа',
                'products',
                normalProducts.map(offerCard).toList(),
              ),
            if (result!.listings.isNotEmpty) ...[
              Text(
                'Зар (${result!.counts['listings'] ?? 0})',
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 14),
              ListingGrid(
                listings: result!.listings,
                workspace: widget.workspace,
                onOpen: widget.onOpen,
              ),
              const SizedBox(height: 24),
            ],
            if (result!.total == 0)
              const EmptyState(
                icon: Icons.search_off,
                title: 'Тохирох мэдээлэл олдсонгүй',
                subtitle:
                    'Хайлтын үг, байршил эсвэл ангиллаа өөрчлөөд үзээрэй.',
              ),
            if (result!.hasMore)
              OutlinedButton(
                onPressed: loading ? null : () => load(more: true),
                child: const Text('Илүү харах'),
              ),
          ],
        ],
      ),
    );
  }
}
