import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../data/providers/app_providers.dart';
import '../../domain/models/event.dart';
import '../../domain/models/staff_code.dart';
import '../qr/qr_screen.dart';

/// 関係者/主催者画面
/// 登録済みの関係者コードに対応するイベントカードを表示する。
/// 主催者はイベント情報編集が可能、関係者はチェックイン確認のみ。
class StaffScreen extends ConsumerWidget {
  const StaffScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final staffCodes = ref.watch(registeredStaffCodesProvider);

    if (staffCodes.isEmpty) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('関係者'),
          centerTitle: true,
        ),
        body: const Center(
          child: Text('関係者コードが登録されていません'),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('関係者'),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ...staffCodes.map((code) => _StaffEventCard(staffCode: code)),
        ],
      ),
    );
  }
}

/// 関係者/主催者イベントカード
/// イベント名をProviderから動的取得し、最新の名前を表示する。
class _StaffEventCard extends ConsumerStatefulWidget {
  final StaffCode staffCode;
  const _StaffEventCard({required this.staffCode});

  @override
  ConsumerState<_StaffEventCard> createState() => _StaffEventCardState();
}

class _StaffEventCardState extends ConsumerState<_StaffEventCard> {
  int _checkinCount = 0;

  @override
  Widget build(BuildContext context) {
    final isOrganizer = widget.staffCode.role == StaffRole.organizer;
    // allEventsProviderから最新のイベント名を動的に取得する
    final eventsAsync = ref.watch(allEventsProvider);
    final currentTitle = eventsAsync.valueOrNull
            ?.where((e) => e.id == widget.staffCode.eventId)
            .map((e) => e.title)
            .firstOrNull ??
        widget.staffCode.eventTitle;

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ヘッダー
            Row(
              children: [
                Icon(
                  isOrganizer ? Icons.admin_panel_settings : Icons.badge,
                  color: isOrganizer ? Colors.deepPurple : Colors.blue,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        currentTitle,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        isOrganizer ? '主催者' : '関係者',
                        style: TextStyle(
                          fontSize: 12,
                          color: isOrganizer ? Colors.deepPurple : Colors.blue,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // チェックイン数
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.people, size: 20),
                  const SizedBox(width: 8),
                  Text('チェックイン済み: $_checkinCount人'),
                ],
              ),
            ),
            const SizedBox(height: 12),
            // QR読み取りボタン
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => _openQrScanner(context),
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('参加確認QRを読み取る'),
              ),
            ),
            // 主催者のみ: イベント編集
            if (isOrganizer) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _openEventEditor(context),
                  icon: const Icon(Icons.edit),
                  label: const Text('イベント情報を編集'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _openQrScanner(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _StaffQrScanScreen(
          eventId: widget.staffCode.eventId,
          onCheckin: () {
            setState(() => _checkinCount++);
          },
        ),
      ),
    );
  }

  void _openEventEditor(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _EventEditScreen(staffCode: widget.staffCode),
      ),
    ).then((_) {
      // 編集画面から戻った時にカード表示を更新
      setState(() {});
    });
  }
}

/// 関係者用QRスキャン画面
class _StaffQrScanScreen extends ConsumerStatefulWidget {
  final String eventId;
  final VoidCallback onCheckin;

  const _StaffQrScanScreen({required this.eventId, required this.onCheckin});

  @override
  ConsumerState<_StaffQrScanScreen> createState() => _StaffQrScanScreenState();
}

class _StaffQrScanScreenState extends ConsumerState<_StaffQrScanScreen> {
  String? _result;
  bool _processing = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('参加確認スキャン')),
      body: Column(
        children: [
          Expanded(
            child: MobileScanner(
              onDetect: (capture) {
                if (_processing) return;
                final barcodes = capture.barcodes;
                if (barcodes.isEmpty) return;
                final raw = barcodes.first.rawValue;
                if (raw == null) return;
                setState(() => _processing = true);
                _handleScan(raw);
              },
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: Text(
              _result ?? '参加者のQRコードをスキャンしてください',
              textAlign: TextAlign.center,
            ),
          ),
          if (_processing)
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextButton.icon(
                onPressed: () => setState(() {
                  _processing = false;
                  _result = null;
                }),
                icon: const Icon(Icons.refresh),
                label: const Text('次のスキャン'),
              ),
            ),
        ],
      ),
    );
  }

  void _handleScan(String rawValue) {
    final action = parseQrUri(rawValue);
    switch (action) {
      case ViewEventAction(eventId: final id):
        if (id == widget.eventId || rawValue.contains(widget.eventId)) {
          final checkinGuard = ref.read(checkinGuardProvider);
          final result = checkinGuard.attemptCheckin(
            userId: 'scanned_user_${DateTime.now().millisecondsSinceEpoch}',
            eventId: widget.eventId,
            deviceId: 'staff_device',
          );
          if (result.isSuccess) {
            widget.onCheckin();
            setState(() => _result = '✅ 参加確認OK');
          } else {
            setState(() => _result = '❌ ${result.message}');
          }
        } else {
          setState(() => _result = '❌ このイベントのQRコードではありません');
        }
      default:
        setState(() => _result = '❌ 無効なQRコードです');
    }
  }
}

