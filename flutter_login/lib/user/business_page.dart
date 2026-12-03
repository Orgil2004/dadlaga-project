import 'package:flutter/material.dart';

import 'image_upload_field.dart';
import 'marketplace_images.dart';
import 'promotions_page.dart';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'marketplace_api.dart';
import 'shared_widgets.dart';
import 'store_catalog.dart';
import 'store_detail_page.dart';

class BusinessPage extends StatefulWidget {
  const BusinessPage({
    super.key,
    required this.repository,
    required this.onOrders,
    required this.onChanged,
    this.api,
  });
  final StoreRepository repository;
  final VoidCallback onOrders, onChanged;
  final MarketplaceApi? api;
  @override
  State<BusinessPage> createState() => _BusinessPageState();
}

class _BusinessPageState extends State<BusinessPage> {
  late final api = widget.api ?? MarketplaceApi();
  MapStore? store;
  List<Map<String, dynamic>> offers = [];
  List<AppCategory> categories = [];
  bool loading = true, qpayReady = false;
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
      final data = await Future.wait<dynamic>([
        api.business(),
        widget.repository.fetchCategories(),
      ]);
      final response = data[0] as Map<String, dynamic>;
      final business = response['organization'] == null
          ? null
          : MapStore.fromJson(jsonObject(response['organization']));
      final inventory = business == null
          ? <Map<String, dynamic>>[]
          : await api.offers();
      if (!mounted) return;
      setState(() {
        store = business;
        offers = inventory;
        categories = data[1] as List<AppCategory>;
        qpayReady = response['qpay_ready'] == true;
      });
    } catch (failure) {
      if (mounted) setState(() => error = failure.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> edit() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            BusinessFormPage(api: api, categories: categories, store: store),
      ),
    );
    if (saved == true && mounted) {
      await load();
      widget.onChanged();
    }
  }

  Future<void> editOffer([Map<String, dynamic>? offer]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => OfferFormPage(
          api: api,
          category: store!.category,
          offer: offer,
          isFood: store!.isFood,
        ),
      ),
    );
    if (saved == true && mounted) {
      await load();
      widget.onChanged();
    }
  }

  Future<void> promote({int? product}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            PromotionsPage(api: api, offers: offers, initialProduct: product),
      ),
    );
    if (mounted) {
      await load();
      widget.onChanged();
    }
  }

  Future<void> hide(Map<String, dynamic> offer) async {
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Нийтээс нуух уу?'),
        content: Text(
          '${offer['name']} хайлт болон байгууллагын хуудаснаас нуугдана. Өмнөх захиалгууд хадгалагдана.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Болих'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Нуух'),
          ),
        ],
      ),
    );
    if (agreed != true) return;
    try {
      await api.hideOffer(offer['id'] as int);
      if (mounted) {
        await load();
        widget.onChanged();
      }
    } catch (failure) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(failure.toString())));
    }
  }

  Future<void> preview() async {
    try {
      final fresh = await widget.repository.fetchStore(store!.id);
      if (mounted)
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => StoreDetailPage(
              store: fresh,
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
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: load,
    child: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const PageHeading(
          'Миний байгууллага',
          'Өөрийн булан, бараа, үйлчилгээгээ удирдаж захиалга аваарай.',
        ),
        if (loading) const LinearProgressIndicator(),
        if (error != null) ...[
          Text(error!, style: const TextStyle(color: Colors.deepOrange)),
          TextButton(onPressed: load, child: const Text('Дахин оролдох')),
        ],
        if (!loading && store == null && error == null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.storefront_outlined,
                    size: 52,
                    color: Colors.indigo,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Байгууллагаа нэг дор танилцуул',
                    style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Хаяг, байршил, ажиллах цаг, бараа, үйлчилгээтэй тусдаа хуудас нээнэ. Хэрэглэгчид хайлтаар олж, захиалга өгч, үнэлгээ үлдээнэ.',
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: categories.isEmpty ? null : edit,
                    icon: const Icon(Icons.add_business),
                    label: const Text('Байгууллага бүртгүүлэх'),
                  ),
                  if (categories.isEmpty)
                    const Text('Ангилал нэмүүлэхийн тулд админд хандана уу.'),
                ],
              ),
            ),
          ),
        if (store != null) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StoreAvatar(store: store!, radius: 32),
                  const SizedBox(height: 12),
                  Text(
                    store!.name,
                    style: const TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('${store!.category} · ${store!.address}'),
                  const SizedBox(height: 12),
                  Text(
                    store!.isVerified
                        ? 'Баталгаажсан байгууллага'
                        : 'Баталгаажуулалт хүлээгдэж байна',
                    style: TextStyle(
                      color: store!.isVerified
                          ? Colors.teal
                          : Colors.deepOrange,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      FilledButton.icon(
                        onPressed: preview,
                        icon: const Icon(Icons.storefront),
                        label: const Text('Байгууллагын хуудас'),
                      ),
                      OutlinedButton.icon(
                        onPressed: edit,
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Мэдээлэл засах'),
                      ),
                      OutlinedButton.icon(
                        onPressed: widget.onOrders,
                        icon: const Icon(Icons.receipt_long_outlined),
                        label: const Text('Захиалга удирдах'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => promote(),
                        icon: const Icon(Icons.workspace_premium_outlined),
                        label: const Text('VIP байршуулалт'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    qpayReady
                        ? 'QPay холбогдсон'
                        : 'QPay холболт тохируулах шаардлагатай',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: qpayReady ? Colors.teal : Colors.deepOrange,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('Байгууллагын дугаар: ${store!.id}'),
                  const SizedBox(height: 8),
                  Text(
                    qpayReady
                        ? 'Хэрэглэгчийн төлбөр танай байгууллагын QPay дансанд орно.'
                        : 'Танай байгууллагын QPay merchant эрхийг серверийн админд тохируулуулна уу. Нууц утгыг зар, байгууллагын тайлбартаа оруулж болохгүй.',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Wrap(
            spacing: 16,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Бараа, үйлчилгээ',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              FilledButton.icon(
                onPressed: () => editOffer(),
                icon: const Icon(Icons.add),
                label: Text(store!.isFood ? 'Хоол нэмэх' : 'Нэмэх'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (offers.isEmpty)
            const EmptyState(
              icon: Icons.inventory_2_outlined,
              title: 'Бараа, үйлчилгээ нэмээгүй байна',
              subtitle:
                  'Нэмэх товчоор анхны бараа эсвэл үйлчилгээгээ оруулаарай.',
            ),
          for (final offer in offers)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(
                          height: 140,
                          width: 220,
                          child: MarketplacePhoto(
                            url: offer['image_url'] as String? ?? '',
                            label: offer['name'] as String,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        offer['name'] as String,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${offer['kind'] == 'service' ? 'Үйлчилгээ' : 'Бараа'} · ${tugrik(num.parse(offer['price'].toString()))}',
                      ),
                      const SizedBox(height: 8),
                      Text(
                        offer['is_active'] == true
                            ? (offer['in_stock'] == true
                                  ? 'Нийтэд харагдаж байна · Захиалга авна'
                                  : 'Нийтэд харагдаж байна · Захиалга авахгүй')
                            : 'Нуугдсан',
                        style: const TextStyle(color: Colors.blueGrey),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          TextButton.icon(
                            onPressed: () => editOffer(offer),
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('Засах'),
                          ),
                          if (offer['is_active'] == true)
                            TextButton.icon(
                              onPressed: () =>
                                  promote(product: offer['id'] as int),
                              icon: const Icon(
                                Icons.workspace_premium_outlined,
                              ),
                              label: const Text('VIP болгох'),
                            ),
                          if (offer['is_active'] == true)
                            TextButton.icon(
                              onPressed: () => hide(offer),
                              icon: const Icon(Icons.visibility_off_outlined),
                              label: const Text('Нуух'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ],
    ),
  );
}

class BusinessFormPage extends StatefulWidget {
  const BusinessFormPage({
    super.key,
    required this.api,
    required this.categories,
    this.store,
  });
  final MarketplaceApi api;
  final List<AppCategory> categories;
  final MapStore? store;
  @override
  State<BusinessFormPage> createState() => _BusinessFormPageState();
}

class _BusinessFormPageState extends State<BusinessFormPage> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.store?.name),
      phone = TextEditingController(text: widget.store?.phone);
  late final address = TextEditingController(text: widget.store?.address),
      district = TextEditingController(text: widget.store?.district);
  late final description = TextEditingController(
        text: widget.store?.description,
      ),
      hours = TextEditingController(text: widget.store?.openingHours);
  late final latitude = TextEditingController(
        text: widget.store?.latitude?.toString(),
      ),
      longitude = TextEditingController(
        text: widget.store?.longitude?.toString(),
      );
  late final keywords = TextEditingController(text: widget.store?.keywords),
      cover = TextEditingController(text: widget.store?.coverImageUrl);
  late String category = widget.store?.category ?? widget.categories.first.name;
  late int? logoImageId = widget.store?.logoImageId;
  late int? coverImageId = widget.store?.coverImageId;
  late String logoImageUrl = widget.store?.logoImageUrl ?? '';
  bool logoBusy = false, coverBusy = false;
  late String kind = widget.store?.kind ?? 'service';
  bool saving = false;
  String? error;
  @override
  void dispose() {
    for (final item in [
      name,
      phone,
      address,
      district,
      description,
      hours,
      latitude,
      longitude,
      keywords,
      cover,
    ]) {
      item.dispose();
    }
    super.dispose();
  }

  Widget field(
    TextEditingController controller,
    String label, {
    bool required = false,
    int lines = 1,
    int max = 255,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: TextFormField(
      controller: controller,
      maxLines: lines,
      maxLength: max,
      decoration: InputDecoration(labelText: label),
      validator: (value) => required && (value == null || value.trim().isEmpty)
          ? 'Энэ талбарыг бөглөнө үү.'
          : null,
    ),
  );

  Future<void> pickLocation() async {
    final lat = double.tryParse(latitude.text),
        lon = double.tryParse(longitude.text);
    final initial =
        lat != null &&
            lon != null &&
            lat.isFinite &&
            lon.isFinite &&
            lat.abs() <= 85 &&
            lon.abs() <= 180
        ? LatLng(lat, lon)
        : null;
    final point = await Navigator.push<LatLng>(
      context,
      MaterialPageRoute(
        builder: (_) => BusinessLocationPicker(initial: initial),
      ),
    );
    if (point != null && mounted)
      setState(() {
        latitude.text = point.latitude.toStringAsFixed(6);
        longitude.text = point.longitude.toStringAsFixed(6);
      });
  }

  Future<void> submit() async {
    if (saving || logoBusy || coverBusy || !form.currentState!.validate())
      return;
    if (logoImageUrl.trim().isEmpty && cover.text.trim().isEmpty) {
      setState(() => error = 'Дэлгүүрийн лого эсвэл зургаа сонгоно уу.');
      return;
    }
    final lat = double.tryParse(latitude.text),
        lon = double.tryParse(longitude.text);
    if (lat == null ||
        lon == null ||
        !lat.isFinite ||
        !lon.isFinite ||
        lat.abs() > 85 ||
        lon.abs() > 180) {
      setState(() => error = 'Газрын зураг дээр бодит байршлаа сонгоно уу.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.api.saveBusiness({
        'name': name.text.trim(),
        'category': category,
        'kind': kind,
        'address': address.text.trim(),
        'district': district.text.trim(),
        'phone': phone.text.trim(),
        'description': description.text.trim(),
        'opening_hours': hours.text.trim(),
        'latitude': lat,
        'longitude': lon,
        'keywords': keywords.text.trim(),
        'logo_image': logoImageId,
        'cover_image': coverImageId,
        'logo_image_url': logoImageId == null ? logoImageUrl : '',
        'cover_image_url': coverImageId == null ? cover.text.trim() : '',
      }, create: widget.store == null);
      if (mounted) Navigator.pop(context, true);
    } catch (failure) {
      if (mounted) setState(() => error = failure.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.store == null
            ? 'Байгууллага бүртгүүлэх'
            : 'Байгууллагын мэдээлэл',
      ),
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Form(
          key: form,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              ImageUploadField(
                key: const ValueKey('business-logo-photo'),
                api: widget.api.client,
                label: 'Дэлгүүрийн лого / зураг *',
                url: logoImageUrl.isNotEmpty ? logoImageUrl : cover.text,
                enabled: !saving,
                onBusyChanged: (value) => setState(() => logoBusy = value),
                onChanged: (id, url) => setState(() {
                  logoImageId = id;
                  logoImageUrl = url;
                }),
              ),
              field(name, 'Байгууллагын нэр *', required: true, max: 200),
              DropdownButtonFormField<String>(
                initialValue: kind,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Байгууллагын төрөл',
                ),
                items: [
                  for (final entry in const {
                    'store': 'Дэлгүүр',
                    'service': 'Үйлчилгээний газар',
                    'food': 'Хоол, кафе',
                    'other': 'Бусад байгууллага',
                  }.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                ],
                onChanged: (value) => setState(() => kind = value!),
              ),
              const SizedBox(height: 18),
              DropdownButtonFormField<String>(
                initialValue: category,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Ангилал *'),
                items: [
                  for (final item in widget.categories)
                    DropdownMenuItem(
                      value: item.name,
                      child: Text(item.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (value) => setState(() => category = value!),
              ),
              const SizedBox(height: 18),
              field(district, 'Хот / дүүрэг / аймаг'),
              field(address, 'Дэлгэрэнгүй хаяг *', required: true),
              field(phone, 'Холбоо барих утас *', required: true, max: 20),
              field(hours, 'Ажиллах цаг', max: 200),
              field(description, 'Танилцуулга', lines: 4, max: 4000),
              field(keywords, 'Хайлтын түлхүүр үгс', max: 500),
              ImageUploadField(
                api: widget.api.client,
                label: 'Нүүр зураг',
                url: cover.text,
                requiredPhoto: false,
                enabled: !saving,
                onBusyChanged: (value) => setState(() => coverBusy = value),
                onChanged: (id, url) => setState(() {
                  coverImageId = id;
                  cover.text = url;
                }),
              ),
              OutlinedButton.icon(
                onPressed: pickLocation,
                icon: const Icon(Icons.map_outlined),
                label: const Text('Газрын зураг дээр байршил сонгох'),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(child: field(latitude, 'Өргөрөг *')),
                  const SizedBox(width: 12),
                  Expanded(child: field(longitude, 'Уртраг *')),
                ],
              ),
              if (error != null) ...[
                Text(error!, style: const TextStyle(color: Colors.red)),
                const SizedBox(height: 16),
              ],
              FilledButton.icon(
                onPressed: saving || logoBusy || coverBusy ? null : submit,
                icon: const Icon(Icons.save_outlined),
                label: Text(saving ? 'Хадгалж байна…' : 'Хадгалах'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class OfferFormPage extends StatefulWidget {
  const OfferFormPage({
    super.key,
    required this.api,
    required this.category,
    this.offer,
    this.isFood = false,
  });
  final MarketplaceApi api;
  final String category;
  final Map<String, dynamic>? offer;
  final bool isFood;
  @override
  State<OfferFormPage> createState() => _OfferFormPageState();
}

class _OfferFormPageState extends State<OfferFormPage> {
  late int? imageId = widget.offer?['image'] as int?;
  bool uploading = false;
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(
        text: widget.offer?['name'] as String?,
      ),
      price = TextEditingController(text: widget.offer?['price']?.toString());
  late final description = TextEditingController(
        text: widget.offer?['description'] as String?,
      ),
      category = TextEditingController(
        text: widget.offer?['category'] as String? ?? widget.category,
      );
  late final image = TextEditingController(
        text: widget.offer?['image_url'] as String?,
      ),
      duration = TextEditingController(
        text: '${widget.offer?['duration_minutes'] ?? 60}',
      );
  late String kind = widget.offer?['kind'] as String? ?? 'product';
  late bool active = widget.offer?['is_active'] as bool? ?? true,
      inStock = widget.offer?['in_stock'] as bool? ?? true;
  bool saving = false;
  String? error;
  @override
  void dispose() {
    for (final field in [name, price, description, category, image, duration]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (saving || uploading || !form.currentState!.validate()) return;
    if (image.text.trim().isEmpty) {
      setState(() => error = 'Бараа, үйлчилгээний зургаа сонгоно уу.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.api.saveOffer({
        'name': name.text.trim(),
        'price': price.text.trim(),
        'description': description.text.trim(),
        'category': category.text.trim(),
        'image': imageId,
        'image_url': imageId == null ? image.text.trim() : '',
        'kind': kind,
        'duration_minutes': int.tryParse(duration.text) ?? 60,
        'is_active': active,
        'in_stock': inStock,
      }, id: widget.offer?['id'] as int?);
      if (mounted) Navigator.pop(context, true);
    } catch (failure) {
      if (mounted) setState(() => error = failure.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.offer == null
            ? (widget.isFood ? 'Менюд хоол нэмэх' : 'Бараа, үйлчилгээ нэмэх')
            : 'Бараа, үйлчилгээ засах',
      ),
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Form(
          key: form,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              DropdownButtonFormField<String>(
                initialValue: kind,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Төрөл'),
                items: [
                  DropdownMenuItem(
                    value: 'product',
                    child: Text(widget.isFood ? 'Хоол / ундаа' : 'Бараа'),
                  ),
                  const DropdownMenuItem(
                    value: 'service',
                    child: Text('Үйлчилгээ / цаг захиалга'),
                  ),
                ],
                onChanged: (value) => setState(() => kind = value!),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: name,
                maxLength: 200,
                decoration: const InputDecoration(labelText: 'Нэр *'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Нэр оруулна уу.'
                    : null,
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: price,
                keyboardType: TextInputType.number,
                maxLength: 12,
                decoration: const InputDecoration(
                  labelText: 'Үнэ *',
                  suffixText: '₮',
                ),
                validator: (value) {
                  final amount = int.tryParse(value ?? '');
                  return amount == null || amount < 1 || amount > 999999999999
                      ? 'Зөв үнэ оруулна уу.'
                      : null;
                },
              ),
              if (kind == 'service') ...[
                const SizedBox(height: 20),
                TextFormField(
                  controller: duration,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Үргэлжлэх хугацаа (минут) *',
                  ),
                  validator: (value) {
                    final minutes = int.tryParse(value ?? '');
                    return minutes == null || minutes < 5 || minutes > 1440
                        ? '5–1440 минутын хооронд оруулна уу.'
                        : null;
                  },
                ),
              ],
              const SizedBox(height: 20),
              TextFormField(
                controller: category,
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'Хайлтын ангилал'),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: description,
                maxLines: 4,
                maxLength: 4000,
                decoration: const InputDecoration(
                  labelText: 'Дэлгэрэнгүй тайлбар',
                ),
              ),
              const SizedBox(height: 20),
              ImageUploadField(
                api: widget.api.client,
                url: image.text,
                label: 'Бараа / үйлчилгээний зураг *',
                enabled: !saving,
                onBusyChanged: (value) => setState(() => uploading = value),
                onChanged: (id, url) => setState(() {
                  imageId = id;
                  image.text = url;
                }),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Нийтэд харагдана'),
                value: active,
                onChanged: (value) => setState(() => active = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  kind == 'service' ? 'Захиалга авч байна' : 'Бэлэн байгаа',
                ),
                value: inStock,
                onChanged: (value) => setState(() => inStock = value),
              ),
              const SizedBox(height: 20),
              if (error != null) ...[
                Text(error!, style: const TextStyle(color: Colors.red)),
                const SizedBox(height: 16),
              ],
              FilledButton.icon(
                onPressed: saving || uploading ? null : submit,
                icon: const Icon(Icons.save_outlined),
                label: Text(saving ? 'Хадгалж байна…' : 'Хадгалах'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class BusinessLocationPicker extends StatefulWidget {
  const BusinessLocationPicker({super.key, this.initial});
  final LatLng? initial;
  @override
  State<BusinessLocationPicker> createState() => _BusinessLocationPickerState();
}

class _BusinessLocationPickerState extends State<BusinessLocationPicker> {
  late LatLng point = widget.initial ?? const LatLng(47.9185, 106.9177);
  late bool chosen = widget.initial != null;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Байршил сонгох')),
    body: Column(
      children: [
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text('Байгууллагынхаа бодит байршил дээр дарна уу.'),
        ),
        Expanded(
          child: FlutterMap(
            options: MapOptions(
              initialCenter: point,
              initialZoom: 14,
              onTap: (_, position) => setState(() {
                point = position;
                chosen = true;
              }),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'mn.haanave.app',
              ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: point,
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
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(
                  '${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}',
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: chosen
                      ? () => Navigator.pop(context, point)
                      : null,
                  child: const Text('Энэ байршлыг сонгох'),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
