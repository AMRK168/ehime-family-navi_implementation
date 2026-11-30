import 'dart:async';
import 'dart:typed_data';

import 'package:ehime_navi_app/core/api/api_error.dart';
import 'package:ehime_navi_app/features/submission/picked_image.dart';
import 'package:ehime_navi_app/features/submission/submission_providers.dart';
import 'package:ehime_navi_app/repositories/repository_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

const _phone = '089-123-4567';

Future<bool> _submit(ProviderContainer c, {PickedImage? image}) => c
    .read(submitControllerProvider.notifier)
    .submit(
      title: '朝市',
      startDate: DateTime(2026, 11, 3, 9),
      locationName: '松山城',
      description: '説明',
      phone: _phone,
      phonePublishAllowed: false,
      image: image,
    );

Future<(TestHarness, FakeSubmissionRepository)> _setup() async {
  final repo = FakeSubmissionRepository();
  final h = await TestHarness.create(
    overrides: [submissionRepositoryProvider.overrideWithValue(repo)],
  );
  return (h, repo);
}

void main() {
  test('画像あり: presign → upload → submit の順で imageKey を渡し、完了状態になる', () async {
    final (h, repo) = await _setup();
    final ok = await _submit(
      h.container,
      image: PickedImage(
        bytes: Uint8List.fromList([1, 2, 3]),
        contentType: 'image/png',
        name: 'a.png',
      ),
    );
    expect(ok, isTrue);
    expect(repo.calls, ['presign:image/png', 'upload:image/png:3', 'submit']);
    expect(repo.submitted!.eventDraft.imageKey, 'uploads/abc.png');
    expect(repo.submitted!.applicantContact, _phone);
    expect(repo.submitted!.phonePublishAllowed, isFalse);
    expect(h.container.read(submitControllerProvider).phase, SubmitPhase.done);
  });

  test('電話番号はログにも SharedPreferences にも残らない', () async {
    final (h, _) = await _setup();
    await _submit(h.container);
    await Future<void>.delayed(Duration.zero);

    final stored = [
      for (final key in h.prefs.getKeys()) '$key=${h.prefs.get(key)}',
    ].join('\n');
    expect(stored, isNot(contains(_phone)));
    expect(stored, isNot(contains('089')));
    expect(h.logsOf('submission_completed').single['payload'], {
      'hasImage': false,
      'phonePublishAllowed': false,
    });
  });

  test('送信中の再呼び出しは無視する(二重送信防止)', () async {
    final (h, repo) = await _setup();
    repo.gate = Completer<void>();
    final first = _submit(h.container);
    await Future<void>.delayed(Duration.zero);
    expect(
      h.container.read(submitControllerProvider).phase,
      SubmitPhase.submitting,
    );

    expect(await _submit(h.container), isFalse);
    repo.gate!.complete();
    expect(await first, isTrue);
    expect(repo.calls.where((c) => c == 'submit'), hasLength(1));
  });

  test('失敗したら ApiException.message を出して編集に戻り、再送できる', () async {
    final (h, repo) = await _setup();
    repo.failure = const ApiException(
      code: 'VALIDATION_ERROR',
      message: '入力内容を確認してください',
      status: 400,
    );
    expect(await _submit(h.container), isFalse);
    var state = h.container.read(submitControllerProvider);
    expect(state.phase, SubmitPhase.editing);
    expect(state.error, '入力内容を確認してください');

    repo.failure = null;
    expect(await _submit(h.container), isTrue);
    state = h.container.read(submitControllerProvider);
    expect(state.phase, SubmitPhase.done);
    expect(state.error, isNull);

    h.container.read(submitControllerProvider.notifier).reset();
    expect(
      h.container.read(submitControllerProvider).phase,
      SubmitPhase.editing,
    );
  });
}