/// 主催者用イベント編集画面
/// allEventsProviderからDBの最新データを読み込んで表示する。
/// 保存時にupdateEventWithDescriptionでDB更新→Provider invalidateで全画面に反映。
class _EventEditScreen extends ConsumerStatefulWidget {
  final StaffCode staffCode;
  const _EventEditScreen({required this.staffCode});

  @override
  ConsumerState<_EventEditScreen> createState() => _EventEditScreenState();
}

class _EventEditScreenState extends ConsumerState<_EventEditScreen> {
  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  DateTime? _selectedDate;
  bool _controllersInitialized = false;
  bool _saving = false;

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final eventsAsync = ref.watch(allEventsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('イベント情報編集')),
      body: eventsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('読み込みエラー: $e')),
        data: (events) {
          // 対象イベントを検索
          final event = events.where(
            (e) => e.id == widget.staffCode.eventId,
          ).firstOrNull;

          if (event == null) {
            return const Center(
              child: Text('対象イベントが見つかりません'),
            );
          }

          // 初回のみコントローラーをDBの最新値で初期化
          if (!_controllersInitialized) {
            _titleController.text = event.title;
            _selectedDate = event.dateTime;
            // 説明文はgetEventDetailから非同期で取得
            _loadDescription();
            _controllersInitialized = true;
          }

          final dateText = _selectedDate != null
              ? '${_selectedDate!.year}年${_selectedDate!.month}月${_selectedDate!.day}日'
              : '未設定';

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // イベント名
              TextField(
                controller: _titleController,
                decoration: const InputDecoration(
                  labelText: 'イベント名',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),

              // 開催日（DatePicker）
              Card(
                child: ListTile(
                  leading: const Icon(Icons.calendar_today),
                  title: const Text('開催日'),
                  subtitle: Text(dateText),
                  trailing: const Icon(Icons.edit_calendar),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _selectedDate ?? DateTime.now(),
                      firstDate: DateTime(2024),
                      lastDate: DateTime(2030),
                    );
                    if (picked != null) {
                      setState(() => _selectedDate = picked);
                    }
                  },
                ),
              ),
              const SizedBox(height: 16),

              // 説明
              TextField(
                controller: _descController,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: '説明',
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 24),

              // 保存ボタン
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: _saving ? null : () => _save(event),
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('保存'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// 説明文をEventProviderから非同期で読み込む
  Future<void> _loadDescription() async {
    try {
      final eventProvider = ref.read(eventProviderInstance);
      final detail = await eventProvider.getEventDetail(widget.staffCode.eventId);
      if (mounted && _descController.text.isEmpty) {
        setState(() {
          _descController.text = detail.description;
        });
      }
    } catch (_) {
      // エラー時はデフォルトの説明文を設定
      if (mounted && _descController.text.isEmpty) {
        _descController.text = '${_titleController.text}の詳細情報です。';
      }
    }
  }

  /// 保存処理
  Future<void> _save(Event existingEvent) async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('イベント名を入力してください'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _saving = true);

    try {
      final eventProvider = ref.read(eventProviderInstance);
      await eventProvider.updateEventWithDescription(
        Event(
          id: existingEvent.id,
          title: title,
          category: existingEvent.category,
          sponsorId: existingEvent.sponsorId,
          requiresReservation: existingEvent.requiresReservation,
          dateTime: _selectedDate ?? existingEvent.dateTime,
          location: existingEvent.location,
        ),
        _descController.text.trim(),
      );

      // 全イベントProviderを無効化して再取得させる
      ref.invalidate(eventsProvider);
      ref.invalidate(allEventsProvider);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('イベント情報を更新しました'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('保存に失敗しました: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}
