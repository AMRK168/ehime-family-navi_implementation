import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../../config/feature_flags.dart';
import '../../data/aws/aws_file_upload_service.dart';
import '../../data/providers/app_providers.dart';

/// 投稿フォームWidget
/// チェックイン後に表示されるBottomSheet形式の投稿フォーム。
/// テキスト100文字制限 + メディア選択（画像/動画） + 投稿ボタンを表示する。
class PostFormWidget extends ConsumerStatefulWidget {
  final String spotId;
  final String eventId;
  final String spotName;

  const PostFormWidget({
    super.key,
    required this.spotId,
    required this.eventId,
    required this.spotName,
  });

  @override
  ConsumerState<PostFormWidget> createState() => _PostFormWidgetState();
}

class _PostFormWidgetState extends ConsumerState<PostFormWidget> {
  final _textController = TextEditingController();
  final _imagePicker = ImagePicker();
  bool _isSubmitting = false;
  double _uploadProgress = 0.0;
  bool _isUploading = false;

  // 選択メディア
  File? _selectedMedia;
  String _selectedMediaType = 'text'; // 'text', 'image', 'video'
  Duration? _videoDuration;
  VideoPlayerController? _videoPreviewController;

  // バリデーション定数
  static const int _maxImageSizeBytes = 10 * 1024 * 1024; // 10MB
  static const int _maxVideoSizeBytes = 100 * 1024 * 1024; // 100MB
  static const int _maxVideoDurationSeconds = 60;
  static const List<String> _allowedImageExtensions = ['jpg', 'jpeg', 'png'];
  static const List<String> _allowedVideoExtensions = ['mp4', 'mov'];

