import 'package:flutter/material.dart';

import 'marketplace_api.dart';
import 'orders_page.dart';
import 'shared_widgets.dart';
import 'store_catalog.dart';

class PromotionsPage extends StatefulWidget {
  const PromotionsPage({
    super.key,
    required this.api,
    required this.offers,
    this.initialProduct,
  });
  final MarketplaceApi api;
  final List<Map<String, dynamic>> offers;
  final int? initialProduct;
  @override
  State<PromotionsPage> createState() => _PromotionsPageState();
}

class _PromotionsPageState extends State<PromotionsPage> {
  List<Map<String, dynamic>> plans = [], promotions = [];
  late int? product = widget.initialProduct;
  int? plan;
  bool loading = true, busy = false, ready = false;
  String? error;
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
      final data = await widget.api.promotions();
      if (!mounted) return;
      setState(() {
        plans = jsonRows(data['plans']);
        if (!plans.any((item) => item['id'] == plan)) plan = null;
        promotions = jsonRows(data['promotions']);
        ready = data['qpay_ready'] == true;
      });
    } catch (failure) {
      if (mounted) setState(() => error = failure.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> pay(Map<String, dynamic> promotion) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PaymentPage(
          api: widget.api,
          promotion: true,
          order: {
            'id': promotion['id'],
            'reference': 'VIP-${promotion['id']}',
            'organization_name': 'Хаана Вэ? платформ',
            'product_name': promotion['product_name'],
            'total_price': promotion['amount'],
          },
        ),
      ),
    );
    if (mounted) await load();
  }

  Future<void> create() async {
    if (busy || product == null || plan == null || !ready) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final promotion = await widget.api.createPromotion(product!, plan!);
      if (mounted) await pay(promotion);
    } catch (failure) {
      if (mounted) setState(() => error = failure.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> cancel(Map<String, dynamic> promotion) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Төлөгдөөгүй VIP хүсэлтийг цуцлах уу?'),
        content: Text(promotion['product_name'] as String),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Буцах'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Цуцлах'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    setState(() => busy = true);
    try {
      await widget.api.cancelPromotion(promotion['id'] as int);
      if (mounted) await load();
    } catch (failure) {
      if (mounted) setState(() => error = failure.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final offers = widget.offers
        .where((offer) => offer['is_active'] != false)
        .toList();
    final selected = plans.where((p) => p['id'] == plan).firstOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text('VIP байршуулалт')),
      body: RefreshIndicator(
        onRefresh: load,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const PageHeading(
              'Бараагаа VIP болгох',
              'Төлбөр баталгаажсан бараа нүүр болон хайлтад түрүүлж харагдана. Үнэ, хугацааг платформын админ тохируулна.',
            ),
            if (loading) const LinearProgressIndicator(),
            if (error != null) ...[
              Text(error!, style: const TextStyle(color: Colors.deepOrange)),
              TextButton(onPressed: load, child: const Text('Дахин оролдох')),
            ],
            if (!loading && plans.isEmpty)
              const Text(
                'VIP багц хараахан идэвхжээгүй. Платформын админ үнэ, хугацааг тохируулсны дараа багцууд энд гарна.',
              ),
            if (!loading && !ready)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'Платформын VIP төлбөрийн QPay холболт хараахан бэлэн болоогүй байна. Админтай холбогдоно уу.',
                ),
              ),
            if (offers.isEmpty)
              const Text(
                'Эхлээд дэлгүүртээ бараа, үйлчилгээ эсвэл хоол нэмнэ үү.',
              ),
            if (offers.isNotEmpty && plans.isNotEmpty) ...[
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                initialValue: product,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Бараа / үйлчилгээ / хоол',
                ),
                items: [
                  for (final offer in offers)
                    DropdownMenuItem(
                      value: offer['id'] as int,
                      child: Text(
                        offer['name'] as String,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: busy
                    ? null
                    : (value) => setState(() => product = value),
              ),
              const SizedBox(height: 20),
              DropdownButtonFormField<int>(
                initialValue: plan,
                key: ValueKey(
                  'vip-plans-${plans.map((item) => item['id']).join(',')}',
                ),
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'VIP багц'),
                items: [
                  for (final item in plans)
                    DropdownMenuItem(
                      value: item['id'] as int,
                      child: Text(
                        '${item['name']} · ${item['duration_days']} хоног · ${tugrik(num.parse(item['price'].toString()))}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: busy
                    ? null
                    : (value) => setState(() => plan = value),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: busy || !ready || product == null || plan == null
                    ? null
                    : create,
                icon: const Icon(Icons.workspace_premium_outlined),
                label: Text(
                  selected == null
                      ? 'VIP багц сонгох'
                      : 'VIP авах · ${tugrik(num.parse(selected['price'].toString()))}',
                ),
              ),
            ],
            const SizedBox(height: 28),
            for (final item in promotions)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item['product_name'] as String,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${item['plan_name']} · ${item['duration_days']} хоног · ${tugrik(num.parse(item['amount'].toString()))}',
                      ),
                      const SizedBox(height: 8),
                      Text(
                        const {
                              'pending': 'Төлбөр хүлээж байна',
                              'active': 'VIP идэвхтэй',
                              'expired': 'Хугацаа дууссан',
                              'scheduled': 'Сунгалтын хугацаа хүлээгдэж байна',
                              'cancelled': 'Цуцалсан',
                            }[item['status']] ??
                            '',
                      ),
                      if (item['starts_at'] != null)
                        Text(
                          '${dateLabel(item['starts_at'] as String)} → ${dateLabel(item['ends_at'] as String)}',
                        ),
                      if (item['status'] == 'pending')
                        Wrap(
                          spacing: 10,
                          children: [
                            FilledButton(
                              onPressed: busy || !ready
                                  ? null
                                  : () => pay(item),
                              child: Text(
                                'Төлөх · ${tugrik(num.parse(item['amount'].toString()))}',
                              ),
                            ),
                            TextButton(
                              onPressed: busy ? null : () => cancel(item),
                              child: const Text('Хүсэлт цуцлах'),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
