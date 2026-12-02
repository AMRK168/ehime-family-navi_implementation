import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../../config/feature_flags.dart';
import '../../data/aws/aws_file_upload_service.dart';
import '../../data/providers/app_providers.dart';
import '../../domain/models/posting_right.dart';

/// 発信権選択付き投稿画面
///
/// 発信権選択 → テキスト/メディア入力 → 投稿の流れ。
/// - 上部: 発信権選択UI（RadioListTile でイベント名 + 残り日数を表示）
/// - 中部: テキスト入力 + メディア選択ボタン
/// - 下部: 投稿ボタン
class PostScreenWithRights extends ConsumerStatefulWidget {
  final List<PostingRight> rights;

  const PostScreenWithRights({super.key, required this.rights});

  @override
  ConsumerState<PostScreenWithRights> createState() =>
      _PostScreenWithRightsState();
}

class _PostScreenWithRightsState extends ConsumerState<PostScreenWithRights> {
  final _textController = TextEditingController();
  final _imagePicker = ImagePicker();
  bool _isSubmitting = false;
  double _uploadProgress = 0.0;
  bool _isUploading = false;

  // 選択された発信権（null = Daily Token使用）
  PostingRight? _selectedRight;

  // Daily Token使用フラグ（事業者/メディア用）
  bool _useDailyToken = false;

  // 選択メディア
  File? _selectedMedia;
  String _selectedMediaType = 'text';
  Duration? _videoDuration;
  VideoPlayerController? _videoPreviewController;

  // バリデーション定数
  static const int _maxImageSizeBytes = 10 * 1024 * 1024;
  static const int _maxVideoSizeBytes = 100 * 1024 * 1024;
  static const int _maxVideoDurationSeconds = 60;
  static const List<String> _allowedImageExtensions = ['jpg', 'jpeg', 'png'];
  static const List<String> _allowedVideoExtensions = ['mp4', 'mov'];

