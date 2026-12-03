import 'package:flutter/material.dart';

import '../api_client.dart';
import 'marketplace_images.dart';
import 'orders_page.dart';
import 'store_catalog.dart';
import 'store_detail_page.dart';

class OfferDetailPage extends StatelessWidget {
  const OfferDetailPage({
    super.key,
    required this.store,
    required this.product,
    required this.repository,
  });
  final MapStore store;
  final StoreProduct product;
  final StoreRepository repository;

  void openStore(BuildContext context) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => StoreDetailPage(
        store: store,
        repository: repository,
        distanceLabel: '',
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(product.name)),
    body: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: SizedBox(
                height: 260,
                child: ProductImage(product: product),
              ),
            ),
            const SizedBox(height: 20),
            if (product.isVip)
              const Align(
                alignment: Alignment.centerLeft,
                child: Chip(label: Text('VIP · Төлбөртэй байршуулалт')),
              ),
            Text(
              product.name,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 10),
            Text(
              tugrik(product.price),
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                color: Colors.indigo,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              product.isService
                  ? '${product.durationMinutes} минут · ${product.inStock ? 'Захиалга авна' : 'Захиалга авахгүй'}'
                  : product.inStock
                  ? 'Бэлэн байгаа'
                  : 'Дууссан',
            ),
            if (product.sizes.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text('Размер: ${product.sizes}'),
              ),
            if (product.colors.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Өнгө: ${product.colors}'),
              ),
            const SizedBox(height: 16),
            Text(
              product.description.isEmpty
                  ? 'Нэмэлт тайлбар оруулаагүй.'
                  : product.description,
            ),
            const SizedBox(height: 24),
            Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const ValueKey('offer-store-link'),
                onTap: () => openStore(context),
                child: Padding(
                  padding: const EdgeInsets.all(18),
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
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const Icon(Icons.chevron_right),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text('Дэлгүүрийн үндсэн хаяг: ${store.address}'),
                      if (store.phone.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text('Утас: ${store.phone}'),
                        ),
                      if (store.openingHours.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text('Ажиллах цаг: ${store.openingHours}'),
                        ),
                      const SizedBox(height: 10),
                      Text(
                        store.isFood
                            ? 'Хоолны газрын бүх менюг үзэх'
                            : 'Дэлгүүрийн бүх бараа, үйлчилгээг үзэх',
                        style: const TextStyle(color: Colors.indigo),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: !product.inStock || store.isDemo
                  ? null
                  : () {
                      if (!ApiClient.instance.authenticated) {
                        Navigator.pushNamed(context, '/login');
                        return;
                      }
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              OrderFormPage(store: store, product: product),
                        ),
                      );
                    },
              icon: Icon(
                store.isFood
                    ? Icons.restaurant
                    : product.isService
                    ? Icons.calendar_month_outlined
                    : Icons.shopping_bag_outlined,
              ),
              label: Text(
                store.isDemo
                    ? 'Жишээ мэдээлэл'
                    : store.isFood
                    ? 'Хоол захиалах'
                    : product.isService
                    ? 'Цаг захиалах'
                    : 'Захиалах',
              ),
            ),
            if (store.products.any((p) => p.id != product.id)) ...[
              const SizedBox(height: 30),
              Text(
                store.isFood
                    ? 'Энэ газрын бусад хоол'
                    : 'Энэ дэлгүүрийн бусад бараа',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 14),
              for (final other
                  in store.products.where((p) => p.id != product.id).take(6))
                Card(
                  child: ListTile(
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: 60,
                        height: 60,
                        child: MarketplacePhoto(
                          url: other.imageUrl,
                          label: other.name,
                        ),
                      ),
                    ),
                    title: Text(other.name),
                    subtitle: Text(tugrik(other.price)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                        builder: (_) => OfferDetailPage(
                          store: store,
                          product: other,
                          repository: repository,
                        ),
                      ),
                    ),
                  ),
                ),
              TextButton(
                onPressed: () => openStore(context),
                child: const Text('Бүгдийг үзэх'),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
