import 'package:flutter/material.dart';

import '../api_client.dart';
import 'store_catalog.dart';

String? marketplaceImageUrl(String value, {Uri? baseUrl}) {
  if (value.trim().isEmpty) return null;
  final base = baseUrl ?? ApiClient.instance.baseUrl;
  try {
    final uri = base.resolve(value.trim());
    if (uri.scheme == 'https' ||
        (uri.scheme == 'http' && uri.origin == base.origin)) {
      return uri.toString();
    }
  } on FormatException {
    return null;
  }
  return null;
}

class MarketplacePhoto extends StatelessWidget {
  const MarketplacePhoto({
    super.key,
    required this.url,
    required this.label,
    this.fit = BoxFit.cover,
  });
  final String url, label;
  final BoxFit fit;
  @override
  Widget build(BuildContext context) {
    final source = marketplaceImageUrl(url);
    final placeholder = ColoredBox(
      color: Colors.indigo.shade50,
      child: const Center(
        child: Icon(Icons.image_outlined, color: Colors.indigo, size: 36),
      ),
    );
    return source == null
        ? placeholder
        : Image.network(
            source,
            fit: fit,
            semanticLabel: label,
            errorBuilder: (_, _, _) => placeholder,
          );
  }
}

class StoreAvatar extends StatelessWidget {
  const StoreAvatar({super.key, required this.store, this.radius = 24});
  final MapStore store;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final urls = [
      store.logoImageUrl,
      store.coverImageUrl,
      ...store.products.map((p) => p.imageUrl),
    ];
    final url = urls.map(marketplaceImageUrl).whereType<String>().firstOrNull;
    final initials = store.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .take(2)
        .map((s) => s.characters.first)
        .join()
        .toUpperCase();
    final fallback = ColoredBox(
      color: Colors.indigo.shade50,
      child: Center(
        child: Text(
          initials,
          style: TextStyle(
            fontSize: radius * .65,
            color: Colors.indigo,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
    return Semantics(
      label: '${store.name} зураг',
      image: true,
      child: SizedBox.square(
        dimension: radius * 2,
        child: ClipOval(
          child: url == null
              ? fallback
              : Image.network(
                  url,
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => fallback,
                ),
        ),
      ),
    );
  }
}
