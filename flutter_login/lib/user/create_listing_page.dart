import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'shared_widgets.dart';
import 'marketplace_api.dart';
import 'workspace.dart';
import 'image_upload_field.dart';

class CreateListingPage extends StatefulWidget {
  const CreateListingPage({
    super.key,
    required this.workspace,
    required this.onCreated,
    this.onBusiness,
  });
  final UserWorkspace workspace;
  final VoidCallback onCreated;
  final VoidCallback? onBusiness;

  @override
  State<CreateListingPage> createState() => _CreateListingPageState();
}

class _CreateListingPageState extends State<CreateListingPage> {
  final formKey = GlobalKey<FormState>();
  final title = TextEditingController(), price = TextEditingController();
  final address = TextEditingController(),
      description = TextEditingController();
  final latitude = TextEditingController(text: '47.9185');
  final longitude = TextEditingController(text: '106.9177');
  late String category = widget.workspace.categories.firstOrNull ?? '';
  bool saving = false;
  String kind = 'goods';
  bool negotiable = false;
  final image = TextEditingController();
  int? imageId;
  bool uploading = false;

  List<String> get categories => widget.workspace.categories;

  @override
  void dispose() {
    for (final field in [
      title,
      price,
      address,
      description,
      latitude,
      longitude,
      image,
    ]) {
      field.dispose();
    }
    super.dispose();
  }

  String? requiredValue(String? value) =>
      value == null || value.trim().isEmpty ? 'Энэ талбарыг бөглөнө үү' : null;

