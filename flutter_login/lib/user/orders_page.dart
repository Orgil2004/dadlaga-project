import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher_string.dart';

import 'marketplace_api.dart';
import 'shared_widgets.dart';
import 'store_catalog.dart';

class OrderFormPage extends StatefulWidget {
  const OrderFormPage({
    super.key,
    required this.store,
    required this.product,
    this.api,
  });
  final MapStore store;
  final StoreProduct product;
  final MarketplaceApi? api;
  @override
  State<OrderFormPage> createState() => _OrderFormPageState();
}

class _OrderFormPageState extends State<OrderFormPage> {
  late final api = widget.api ?? MarketplaceApi();
  final form = GlobalKey<FormState>();
  final phone = TextEditingController(),
      address = TextEditingController(),
      notes = TextEditingController();
  int quantity = 1;
  String fulfillment = 'visit';
  DateTime? scheduled;
  bool saving = false;
  String? error;
  @override
  void dispose() {
    phone.dispose();
    address.dispose();
    notes.dispose();
    super.dispose();
  }

  Future<void> chooseTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
      initialDate: scheduled ?? now.add(const Duration(days: 1)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: scheduled == null
          ? const TimeOfDay(hour: 10, minute: 0)
          : TimeOfDay.fromDateTime(scheduled!),
    );
    if (time != null && mounted)
      setState(
        () => scheduled = DateTime(
          date.year,
          date.month,
          date.day,
          time.hour,
          time.minute,
        ),
      );
  }

  Future<void> submit() async {
    if (saving || !form.currentState!.validate()) return;
    if (widget.product.isService &&
        (scheduled == null || !scheduled!.isAfter(DateTime.now()))) {
      setState(() => error = 'Үйлчлүүлэх ирээдүйн огноо, цагаа сонгоно уу.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final order = await api.createOrder({
        'product': widget.product.id,
        'quantity': quantity,
        'contact_phone': phone.text.trim(),
        'fulfillment': fulfillment,
        'address': address.text.trim(),
        'notes': notes.text.trim(),
        'scheduled_for': scheduled?.toUtc().toIso8601String(),
      });
      if (!mounted) return;
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => PaymentPage(order: order, api: api),
        ),
      );
    } catch (failure) {
      if (mounted) setState(() => error = failure.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.product.isService ? 'Цаг захиалах' : 'Захиалга өгөх'),
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Form(
          key: form,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              PageHeading(
                widget.product.name,
                '${widget.store.name}\n${widget.store.address}',
              ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tugrik(widget.product.price * quantity),
                        style: const TextStyle(
                          fontSize: 28,
                          color: Colors.indigo,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        widget.product.isService
                            ? '${widget.product.durationMinutes} минут · Үйлчилгээний төлбөр'
                            : 'Барааны дүн · ${tugrik(widget.product.price)} × $quantity',
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Төлбөрийг байгууллагын өөрийн QPay дансанд төлнө.',
                        style: TextStyle(color: Colors.blueGrey),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              if (!widget.product.isService) ...[
                DropdownButtonFormField<int>(
                  initialValue: quantity,
                  decoration: const InputDecoration(labelText: 'Тоо ширхэг'),
                  items: [
                    for (var value = 1; value <= 99; value++)
                      DropdownMenuItem(value: value, child: Text('$value')),
                  ],
                  onChanged: saving
                      ? null
                      : (value) => setState(() => quantity = value!),
                ),
                const SizedBox(height: 20),
                DropdownButtonFormField<String>(
                  initialValue: fulfillment,
                  decoration: const InputDecoration(
                    labelText: 'Хүлээн авах хэлбэр',
                  ),
                  items: const [
                    DropdownMenuItem(value: 'visit', child: Text('Очиж авах')),
                    DropdownMenuItem(
                      value: 'delivery',
                      child: Text('Хүргэлтээр авах'),
                    ),
                  ],
                  onChanged: saving
                      ? null
                      : (value) => setState(() => fulfillment = value!),
                ),
                const SizedBox(height: 20),
              ],
              if (widget.product.isService) ...[
                OutlinedButton.icon(
                  onPressed: saving ? null : chooseTime,
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: Text(
                    scheduled == null
                        ? 'Огноо, цаг сонгох'
                        : dateLabel(scheduled!.toIso8601String()),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Цагийн захиалгыг байгууллага баталгаажуулна.',
                  style: TextStyle(color: Colors.blueGrey),
                ),
                const SizedBox(height: 20),
              ],
              TextFormField(
                controller: phone,
                keyboardType: TextInputType.phone,
                maxLength: 20,
                decoration: const InputDecoration(
                  labelText: 'Холбоо барих утас *',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
                validator: (value) =>
                    RegExp(r'^\+?[0-9 -]{8,20}$').hasMatch(value?.trim() ?? '')
                    ? null
                    : 'Зөв утасны дугаар оруулна уу.',
              ),
              const SizedBox(height: 20),
              if (fulfillment == 'delivery') ...[
                TextFormField(
                  controller: address,
                  maxLines: 3,
                  maxLength: 500,
                  decoration: const InputDecoration(
                    labelText: 'Хүргүүлэх хаяг *',
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Дэлгэрэнгүй хаягаа оруулна уу.'
                      : null,
                ),
                const Text(
                  'Хүргэлтийн боломж, нэмэлт үнийг байгууллагатай тохиролцоно.',
                  style: TextStyle(color: Colors.blueGrey),
                ),
                const SizedBox(height: 20),
              ],
              TextFormField(
                controller: notes,
                maxLength: 2000,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Нэмэлт хүсэлт, тайлбар',
                ),
              ),
              const SizedBox(height: 24),
              if (error != null) ...[
                Text(error!, style: const TextStyle(color: Colors.red)),
                const SizedBox(height: 16),
              ],
              FilledButton.icon(
                key: const ValueKey('order-submit'),
                onPressed: saving ? null : submit,
                icon: const Icon(Icons.qr_code),
                label: Text(
                  saving ? 'Хадгалж байна…' : 'Захиалга үүсгэж QPay-аар төлөх',
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class PaymentPage extends StatefulWidget {
  const PaymentPage({
    super.key,
    required this.order,
    this.api,
    this.promotion = false,
  });
  final bool promotion;
  final Map<String, dynamic> order;
  final MarketplaceApi? api;
  @override
  State<PaymentPage> createState() => _PaymentPageState();
}

class _PaymentPageState extends State<PaymentPage> {
  late final api = widget.api ?? MarketplaceApi();
  Map<String, dynamic>? invoice;
  String? error;
  bool loading = true, checking = false, paid = false;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final data = widget.promotion
          ? await api.promotionInvoice(widget.order['id'] as int)
          : await api.invoice(widget.order['id'] as int);
      if (!mounted) return;
      setState(() {
        invoice = data;
        paid = data['paid'] == true;
      });
      timer?.cancel();
      if (!paid)
        timer = Timer.periodic(const Duration(seconds: 15), (_) => check());
    } catch (failure) {
      if (mounted) setState(() => error = failure.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> check() async {
    if (checking || paid || invoice == null) return;
    setState(() => checking = true);
    try {
      final verified = widget.promotion
          ? await api.checkPromotionPayment(widget.order['id'] as int)
          : await api.checkPayment(widget.order['id'] as int);
      if (!mounted) return;
      setState(() {
        paid = verified;
        error = null;
      });
      if (paid) timer?.cancel();
    } catch (failure) {
      if (mounted) setState(() => error = failure.toString());
    } finally {
      if (mounted) setState(() => checking = false);
    }
  }

  Future<void> openBank(String link) async {
    final scheme = Uri.tryParse(link)?.scheme.toLowerCase();
    try {
      if (scheme == null ||
          scheme.isEmpty ||
          ['javascript', 'data', 'file'].contains(scheme) ||
          !await launchUrlString(link, mode: LaunchMode.externalApplication)) {
        throw const FormatException();
      }
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Банкны апп нээгдсэнгүй. Банкны аппынхаа QPay хэсгээр QR уншуулна уу.',
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('QPay төлбөр')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            PageHeading(
              widget.order['reference'] as String,
              '${widget.order['organization_name']} · ${widget.order['product_name']}',
            ),
            Text(
              tugrik(num.parse(widget.order['total_price'].toString())),
              style: const TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                color: Colors.indigo,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              widget.promotion
                  ? 'VIP төлбөр платформын дансанд орно. Төлбөр баталгаажсаны дараа байршуулалтын хугацаа эхэлнэ.'
                  : 'Захиалга хадгалагдсан. Төлбөрийн төлөв QPay серверээс баталгаажна.',
              style: TextStyle(color: Colors.blueGrey),
            ),
            const SizedBox(height: 24),
            if (loading) const Center(child: CircularProgressIndicator()),
            if (paid) ...[
              const Icon(Icons.check_circle, size: 72, color: Colors.teal),
              const SizedBox(height: 16),
              const Text(
                'Төлбөр баталгаажлаа',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Text(
                widget.promotion
                    ? 'VIP төлбөр баталгаажсан. Хугацааг «VIP байршуулалт» хэсгээс харна уу.'
                    : 'Байгууллага захиалгыг тань баталгаажуулна. «Миний захиалга» хэсгээс явцыг харна уу.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Буцах'),
              ),
            ] else if (invoice != null) ...[
              Center(
                child: Container(
                  color: Colors.white,
                  padding: const EdgeInsets.all(16),
                  child: Image.memory(
                    base64Decode(
                      (invoice!['qr_image'] as String).split(',').last,
                    ),
                    width: 260,
                    height: 260,
                    errorBuilder: (_, _, _) => const SizedBox(
                      height: 100,
                      child: Center(
                        child: Text(
                          'QR зураг ачаалагдсангүй. Банкны холбоос ашиглана уу.',
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Банкны аппын QPay хэсгээр QR уншуулах эсвэл банкаа сонгоно уу.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (final bank in jsonRows(invoice!['urls'] ?? []))
                    OutlinedButton(
                      onPressed: () => openBank(bank['link'] as String),
                      child: Text(
                        (bank['description'] ?? bank['name'] ?? 'Банк')
                            as String,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: checking ? null : check,
                icon: const Icon(Icons.refresh),
                label: Text(checking ? 'Шалгаж байна…' : 'Төлбөр шалгах'),
              ),
              TextButton(
                onPressed: () => Clipboard.setData(
                  ClipboardData(text: invoice!['qr_text'] as String? ?? ''),
                ),
                child: const Text('QR утга хуулах'),
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: 20),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    error!,
                    style: const TextStyle(color: Colors.deepOrange),
                  ),
                ),
              ),
              if (invoice == null)
                TextButton(
                  onPressed: loading ? null : load,
                  child: const Text('Нэхэмжлэл дахин авах'),
                ),
              const SizedBox(height: 8),
              Text(
                widget.promotion
                    ? 'Хүсэлт «VIP байршуулалт» хэсэгт хадгалагдсан. Тэндээс дахин төлөх боломжтой.'
                    : 'Захиалга «Миний захиалга» хэсэгт хадгалагдсан. Тэндээс дараа төлөх боломжтой.',
                style: TextStyle(color: Colors.blueGrey),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

class OrdersPage extends StatefulWidget {
  const OrdersPage({super.key, this.api, this.initialProvider = false});
  final MarketplaceApi? api;
  final bool initialProvider;
  @override
  State<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends State<OrdersPage> {
  late final api = widget.api ?? MarketplaceApi();
  List<Map<String, dynamic>> orders = [];
  late bool provider = widget.initialProvider;
  bool loading = false;
  String? error;
  final busy = <int>{};
  int generation = 0;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    load();
    timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!loading && busy.isEmpty) load();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    final revision = ++generation;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final rows = await api.orders(provider: provider);
      if (mounted && revision == generation) setState(() => orders = rows);
    } catch (failure) {
      if (mounted && revision == generation)
        setState(() => error = failure.toString());
    } finally {
      if (mounted && revision == generation) setState(() => loading = false);
    }
  }

  Future<void> status(Map<String, dynamic> order, String status) async {
    final id = order['id'] as int;
    if (busy.contains(id)) return;
    setState(() => busy.add(id));
    try {
      await api.orderStatus(id, status);
      await load();
    } catch (failure) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(failure.toString())));
    } finally {
      if (mounted) setState(() => busy.remove(id));
    }
  }

  Future<void> pay(Map<String, dynamic> order) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PaymentPage(order: order, api: api),
      ),
    );
    if (mounted) load();
  }

  Future<void> verifyPayment(Map<String, dynamic> order) async {
    final id = order['id'] as int;
    if (busy.contains(id)) return;
    setState(() => busy.add(id));
    try {
      final paid = await api.checkPayment(id);
      await load();
      if (!paid && mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Төлбөр хараахан баталгаажаагүй байна.'),
          ),
        );
    } catch (failure) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(failure.toString())));
    } finally {
      if (mounted) setState(() => busy.remove(id));
    }
  }

  Future<void> review(Map<String, dynamic> order) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ReviewDialog(order: order, api: api),
    );
    if (saved == true && mounted) load();
  }

  Widget orderCard(Map<String, dynamic> order) {
    final state = order['status'] as String;
    final paid = order['payment_status'] == 'paid';
    final active = ['pending', 'confirmed'].contains(state);
    final providerOrder = order['is_provider'] == true;
    final isBusy = busy.contains(order['id']);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    order['reference'] as String,
                    style: const TextStyle(color: Colors.blueGrey),
                  ),
                  Chip(label: Text(orderStatuses[state] ?? state)),
                  Text(
                    paid ? 'Төлбөр төлөгдсөн' : 'Төлбөр хүлээгдэж байна',
                    style: TextStyle(
                      color: paid ? Colors.teal : Colors.deepOrange,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                order['product_name'] as String,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                providerOrder
                    ? 'Захиалагч: ${order['customer_name']}'
                    : order['organization_name'] as String,
              ),
              const SizedBox(height: 8),
              Text(
                '${tugrik(num.parse(order['total_price'].toString()))} · ${order['quantity']} ширхэг',
                style: const TextStyle(
                  color: Colors.indigo,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (order['scheduled_for'] != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Үйлчлүүлэх цаг: ${dateLabel(order['scheduled_for'] as String)}',
                  ),
                ),
              const SizedBox(height: 8),
              Text('Үүсгэсэн: ${dateLabel(order['created_at'] as String?)}'),
              const SizedBox(height: 8),
              SelectableText(
                'Холбоо барих: ${providerOrder ? order['contact_phone'] : order['organization_phone']}',
              ),
              const SizedBox(height: 8),
              Text(
                order['fulfillment'] == 'delivery'
                    ? 'Хүргүүлэх: ${order['address']}'
                    : 'Очиж авах / үйлчлүүлэх: ${order['organization_address']}',
              ),
              if ((order['notes'] as String? ?? '').isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('Тэмдэглэл: ${order['notes']}'),
                ),
              if (order['review'] != null)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    'Таны үнэлгээ: ${order['review']['rating']}/5 · ${order['review']['text']}',
                  ),
                ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  if (!providerOrder && !paid && active)
                    FilledButton.icon(
                      onPressed: isBusy ? null : () => pay(order),
                      icon: const Icon(Icons.qr_code),
                      label: const Text('QPay-аар төлөх'),
                    ),
                  if (providerOrder &&
                      !paid &&
                      active &&
                      order['has_invoice'] == true)
                    OutlinedButton.icon(
                      onPressed: isBusy ? null : () => verifyPayment(order),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Төлбөр шалгах'),
                    ),
                  if (providerOrder && paid && state == 'pending')
                    FilledButton(
                      onPressed: isBusy
                          ? null
                          : () => status(order, 'confirmed'),
                      child: const Text('Баталгаажуулах'),
                    ),
                  if (providerOrder && paid && state == 'confirmed')
                    FilledButton(
                      onPressed: isBusy
                          ? null
                          : () => status(order, 'completed'),
                      child: const Text('Гүйцэтгэсэн'),
                    ),
                  if (!paid && active)
                    OutlinedButton(
                      onPressed: isBusy
                          ? null
                          : () => status(order, 'cancelled'),
                      child: const Text('Цуцлах'),
                    ),
                  if (order['can_review'] == true)
                    FilledButton.icon(
                      onPressed: () => review(order),
                      icon: const Icon(Icons.rate_review_outlined),
                      label: const Text('Үнэлгээ, сэтгэгдэл'),
                    ),
                ],
              ),
              if (paid && active)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'Төлөгдсөн захиалгын цуцлалт, буцаалтаар байгууллагатай холбогдоно уу.',
                    style: TextStyle(color: Colors.blueGrey, fontSize: 13),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: load,
    child: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const PageHeading(
          'Захиалга',
          'Захиалга, цагийн хуваарь, төлбөр болон гүйцэтгэлийн явцаа хянаарай.',
        ),
        if (api.client.organizationId != null)
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Миний захиалга'),
                selected: !provider,
                onSelected: (_) {
                  setState(() {
                    provider = false;
                    orders = [];
                  });
                  load();
                },
              ),
              ChoiceChip(
                label: const Text('Ирсэн захиалга'),
                selected: provider,
                onSelected: (_) {
                  setState(() {
                    provider = true;
                    orders = [];
                  });
                  load();
                },
              ),
            ],
          ),
        const SizedBox(height: 16),
        if (loading) const LinearProgressIndicator(),
        if (error != null) ...[
          Text(error!, style: const TextStyle(color: Colors.deepOrange)),
          TextButton(onPressed: load, child: const Text('Дахин оролдох')),
        ],
        if (!loading && orders.isEmpty && error == null)
          const EmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'Захиалга алга',
            subtitle: 'Байгууллагын бараа, үйлчилгээнээс захиалга өгнө үү.',
          ),
        ...orders.map(orderCard),
      ],
    ),
  );
}

