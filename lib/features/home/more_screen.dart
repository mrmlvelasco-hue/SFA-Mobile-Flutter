import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_config.dart';
import '../../core/app_colors.dart';
import '../../core/app_theme.dart';
import '../../core/ui.dart';
import '../auth/auth_state.dart';
import '../calls/call_navigation.dart';
import '../placeholder/coming_soon_screen.dart';
import 'menu_items.dart';

/// More: the signed-in user, the RN drawer's other sections, and Log out.
class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final user = auth.user;
    final name = user?.fullName.isNotEmpty == true ? user!.fullName : (user?.username ?? '');
    return Column(
      children: [
        const PageHeader(title: 'More'),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            children: [
              SfaCard(
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: AppColors.primary,
                      child: Text(initials(name), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name, style: AppText.display(17)),
                          const SizedBox(height: 2),
                          Text(
                            [
                              if (user?.employeeId.isNotEmpty == true) user!.employeeId,
                              if (auth.userRoutes.isNotEmpty) 'Route ${auth.userRoutes.first}',
                              if (auth.salesOrg.isNotEmpty) 'Org ${auth.salesOrg.first}',
                            ].join(' · '),
                            style: AppText.caption,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text('Other sections', style: AppText.section),
              const SizedBox(height: 10),
              SfaCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final item in moreMenuItems)
                      ListTile(
                        title: Text(item.label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                        trailing: const StatusPill('Soon'),
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => ComingSoonScreen(
                            title: item.label,
                            note: 'This section will be ported from the React Native app in a later milestone.',
                          ),
                        )),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                key: const Key('logout'),
                style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                icon: const Icon(Icons.logout),
                label: const Text('Log out'),
                onPressed: () async {
                  if (await confirmDialog(context, 'Log out', 'Log out of SFA?', ok: 'Log out')) {
                    if (context.mounted) await context.read<AuthState>().logout();
                  }
                },
              ),
              const SizedBox(height: 16),
              const Text('App version ${ApiConfig.appVersion}', textAlign: TextAlign.center, style: AppText.caption),
            ],
          ),
        ),
      ],
    );
  }
}
