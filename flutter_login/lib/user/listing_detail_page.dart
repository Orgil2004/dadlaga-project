import 'package:flutter/material.dart';

import '../api_client.dart';
import 'marketplace_images.dart';
import 'messages_page.dart';
import 'seller_store_page.dart';
import 'store_catalog.dart';
import 'store_detail_page.dart';
import 'workspace.dart';

class ListingDetailPage extends StatefulWidget {
  const ListingDetailPage({
    super.key,
    required this.listing,
    required this.repository,
    this.workspace,
    this.onMap,
    this.onMessage,
  });
  final Listing listing;
  final StoreRepository repository;
  final UserWorkspace? workspace;
  final VoidCallback? onMap;
  final ValueChanged<String>? onMessage;
  @override
  State<ListingDetailPage> createState() => _ListingDetailPageState();
}

class _ListingDetailPageState extends State<ListingDetailPage> {
  late final workspace =
      widget.workspace ?? UserWorkspace(account: '', api: ApiClient.instance);
  bool chatting = false;
  @override
  void initState() {
    super.initState();
    if (widget.workspace == null && workspace.api.authenticated)
      workspace.load();
  }

  @override
  void dispose() {
    if (widget.workspace == null) workspace.dispose();
    super.dispose();
  }

  Future<void> openStore() async {
    final ad = widget.listing;
    try {
      if (ad.organizationId != null) {
        final store = await widget.repository.fetchStore(ad.organizationId!);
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
      } else if (ad.sellerId != null && mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => SellerStorePage(
              sellerId: ad.sellerId!,
              workspace: workspace,
              repository: widget.repository,
              onOpen: (listing) => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ListingDetailPage(
                    listing: listing,
                    repository: widget.repository,
                    workspace: workspace,
                  ),
                ),
              ),
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  bool needLogin() {
    if (workspace.api.authenticated) return false;
    Navigator.pushNamed(context, '/login');
    return true;
  }

  Future<void> chat() async {
    if (chatting || needLogin()) return;
    setState(() => chatting = true);
    final id = await workspace.startChat(widget.listing);
    if (!mounted) return;
    setState(() => chatting = false);
    if (id == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(workspace.storageError ?? 'Мессеж нээж чадсангүй.'),
        ),
      );
      return;
    }
    if (widget.onMessage != null) {
      Navigator.pop(context);
      widget.onMessage!(id);
    } else {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: AppBar(title: const Text('Мессеж')),
            body: MessagesPage(workspace: workspace, conversationId: id),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ad = widget.listing;
    return Scaffold(
      appBar: AppBar(title: Text(ad.title)),
      body: ListenableBuilder(
        listenable: workspace,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(24),
          children: [
            if (ad.imageUrl.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: SizedBox(
                  height: 260,
                  child: MarketplacePhoto(
                    url: ad.imageUrl,
                    label: ad.title,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            const SizedBox(height: 20),
            Text(ad.title, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 10),
            Text(
              ad.priceLabel,
              style: const TextStyle(
                fontSize: 25,
                color: Colors.indigo,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            Text('${ad.category} · ${ad.owner}'),
            const SizedBox(height: 8),
            Text('Зарын байршил: ${ad.address}'),
            const SizedBox(height: 16),
            Text(ad.description),
            const SizedBox(height: 24),
            if (ad.organizationId != null || ad.sellerId != null)
              Card(
                child: ListTile(
                  key: const ValueKey('listing-store-link'),
                  title: Text(
                    ad.organizationName.isEmpty
                        ? '${ad.owner} · Хувийн дэлгүүр'
                        : ad.organizationName,
                  ),
                  subtitle: Text(
                    ad.organizationAddress.isEmpty
                        ? 'Худалдагчийн бусад бараа, зарыг үзэх'
                        : 'Дэлгүүрийн үндсэн хаяг: ${ad.organizationAddress}\nБусад бараа, зарыг үзэх',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: openStore,
                ),
              ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  onPressed: () {
                    if (!needLogin()) workspace.toggleSaved(ad);
                  },
                  icon: Icon(
                    workspace.savedIds.contains(ad.id)
                        ? Icons.bookmark
                        : Icons.bookmark_border,
                  ),
                  label: Text(
                    workspace.savedIds.contains(ad.id)
                        ? 'Хадгалсан'
                        : 'Хадгалах',
                  ),
                ),
                if (widget.onMap != null)
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      widget.onMap!();
                    },
                    icon: const Icon(Icons.map_outlined),
                    label: const Text('Газрын зурагт харах'),
                  ),
                if (!ad.isMine)
                  OutlinedButton.icon(
                    onPressed: chatting ? null : chat,
                    icon: const Icon(Icons.chat_outlined),
                    label: Text(chatting ? 'Нээж байна…' : 'Мессеж бичих'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