class ReviewDialog extends StatefulWidget {
  const ReviewDialog({super.key, required this.order, required this.api});
  final Map<String, dynamic> order;
  final MarketplaceApi api;
  @override
  State<ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<ReviewDialog> {
  final text = TextEditingController();
  int rating = 5;
  bool saving = false;
  String? error;
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (saving) return;
    if (text.text.trim().isEmpty) {
      setState(() => error = 'Сэтгэгдлээ бичнэ үү.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.api.review(
        widget.order['id'] as int,
        rating,
        text.text.trim(),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (failure) {
      if (mounted) setState(() => error = failure.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Үнэлгээ, сэтгэгдэл'),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.order['product_name'] as String),
            const SizedBox(height: 12),
            Wrap(
              children: [
                for (var value = 1; value <= 5; value++)
                  IconButton(
                    tooltip: '$value од',
                    onPressed: saving
                        ? null
                        : () => setState(() => rating = value),
                    icon: Icon(
                      value <= rating ? Icons.star : Icons.star_border,
                      color: Colors.amber.shade700,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: text,
              maxLength: 2000,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Сэтгэгдэл'),
            ),
            if (error != null)
              Text(error!, style: const TextStyle(color: Colors.red)),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: saving ? null : () => Navigator.pop(context),
        child: const Text('Болих'),
      ),
      FilledButton(
        onPressed: saving ? null : submit,
        child: Text(saving ? 'Хадгалж байна…' : 'Нийтлэх'),
      ),
    ],
  );
}