  @override
  void dispose() {
    _textController.dispose();
    _videoPreviewController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ヘッダー
            _buildHeader(context),
            const SizedBox(height: 8),

            // スポット名表示
            _buildSpotTag(context),
            const SizedBox(height: 16),

            // テキスト入力欄（100文字制限）
            TextField(
              controller: _textController,
              maxLength: 100,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: '体験を共有しましょう（100文字以内）',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.all(12),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),

            // メディアプレビュー
            if (_selectedMedia != null) _buildMediaPreview(),

            // メディア選択ボタン
            if (FeatureFlags.enablePostImages || FeatureFlags.enablePostVideos)
              _buildMediaButtons(),

            const SizedBox(height: 12),

            // アップロードプログレスバー
            if (_isUploading) _buildProgressBar(),

            // 投稿ボタン
            _buildSubmitButton(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.edit_note, size: 24),
        const SizedBox(width: 8),
        Text(
          '体験を投稿する',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const Spacer(),
        IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
      ],
    );
  }

  Widget _buildSpotTag(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.place,
            size: 16,
            color: Theme.of(context).colorScheme.onPrimaryContainer,
          ),
          const SizedBox(width: 4),
          Text(
            widget.spotName,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Theme.of(context).colorScheme.onPrimaryContainer,
            ),
          ),
        ],
      ),
    );
  }

  /// メディアプレビュー表示
  Widget _buildMediaPreview() {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: _selectedMediaType == 'image'
                ? Image.file(
                    _selectedMedia!,
                    width: double.infinity,
                    height: 200,
                    fit: BoxFit.cover,
                  )
                : _buildVideoPreview(),
          ),
          // 削除ボタン
          Positioned(
            top: 8,
            right: 8,
            child: GestureDetector(
              onTap: _clearMedia,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                  color: Colors.black54,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.close, color: Colors.white, size: 20),
              ),
            ),
          ),
          // 動画の場合は再生時間を表示
          if (_selectedMediaType == 'video' && _videoDuration != null)
            Positioned(
              bottom: 8,
              right: 8,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  _formatDuration(_videoDuration!),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 動画プレビュー（先頭フレーム）
  Widget _buildVideoPreview() {
    return Container(
      width: double.infinity,
      height: 200,
      color: Colors.black,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (_videoPreviewController != null &&
              _videoPreviewController!.value.isInitialized)
            AspectRatio(
              aspectRatio: _videoPreviewController!.value.aspectRatio,
              child: VideoPlayer(_videoPreviewController!),
            )
          else
            const Icon(Icons.videocam, color: Colors.white54, size: 48),
          // 再生アイコンオーバーレイ
          Container(
            padding: const EdgeInsets.all(12),
            decoration: const BoxDecoration(
              color: Colors.black38,
              shape: BoxShape.circle,
            ),
            child:
                const Icon(Icons.play_arrow, color: Colors.white, size: 32),
          ),
        ],
      ),
    );
  }

  /// メディア選択ボタン群
  Widget _buildMediaButtons() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(
        spacing: 8,
        children: [
          if (FeatureFlags.enablePostImages)
            TextButton.icon(
              onPressed: _isSubmitting ? null : _pickImage,
              icon: const Icon(Icons.add_photo_alternate, size: 20),
              label: const Text('写真'),
            ),
          if (FeatureFlags.enablePostVideos)
            TextButton.icon(
              onPressed: _isSubmitting ? null : _pickVideo,
              icon: const Icon(Icons.videocam, size: 20),
              label: const Text('動画'),
            ),
        ],
      ),
    );
  }

  /// アップロードプログレスバー
  Widget _buildProgressBar() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LinearProgressIndicator(
            value: _uploadProgress,
            backgroundColor: Colors.grey.shade300,
          ),
          const SizedBox(height: 4),
          Text(
            'アップロード中... ${(_uploadProgress * 100).toInt()}%',
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey.shade600,
            ),
          ),
        ],
      ),
    );
  }

  /// 投稿ボタン
  Widget _buildSubmitButton() {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: _textController.text.trim().isEmpty || _isSubmitting
            ? null
            : _submitPost,
        icon: _isSubmitting
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.send),
        label: Text(_isSubmitting ? '投稿中...' : '投稿する'),
      ),
    );
  }

  /// 画像選択
  Future<void> _pickImage() async {
    _showMediaSourceDialog(isVideo: false);
  }

  /// 動画選択
  Future<void> _pickVideo() async {
    _showMediaSourceDialog(isVideo: true);
  }

  /// カメラ/ギャラリー選択ダイアログ
  void _showMediaSourceDialog({required bool isVideo}) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: Text(isVideo ? '動画を撮影' : '写真を撮影'),
              onTap: () {
                Navigator.pop(ctx);
                _getMedia(
                  source: ImageSource.camera,
                  isVideo: isVideo,
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: Text(isVideo ? 'ギャラリーから動画を選択' : 'ギャラリーから写真を選択'),
              onTap: () {
                Navigator.pop(ctx);
                _getMedia(
                  source: ImageSource.gallery,
                  isVideo: isVideo,
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  /// メディア取得処理
  Future<void> _getMedia({
    required ImageSource source,
    required bool isVideo,
  }) async {
    try {
      XFile? file;
      if (isVideo) {
        file = await _imagePicker.pickVideo(
          source: source,
          maxDuration: const Duration(seconds: _maxVideoDurationSeconds),
        );
      } else {
        file = await _imagePicker.pickImage(source: source);
      }

      if (file == null) return;

      final mediaFile = File(file.path);

      // バリデーション
      final validationError = await _validateMedia(mediaFile, isVideo);
      if (validationError != null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(validationError),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }

      // 既存のプレビューコントローラーを破棄
      _videoPreviewController?.dispose();
      _videoPreviewController = null;

      setState(() {
        _selectedMedia = mediaFile;
        _selectedMediaType = isVideo ? 'video' : 'image';
      });

      // 動画の場合はプレビュー用コントローラー初期化
      if (isVideo) {
        _videoPreviewController = VideoPlayerController.file(mediaFile);
        await _videoPreviewController!.initialize();
        setState(() {
          _videoDuration = _videoPreviewController!.value.duration;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('メディアの選択に失敗しました'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  /// メディアバリデーション
  Future<String?> _validateMedia(File file, bool isVideo) async {
    final fileSize = await file.length();
    final extension = file.path.split('.').last.toLowerCase();

    if (isVideo) {
      // 動画バリデーション
      if (fileSize > _maxVideoSizeBytes) {
        return '動画サイズは100MB以下にしてください';
      }
      if (!_allowedVideoExtensions.contains(extension)) {
        return 'MP4またはMOV形式の動画を選択してください';
      }
      // 再生時間チェック
      final controller = VideoPlayerController.file(file);
      try {
        await controller.initialize();
        final duration = controller.value.duration;
        if (duration.inSeconds > _maxVideoDurationSeconds) {
          return '動画は60秒以内にしてください';
        }
      } finally {
        await controller.dispose();
      }
    } else {
      // 画像バリデーション
      if (fileSize > _maxImageSizeBytes) {
        return '画像サイズは10MB以下にしてください';
      }
      if (!_allowedImageExtensions.contains(extension)) {
        return 'JPEGまたはPNG形式の画像を選択してください';
      }
    }
    return null;
  }

  /// メディアクリア
  void _clearMedia() {
    _videoPreviewController?.dispose();
    _videoPreviewController = null;
    setState(() {
      _selectedMedia = null;
      _selectedMediaType = 'text';
      _videoDuration = null;
    });
  }

  /// 再生時間フォーマット
  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  /// 投稿送信処理
  Future<void> _submitPost() async {
    if (_textController.text.trim().isEmpty) return;

    setState(() => _isSubmitting = true);

    try {
      final userId = ref.read(currentUserIdProvider);
      final settings = ref.read(userSettingsProvider);
      final nickname = settings.nickname.isEmpty ? 'ユーザー' : settings.nickname;

      String? imageUrl;
      String? videoUrl;
      String? thumbnailUrl;
      String mediaType = 'text';

      // メディアがある場合はアップロード
      if (_selectedMedia != null) {
        setState(() => _isUploading = true);

        try {
          final uploadResult = await _uploadMedia();
          if (uploadResult == null) {
            // アップロード失敗 — エラーSnackBar表示済み
            return;
          }
          if (_selectedMediaType == 'image') {
            imageUrl = uploadResult;
            mediaType = 'image';
          } else {
            videoUrl = uploadResult;
            mediaType = 'video';
            // MVP段階: サムネイルはサーバー側で自動生成されるため
            // クライアントでは設定しない（サーバーがcompleted返す）
          }
        } finally {
          if (mounted) {
            setState(() => _isUploading = false);
          }
        }
      }

      await ref.read(postServiceProvider).createPost(
            userId: userId,
            nickname: nickname,
            spotId: widget.spotId,
            eventId: widget.eventId,
            spotName: widget.spotName,
            text: _textController.text.trim(),
            imageUrl: imageUrl,
            videoUrl: videoUrl,
            thumbnailUrl: thumbnailUrl,
            mediaType: mediaType,
          );

      // フィードをリフレッシュ
      ref.invalidate(postsProvider);

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('投稿しました！'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('投稿に失敗しました。もう一度お試しください。'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  /// メディアアップロード → CDN URL返却
  /// 失敗時はnullを返しSnackBarを表示
  Future<String?> _uploadMedia() async {
    if (_selectedMedia == null) return null;

    try {
      // 進捗シミュレーション（S3 PUTは進捗取得が難しいためステップで表現）
      setState(() => _uploadProgress = 0.1);

      final apiClient = ref.read(apiClientProvider);
      final uploadService = AwsFileUploadService(apiClient);

      setState(() => _uploadProgress = 0.3);

      final result = await uploadService.uploadFileFromPath(
        file: _selectedMedia!,
        entityType: 'posts',
      );

      setState(() => _uploadProgress = 1.0);

      return result.url;
    } on FileValidationException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.reason),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return null;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('アップロードに失敗しました。ネットワーク接続を確認してください。'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return null;
    }
  }
}