  @override
  void initState() {
    super.initState();
    // 発信権が1つだけの場合は自動選択
    if (widget.rights.length == 1) {
      _selectedRight = widget.rights.first;
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    _videoPreviewController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final bgColor = isLight ? Colors.white : Colors.black;
    final textColor = isLight ? Colors.black : Colors.white;

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: bgColor,
        foregroundColor: textColor,
        title: Text('投稿する', style: TextStyle(color: textColor)),
        elevation: 0,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 発信権選択セクション
              _buildRightSelector(context, isLight, textColor),
              const SizedBox(height: 20),

              // テキスト入力
              TextField(
                controller: _textController,
                maxLength: 100,
                maxLines: 4,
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
              if (FeatureFlags.enablePostImages ||
                  FeatureFlags.enablePostVideos)
                _buildMediaButtons(),

              const SizedBox(height: 12),

              // アップロードプログレスバー
              if (_isUploading) _buildProgressBar(),

              // 投稿ボタン
              _buildSubmitButton(),
            ],
          ),
        ),
      ),
    );
  }

  /// 発信権選択UI
  Widget _buildRightSelector(
      BuildContext context, bool isLight, Color textColor) {
    final subTextColor =
        isLight ? Colors.grey.shade600 : Colors.grey.shade400;

    return Consumer(
      builder: (context, ref, _) {
        final extendedAsync = ref.watch(postingRightsExtendedProvider);
        return extendedAsync.when(
          data: (resp) {
            final dailyToken = resp.dailyToken;
            final hasDailyToken = dailyToken != null && dailyToken.remaining > 0;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '使用する発信権を選択',
                  style: TextStyle(
                    color: textColor,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),

                // Daily Token選択肢（事業者/メディアのみ）
                if (hasDailyToken)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: _useDailyToken
                            ? Theme.of(context).colorScheme.primary
                            : (isLight
                                ? Colors.grey.shade300
                                : Colors.grey.shade700),
                        width: _useDailyToken ? 2 : 1,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: ListTile(
                      leading: Icon(
                        Icons.token,
                        color: _useDailyToken
                            ? Theme.of(context).colorScheme.primary
                            : subTextColor,
                      ),
                      title: Text(
                        'Daily Token（残り${dailyToken.remaining}回）',
                        style: TextStyle(
                          color: textColor,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      subtitle: Text(
                        '${resp.accountType == 'media' ? 'メディア' : '事業者'}枠 ${dailyToken.usedCount}/${dailyToken.maxPosts}使用済',
                        style: TextStyle(color: subTextColor, fontSize: 12),
                      ),
                      trailing: _useDailyToken
                          ? Icon(Icons.check_circle,
                              color: Theme.of(context).colorScheme.primary)
                          : null,
                      onTap: () {
                        setState(() {
                          _useDailyToken = true;
                          _selectedRight = null;
                        });
                      },
                    ),
                  ),

                // チェックイン連動発信権一覧
                ...widget.rights.map((right) {
                  final isSelected =
                      !_useDailyToken && _selectedRight?.id == right.id;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: isSelected
                            ? Theme.of(context).colorScheme.primary
                            : (isLight
                                ? Colors.grey.shade300
                                : Colors.grey.shade700),
                        width: isSelected ? 2 : 1,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: ListTile(
                      leading: Icon(
                        Icons.event,
                        color: isSelected
                            ? Theme.of(context).colorScheme.primary
                            : subTextColor,
                      ),
                      title: Text(
                        right.eventTitle.isNotEmpty ? right.eventTitle : 'イベント',
                        style: TextStyle(
                          color: textColor,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      subtitle: Text(
                        '残り${right.remainingDays}日',
                        style: TextStyle(color: subTextColor, fontSize: 12),
                      ),
                      trailing: isSelected
                          ? Icon(Icons.check_circle,
                              color: Theme.of(context).colorScheme.primary)
                          : null,
                      onTap: () {
                        setState(() {
                          _selectedRight = right;
                          _useDailyToken = false;
                        });
                      },
                    ),
                  );
                }),
              ],
            );
          },
          loading: () => const Center(
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          error: (_, __) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '使用する発信権を選択',
                style: TextStyle(
                  color: textColor,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              ...widget.rights.map((right) {
                final isSelected = _selectedRight?.id == right.id;
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: isSelected
                          ? Theme.of(context).colorScheme.primary
                          : (isLight
                              ? Colors.grey.shade300
                              : Colors.grey.shade700),
                      width: isSelected ? 2 : 1,
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: ListTile(
                    leading: Icon(
                      Icons.event,
                      color: isSelected
                          ? Theme.of(context).colorScheme.primary
                          : subTextColor,
                    ),
                    title: Text(
                      right.eventTitle.isNotEmpty ? right.eventTitle : 'イベント',
                      style: TextStyle(
                        color: textColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    subtitle: Text(
                      '残り${right.remainingDays}日',
                      style: TextStyle(color: subTextColor, fontSize: 12),
                    ),
                    trailing: isSelected
                        ? Icon(Icons.check_circle,
                            color: Theme.of(context).colorScheme.primary)
                        : null,
                    onTap: () {
                      setState(() {
                        _selectedRight = right;
                        _useDailyToken = false;
                      });
                    },
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }

  /// メディアプレビュー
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

  /// 動画プレビュー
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
    final canSubmit = _textController.text.trim().isNotEmpty &&
        (_selectedRight != null || _useDailyToken) &&
        !_isSubmitting;

    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: canSubmit ? _submitPost : null,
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
                _getMedia(source: ImageSource.camera, isVideo: isVideo);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: Text(isVideo ? 'ギャラリーから動画を選択' : 'ギャラリーから写真を選択'),
              onTap: () {
                Navigator.pop(ctx);
                _getMedia(source: ImageSource.gallery, isVideo: isVideo);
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

      _videoPreviewController?.dispose();
      _videoPreviewController = null;

      setState(() {
        _selectedMedia = mediaFile;
        _selectedMediaType = isVideo ? 'video' : 'image';
      });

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
      if (fileSize > _maxVideoSizeBytes) {
        return '動画サイズは100MB以下にしてください';
      }
      if (!_allowedVideoExtensions.contains(extension)) {
        return 'MP4またはMOV形式の動画を選択してください';
      }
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
    if (_selectedRight == null && !_useDailyToken) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('使用する発信権を選択してください'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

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
            return;
          }
          if (_selectedMediaType == 'image') {
            imageUrl = uploadResult;
            mediaType = 'image';
          } else {
            videoUrl = uploadResult;
            mediaType = 'video';
          }
        } finally {
          if (mounted) {
            setState(() => _isUploading = false);
          }
        }
      }

      // Daily Token使用時: posting_right_id = null で送信
      // チェックイン発信権使用時: posting_right_id を送信
      final String? postingRightId =
          _useDailyToken ? null : _selectedRight?.id;

      // spot_id / event_id: 発信権がある場合はそのevent_id、
      // Daily Tokenの場合はevent_idを空文字で送信（サーバー側で処理）
      final String spotId =
          _selectedRight?.eventId ?? '';
      final String eventId =
          _selectedRight?.eventId ?? '';
      final String spotName =
          _selectedRight?.eventTitle ?? '';

      await ref.read(postServiceProvider).createPost(
            userId: userId,
            nickname: nickname,
            spotId: spotId,
            eventId: eventId,
            spotName: spotName,
            text: _textController.text.trim(),
            imageUrl: imageUrl,
            videoUrl: videoUrl,
            thumbnailUrl: thumbnailUrl,
            mediaType: mediaType,
            postingRightId: postingRightId,
          );

      // フィードと発信権をリフレッシュ
      ref.invalidate(postsProvider);
      ref.invalidate(postingRightsProvider);
      ref.invalidate(postingRightsExtendedProvider);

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
          SnackBar(
            content: Text(
              e.toString().contains('POSTING_RIGHT')
                  ? '発信権エラー: 別の発信権を選択してください'
                  : e.toString().contains('DAILY_LIMIT')
                      ? '本日の投稿上限に達しました'
                      : '投稿に失敗しました。もう一度お試しください。',
            ),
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
  Future<String?> _uploadMedia() async {
    if (_selectedMedia == null) return null;

    try {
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
