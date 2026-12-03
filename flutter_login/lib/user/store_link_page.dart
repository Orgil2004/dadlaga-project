import 'package:flutter/material.dart';

import 'store_catalog.dart';
import 'store_detail_page.dart';

class StoreLinkPage extends StatefulWidget {
  const StoreLinkPage({super.key, required this.id});
  final int id;
  @override
  State<StoreLinkPage> createState() => _StoreLinkPageState();
}

class _StoreLinkPageState extends State<StoreLinkPage> {
  final repository = StoreRepository();
  MapStore? store;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    repository.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() => error = null);
    try {
      final data = await repository.fetchStore(widget.id);
      if (mounted) setState(() => store = data);
    } catch (failure) {
      if (mounted) setState(() => error = failure.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (store != null)
      return StoreDetailPage(
        store: store!,
        repository: repository,
        distanceLabel: '',
      );
    return Scaffold(
      appBar: AppBar(title: const Text('Байгууллагын хуудас')),
      body: Center(
        child: error == null
            ? const CircularProgressIndicator()
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Байгууллагын мэдээлэл олдсонгүй.'),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: load,
                    child: const Text('Дахин оролдох'),
                  ),
                ],
              ),
      ),
    );
  }
}