  Future<void> submit() async {
    if (saving || uploading || !formKey.currentState!.validate()) return;
    if (image.text.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Зарын зургаа сонгоно уу.')));
      return;
    }
    setState(() => saving = true);
    await widget.workspace.addListing(
      Listing(
        id: '',
        title: title.text.trim(),
        category: category,
        price: int.tryParse(price.text) ?? 0,
        kind: kind,
        negotiable: negotiable,
        imageUrl: image.text.trim(),
        imageId: imageId,
        address: address.text.trim(),
        description: description.text.trim(),
        owner: widget.workspace.name,
        latitude: double.parse(latitude.text.trim()),
        longitude: double.parse(longitude.text.trim()),
        isMine: true,
      ),
    );
    if (!mounted) return;
    if (widget.workspace.storageError != null) {
      setState(() => saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(widget.workspace.storageError!)));
      return;
    }
    formKey.currentState!.reset();
    for (final field in [title, price, address, description, image]) {
      field.clear();
    }
    latitude.text = '47.9185';
    longitude.text = '106.9177';
    setState(() {
      saving = false;
      imageId = null;
      negotiable = false;
      kind = 'goods';
      category = categories.firstOrNull ?? '';
    });
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Зар хадгалагдлаа.')));
    widget.onCreated();
  }

  Widget field(
    TextEditingController controller,
    String label, {
    int lines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: TextFormField(
      controller: controller,
      decoration: InputDecoration(labelText: label),
      maxLines: lines,
      maxLength: lines > 1 ? 2000 : 150,
      validator: requiredValue,
    ),
  );

  Widget coordinate(
    TextEditingController controller,
    String label,
    double min,
    double max,
  ) => TextFormField(
    controller: controller,
    decoration: InputDecoration(labelText: label),
    keyboardType: const TextInputType.numberWithOptions(
      decimal: true,
      signed: true,
    ),
    validator: (value) {
      final number = double.tryParse(value?.trim() ?? '');
      return number == null || !number.isFinite || number < min || number > max
          ? '$min – $max хооронд оруулна уу'
          : null;
    },
  );

  @override
  Widget build(BuildContext context) {
    // Admin may rename or hide categories while this page is open.
    if (categories.isEmpty) {
      return const EmptyState(
        icon: Icons.category_outlined,
        title: 'Ангилал олдсонгүй',
        subtitle: 'Мэдээллээ шинэчлэх эсвэл админд хандаж ангилал нэмүүлнэ үү.',
      );
    }
    if (!categories.contains(category)) category = categories.first;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const PageHeading(
          'Зар нэмэх',
          'Бараа, үйлчилгээ, үл хөдлөх, ажил, тээврийн хэрэгсэл болон бусад зараа нэмээрэй.',
        ),
        if (widget.onBusiness != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: widget.onBusiness,
                icon: const Icon(Icons.add_business_outlined),
                label: Text(
                  widget.workspace.api.organizationId == null
                      ? 'Өөрийн дэлгүүр / хоолны газар нээх'
                      : 'Дэлгүүрийн бараа / хоолны меню нэмэх',
                ),
              ),
            ),
          ),
        Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Form(
                  key: formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Таны зар бусад хэрэглэгчид харагдана.',
                        style: TextStyle(color: Colors.blueGrey),
                      ),
                      const SizedBox(height: 24),
                      DropdownButtonFormField<String>(
                        key: ValueKey('kind-$kind'),
                        isExpanded: true,
                        initialValue: kind,
                        decoration: const InputDecoration(
                          labelText: 'Зарын төрөл *',
                        ),
                        items: [
                          for (final entry in listingKinds.entries)
                            DropdownMenuItem(
                              value: entry.key,
                              child: Text(entry.value),
                            ),
                        ],
                        onChanged: (value) => setState(() => kind = value!),
                      ),
                      const SizedBox(height: 20),
                      field(title, 'Зарын гарчиг'),
                      DropdownButtonFormField<String>(
                        key: ValueKey(category),
                        isExpanded: true,
                        initialValue: category,
                        decoration: const InputDecoration(
                          labelText: 'Ангилал *',
                        ),
                        items: [
                          for (final item in categories)
                            DropdownMenuItem(
                              value: item,
                              child: Row(
                                children: [
                                  Icon(categoryIcon(item), size: 20),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      item,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                        onChanged: (value) => setState(() => category = value!),
                      ),
                      const SizedBox(height: 20),
                      TextFormField(
                        controller: price,
                        enabled: !negotiable,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        maxLength: 12,
                        decoration: const InputDecoration(
                          labelText: 'Үнэ *',
                          suffixText: '₮',
                          helperText: 'Үнийн мэдээлэл заавал шаардлагатай.',
                        ),
                        validator: (value) {
                          if (negotiable) return null;
                          if (value == null || value.trim().isEmpty) {
                            return 'Үнийг заавал оруулна уу';
                          }
                          final amount = int.tryParse(value);
                          return amount == null ||
                                  amount <= 0 ||
                                  amount > 999999999999
                              ? 'Зөв үнэ оруулна уу (1–999999999999)'
                              : null;
                        },
                      ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Үнэ тохиролцоно'),
                        value: negotiable,
                        onChanged: (value) =>
                            setState(() => negotiable = value!),
                      ),
                      const SizedBox(height: 20),
                      field(address, 'Байршил / хаяг'),
                      field(description, 'Дэлгэрэнгүй тайлбар', lines: 4),
                      ImageUploadField(
                        api: widget.workspace.api,
                        label: 'Зарын зураг *',
                        url: image.text,
                        enabled: !saving,
                        onBusyChanged: (value) =>
                            setState(() => uploading = value),
                        onChanged: (id, url) => setState(() {
                          imageId = id;
                          image.text = url;
                        }),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'Газрын зургийн цэг',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Анхны цэг Улаанбаатарын төвд байна. Зарынхаа бодит координатаар солино уу.',
                        style: TextStyle(color: Colors.blueGrey),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 16,
                        runSpacing: 16,
                        children: [
                          SizedBox(
                            width: 230,
                            child: coordinate(latitude, 'Өргөрөг', -90, 90),
                          ),
                          SizedBox(
                            width: 230,
                            child: coordinate(longitude, 'Уртраг', -180, 180),
                          ),
                        ],
                      ),
                      const SizedBox(height: 28),
                      FilledButton.icon(
                        key: const ValueKey('listing-submit'),
                        onPressed: saving || uploading ? null : submit,
                        icon: const Icon(Icons.add_circle_outline),
                        label: Text(saving ? 'Хадгалж байна…' : 'Зар нэмэх'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
