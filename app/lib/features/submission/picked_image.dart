import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

/// 掲載申請に添付する画像上限(backend `images.ts` の MAX_IMAGE_BYTES と同じ 5MB)。
const int kMaxImageBytes = 5 * 1024 * 1024;

/// 選択された画像(メモリ上のみ。申請成功後に破棄する)。
class PickedImage {
  const PickedImage({
    required this.bytes,
    required this.contentType,
    required this.name,
  });

  final Uint8List bytes;

  /// `image/jpeg` / `image/png` / `image/webp`。
  final String contentType;
  final String name;
}

/// 画像の検証結果。成功なら [image]、失敗なら利用者に見せる [error]。
typedef PickedImageResult = ({PickedImage? image, String? error});

const _contentTypeByExtension = {
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'webp': 'image/webp',
};

/// ファイル名の拡張子から許可された contentType を返す。許可外は null。
String? contentTypeOfFileName(String name) {
  final dot = name.lastIndexOf('.');
  if (dot < 0) return null;
  return _contentTypeByExtension[name.substring(dot + 1).toLowerCase()];
}

/// 選択されたファイルを検証して読み込む(jpeg / png / webp、5MB以下)。
Future<PickedImageResult> readPickedImage(XFile file) async {
  final mime = file.mimeType;
  final contentType = (mime != null && _contentTypeByExtension.containsValue(mime))
      ? mime
      : contentTypeOfFileName(file.name) ?? contentTypeOfFileName(file.path);
  if (contentType == null) {
    return (image: null, error: 'JPEG・PNG・WebP の画像を選んでください');
  }
  if (await file.length() > kMaxImageBytes) {
    return (image: null, error: '画像は5MB以下にしてください');
  }
  final bytes = await file.readAsBytes();
  return (
    image: PickedImage(bytes: bytes, contentType: contentType, name: file.name),
    error: null,
  );
}
