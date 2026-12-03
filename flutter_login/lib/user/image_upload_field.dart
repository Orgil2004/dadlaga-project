import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../api_client.dart';
import 'marketplace_images.dart';

class ImageUploadField extends StatefulWidget {
  const ImageUploadField({
    super.key,
    required this.api,
    required this.url,
    required this.label,
    required this.onChanged,
    required this.onBusyChanged,
    this.requiredPhoto = true,
    this.enabled = true,
  });
  final ApiClient api;
  final String url, label;
  final bool requiredPhoto, enabled;
  final void Function(int id, String url) onChanged;
  final ValueChanged<bool> onBusyChanged;
  @override
  State<ImageUploadField> createState() => _ImageUploadFieldState();
}

class _ImageUploadFieldState extends State<ImageUploadField>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  bool busy = false;
  String? error;
  Future<void> choose(FormFieldState<String> field) async {
    if (busy || !widget.enabled) return;
    setState(() {
      busy = true;
      error = null;
    });
    widget.onBusyChanged(true);
    try {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (file == null || !mounted) return;
      if (await file.length() > 5 * 1024 * 1024) {
        throw const ApiException('Зураг 5 МБ-аас ихгүй байна.');
      }
      if (!mounted) return;
      final result = await widget.api.uploadImage(
        await file.readAsBytes(),
        file.name,
      );
      if (!mounted) return;
      final url = result['url'] as String;
      field.didChange(url);
      widget.onChanged(result['id'] as int, url);
    } catch (failure) {
      if (mounted) setState(() => error = failure.toString());
    } finally {
      if (mounted && busy) {
        setState(() => busy = false);
        widget.onBusyChanged(false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FormField<String>(
      initialValue: widget.url,
      validator: (_) => busy
          ? 'Зургийг оруулж дуустал хүлээнэ үү.'
          : widget.requiredPhoto && widget.url.isEmpty
          ? 'Зургаа сонгоно уу.'
          : null,
      builder: (field) => Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.label,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            if (widget.url.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: 150,
                  width: 220,
                  child: MarketplacePhoto(url: widget.url, label: widget.label),
                ),
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: busy || !widget.enabled ? null : () => choose(field),
              icon: busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add_photo_alternate_outlined),
              label: Text(
                busy
                    ? 'Зураг оруулж байна…'
                    : widget.url.isEmpty
                    ? 'Зураг сонгох'
                    : 'Зураг солих',
              ),
            ),
            const Text(
              'JPG, PNG, WebP · 5 МБ хүртэл',
              style: TextStyle(color: Colors.blueGrey, fontSize: 12),
            ),
            if (error != null || field.hasError)
              Text(
                error ?? field.errorText!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
    );
  }
}
