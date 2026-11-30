import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../common/widgets/error_view.dart';
import 'startup_providers.dart';

/// S-00: 起動時にゲストを自動発行/復元してタブシェルへ置換遷移する。ログイン画面は無い。
class StartupScreen extends ConsumerWidget {
  const StartupScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<AsyncValue<void>>(startupProvider, (previous, next) {
      if (next is AsyncData<void>) AppRouter.replaceWithMain(context);
    });

    final state = ref.watch(startupProvider);
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: state.hasError
            ? ErrorView(
                error: state.error!,
                onRetry: () => ref.invalidate(startupProvider),
              )
            : Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 96,
                      height: 96,
                      decoration: const BoxDecoration(
                        gradient: AppTheme.mainGradient,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.family_restroom,
                        size: 52,
                        color: theme.colorScheme.onPrimary,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text('えひめファミリーナビ', style: theme.textTheme.headlineSmall),
                    const SizedBox(height: 32),
                    CircularProgressIndicator(color: theme.colorScheme.primary),
                  ],
                ),
              ),
      ),
    );
  }
}
