import 'package:flutter/material.dart';

import 'marketplace_api.dart';
import 'shared_widgets.dart';
import 'store_catalog.dart';
import 'store_detail_page.dart';
import 'workspace.dart';
import 'create_listing_page.dart';

class SellerStorePage extends StatefulWidget {
  const SellerStorePage({
    super.key,
    required this.sellerId,
    required this.workspace,
    required this.repository,
    required this.onOpen,
  });
  final int sellerId;
  final UserWorkspace workspace;
  final StoreRepository repository;
  final ValueChanged<Listing> onOpen;
  @override
  State<SellerStorePage> createState() => _SellerStorePageState();
}

class _SellerStorePageState extends State<SellerStorePage> {
  Future<void> addListing() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (routeContext) => Scaffold(
          appBar: AppBar(title: const Text('Бараа / зар нэмэх')),
          body: CreateListingPage(
            workspace: widget.workspace,
            onCreated: () => Navigator.pop(routeContext),
          ),
        ),
      ),
    );
    if (mounted) await load();
  }

  Map<String, dynamic>? seller;
  String? error;
  bool loading = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final data = await MarketplaceApi(client: widget.workspace.api)
          .seller(widget.sellerId);
      if (mounted) setState(() => seller = data);
    } catch (failure) {
      if (mounted) setState(() => error = failure.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> openBusiness() async {
    try {
      final store = await widget.repository.fetchStore(
        seller!['organization'] as int,
      );
      if (mounted)
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => StoreDetailPage(
              store: store,
              repository: widget.repository,
              distanceLabel: '',
            ),
          ),
        );
    } catch (failure) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(failure.toString())));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        seller == null
            ? 'Худалдагчийн дэлгүүр'
            : '${seller!['name']} · Дэлгүүр',
      ),
    ),
    body: RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          if (loading) const LinearProgressIndicator(),
          if (error != null) ...[
            Text(error!),
            TextButton(onPressed: load, child: const Text('Дахин оролдох')),
          ],
          if (seller != null) ...[
            PageHeading(
              '${seller!['name']} · Хувийн дэлгүүр',
              'Энэ худалдагчийн нийтэлсэн бараа, зарууд.',
            ),
            if (widget.workspace.api.userId == widget.sellerId)
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  onPressed: addListing,
                  icon: const Icon(Icons.add),
                  label: const Text('Дэлгүүртээ бараа, зар нэмэх'),
                ),
              ),
            if ((seller!['listings'] as List).isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text('Одоогоор бараа, зар нэмээгүй байна.'),
              ),
            if (seller!['organization'] != null)
              Card(
                child: ListTile(
                  title: Text(seller!['organization_name'] as String),
                  subtitle: Text(
                    'Үндсэн хаяг: ${seller!['organization_address']}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: openBusiness,
                ),
              ),
            const SizedBox(height: 16),
            ListingGrid(
              listings: jsonRows(seller!['listings'])
                  .map(Listing.fromJson)
                  .toList(),
              workspace: widget.workspace,
              onOpen: widget.onOpen,
            ),
          ],
        ],
      ),
    ),
  );
}
