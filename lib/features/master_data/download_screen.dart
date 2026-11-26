import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/app_colors.dart';
import '../../core/app_theme.dart';
import '../auth/auth_state.dart';
import 'master_data_state.dart';

/// Shown after login until the master data is downloaded -- the RN app's DownloadData progress
/// modal. On failure: the error, Retry, and Log out (e.g. to sign in as someone else).
class DownloadScreen extends StatelessWidget {
  const DownloadScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<MasterDataState>();
    final failed = state.status == MasterDataStatus.failed;
    final percent = (state.progress * 100).clamp(0, 100).round();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.navy,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16)),
                    child: const Icon(Icons.cloud_download_outlined, color: AppColors.primary, size: 30),
                  ),
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(20)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(failed ? 'Download failed' : 'Downloading data', style: AppText.display(22)),
                        const SizedBox(height: 8),
                        Text(
                          failed
                              ? 'The app needs today\'s data before it can be used offline.'
                              : 'Keep the app open. After this, the app works without internet for the rest of the day.',
                          style: const TextStyle(fontSize: 14, height: 1.45, color: AppColors.textSecondary),
                        ),
                        const SizedBox(height: 22),
                        if (!failed) ...[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              key: const Key('downloadProgress'),
                              value: state.status == MasterDataStatus.checking ? null : state.progress,
                              minHeight: 8,
                              color: AppColors.primary,
                              backgroundColor: AppColors.track,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            state.status == MasterDataStatus.checking ? 'Checking saved data...' : '${state.step}  $percent%',
                            key: const Key('downloadStep'),
                            style: AppText.strong,
                          ),
                        ] else ...[
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(color: AppColors.dangerBg, borderRadius: BorderRadius.circular(12)),
                            child: Text(state.errorMessage ?? 'Download failed.',
                                key: const Key('downloadError'),
                                style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600)),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton(onPressed: state.download, child: const Text('Retry')),
                          const SizedBox(height: 4),
                          TextButton(onPressed: () => context.read<AuthState>().logout(), child: const Text('Log out')),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
