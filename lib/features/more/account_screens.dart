import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_config.dart';
import '../../core/app_colors.dart';
import '../../core/app_theme.dart';
import '../../core/online_api.dart';
import '../../core/ui.dart';
import '../auth/auth_state.dart';
import '../master_data/master_data_state.dart';
import 'online_view.dart';

/// My Profile -- who is signed in, the route, sales org and offices, the device, the app and
/// the day's download.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final md = context.watch<MasterDataState>();
    final user = auth.user;
    final constants = md.data['constants'] is Map ? md.data['constants'] as Map : const {};
    final offices = (constants['sales_offices'] is List ? constants['sales_offices'] as List : const [])
        .whereType<Map>()
        .map((o) => '${o['sap_officeId'] ?? ''} ${o['desc'] ?? ''}'.trim())
        .join(', ');
    return Scaffold(
      body: Column(
        children: [
          PageHeader(title: 'My profile', onBack: () => Navigator.of(context).maybePop()),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
              children: [
                SfaCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      InfoRow('Name', user?.fullName ?? ''),
                      InfoRow('Username', user?.username ?? ''),
                      InfoRow('Employee ID', user?.employeeId ?? ''),
                      InfoRow('Route', auth.userRoutes.join(', ')),
                      InfoRow('Sales org', auth.salesOrg.join(', ')),
                      if (offices.isNotEmpty) InfoRow('Distribution centers', offices),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SfaCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      InfoRow('Device', (user?.deviceId ?? '').isEmpty ? '-' : user!.deviceId),
                      const InfoRow('App version', ApiConfig.appVersion),
                      const InfoRow('Server', ApiConfig.baseUrl),
                      InfoRow('Data downloaded', md.downloadedAt == null ? '-' : md.downloadedAt!.toString().split('.').first),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Change Password -- the current password and a new one (twice), sent to change-password.
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _old = TextEditingController();
  final _new = TextEditingController();
  final _again = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    if (_old.text.isEmpty || _new.text.isEmpty) {
      setState(() => _error = 'Enter your current and new password.');
      return;
    }
    if (_new.text != _again.text) {
      setState(() => _error = 'The new passwords do not match.');
      return;
    }
    setState(() => _busy = true);
    final r = await OnlineApi.instance.post('/api/v1/change-password', {'old_password': _old.text, 'new_password': _new.text});
    if (!mounted) return;
    setState(() => _busy = false);
    if (r.code == 0) {
      setState(() => _error = 'This needs a connection to the server.');
      return;
    }
    if (!r.isSuccess) {
      final details = r.data is List ? (r.data as List).join('\n') : '';
      setState(() => _error = details.isNotEmpty ? details : r.message);
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Change password'),
        content: const Text('Your password has been changed. Use the new one at your next login.'),
        actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('OK'))],
      ),
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          PageHeader(title: 'Change password', onBack: () => Navigator.of(context).maybePop()),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              children: [
                TextField(key: const Key('oldPassword'), controller: _old, obscureText: true, decoration: const InputDecoration(labelText: 'Current password')),
                const SizedBox(height: 12),
                TextField(key: const Key('newPassword'), controller: _new, obscureText: true, decoration: const InputDecoration(labelText: 'New password')),
                const SizedBox(height: 12),
                TextField(key: const Key('newPassword2'), controller: _again, obscureText: true, decoration: const InputDecoration(labelText: 'New password again')),
                const SizedBox(height: 8),
                const Text('At least 8 characters with upper and lower case letters, a number and a symbol.', style: AppText.caption),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(_error!, key: const Key('passwordError'), style: const TextStyle(color: AppColors.danger, fontSize: 13)),
                ],
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomBar(
        child: FilledButton(
          key: const Key('changePassword'),
          onPressed: _busy ? null : _submit,
          child: Text(_busy ? 'Saving...' : 'Change password'),
        ),
      ),
    );
  }
}
