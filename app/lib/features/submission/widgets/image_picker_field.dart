import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../picked_image.dart';

/// 画像(任意)の選択欄。ギャラリーから1枚、jpeg/png/webp・5MB以下。
/// 選んだ画像は親が持つ(メモリ上のみ)。
class ImagePickerField extends StatefulWidget {
  const ImagePickerField({
    super.key,
    required this.image,
    required this.onChanged,
    this.enabled = true,
  });

  final PickedImage? image;
  final ValueChanged<PickedImage?> onChanged;
  final bool enabled;

  @override
  State<ImagePickerField> createState() => _ImagePickerFieldState();
}

class _ImagePickerFieldState extends State<ImagePickerField> {
  final ImagePicker _picker = ImagePicker();
  String? _error;
  bool _busy = false;

  Future<void> _pick() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
        maxHeight: 2048,
      );
      if (file == null) return;
      final result = await readPickedImage(file);
      if (!mounted) return;
      if (result.image != null) {
        widget.onChanged(result.image);
      } else {
        setState(() => _error = result.error);
      }
    } on Object {
      if (mounted) setState(() => _error = '画像を読み込めませんでした');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final image = widget.image;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('画像(任意)', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        if (image != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.memory(
              image.bytes,
              height: 160,
              width: double.infinity,
              fit: BoxFit.cover,
              cacheWidth: 800,
            ),
          ),
          const SizedBox(height: 8),
        ],
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: widget.enabled && !_busy ? _pick : null,
              icon: const Icon(Icons.photo_library_outlined),
              label: Text(image == null ? '画像を選ぶ' : '選び直す'),
            ),
            if (image != null)
              TextButton(
                onPressed: widget.enabled ? () => widget.onChanged(null) : null,
                child: const Text('削除'),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            _error ?? 'JPEG・PNG・WebP、5MB以下',
            style: theme.textTheme.bodySmall?.copyWith(
              color: _error != null ? theme.colorScheme.error : null,
            ),
          ),
        ),
      ],
    );
  }
}
