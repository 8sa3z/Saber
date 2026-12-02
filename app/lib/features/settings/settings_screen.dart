import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config.dart';
import '../../core/permissions.dart';
import '../../core/providers.dart';
import '../../data/repositories.dart';
import '../../widgets/common.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final profile = ref.watch(currentProfileProvider).value!;
    final settings = ref.watch(settingsProvider).value ?? {};
    final mode = ref.watch(themeModeProvider);
    final idle = (settings['security']?['inactivity_minutes'] as num?)?.toInt() ?? 15;
    final narrow = MediaQuery.sizeOf(context).width < 900;

    return Scaffold(
      appBar: AppBar(title: Text(narrow ? 'المزيد' : 'الإعدادات')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          PageBody(
            maxWidth: 760,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  child: ListTile(
                    leading: CircleAvatar(child: Icon(profile.role.icon)),
                    title: Text(profile.fullName),
                    subtitle: Text('${profile.role.label} · ${profile.email}'),
                  ),
                ),
                if (narrow && profile.isDoctor) ...[
                  const SizedBox(height: 12),
                  SectionCard(
                    title: 'الإدارة',
                    icon: Icons.admin_panel_settings_outlined,
                    padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.account_balance_outlined),
                          title: const Text('المالية والصندوق'),
                          trailing: const Icon(Icons.chevron_left),
                          onTap: () => context.go('/finance'),
                        ),
                        ListTile(
                          leading: const Icon(Icons.manage_accounts_outlined),
                          title: const Text('حسابات الكادر'),
                          trailing: const Icon(Icons.chevron_left),
                          onTap: () => context.go('/admin/users'),
                        ),
                        ListTile(
                          leading: const Icon(Icons.history),
                          title: const Text('سجل النشاط'),
                          trailing: const Icon(Icons.chevron_left),
                          onTap: () => context.go('/admin/audit'),
                        ),
                      ],
                    ),
                  ),
                ],
                if (narrow && profile.isSecretary) ...[
                  const SizedBox(height: 12),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.receipt_outlined),
                      title: const Text('المصروفات'),
                      trailing: const Icon(Icons.chevron_left),
                      onTap: () => context.go('/expenses'),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                SectionCard(
                  title: 'المظهر',
                  icon: Icons.palette_outlined,
                  child: SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(value: ThemeMode.light, label: Text('فاتح'), icon: Icon(Icons.light_mode_outlined)),
                      ButtonSegment(value: ThemeMode.dark, label: Text('ليلي'), icon: Icon(Icons.dark_mode_outlined)),
                      ButtonSegment(
                        value: ThemeMode.system,
                        label: Text('تلقائي'),
                        icon: Icon(Icons.brightness_auto_outlined),
                      ),
                    ],
                    selected: {mode},
                    onSelectionChanged: (s) => ref.read(themeModeProvider.notifier).set(s.first),
                  ),
                ),
                const SizedBox(height: 12),
                SectionCard(
                  title: 'الأمان',
                  icon: Icons.shield_outlined,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('تسجيل الخروج التلقائي بعد $idle دقيقة من عدم النشاط'),
                      if (profile.canEditSettings) ...[
                        Slider(
                          value: idle.toDouble().clamp(5, 120),
                          min: 5,
                          max: 120,
                          divisions: 23,
                          label: '$idle دقيقة',
                          onChanged: null,
                        ),
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final m in const [5, 10, 15, 30, 60, 120])
                              ChoiceChip(
                                label: Text('$m د'),
                                selected: idle == m,
                                onSelected: (_) async {
                                  await runAction(
                                    context,
                                    () => AdminRepo.updateSetting('security', {'inactivity_minutes': m}),
                                    success: 'تم الحفظ',
                                  );
                                  ref.invalidate(settingsProvider);
                                },
                              ),
                          ],
                        ),
                      ] else
                        Text('يحددها الطبيب', style: TextStyle(color: t.colorScheme.outline)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SectionCard(
                  title: 'حول التطبيق',
                  icon: Icons.info_outline,
                  padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
                  child: Column(
                    children: [
                      ListTile(
                        leading: Image.asset('assets/images/logo.png', width: 36),
                        title: const Text(AppConfig.clinicName),
                        subtitle: const Text('نظام إدارة داخلي للكادر الطبي فقط · الإصدار 1.0'),
                      ),
                      ListTile(
                        leading: const Icon(Icons.privacy_tip_outlined),
                        title: const Text('سياسة الخصوصية'),
                        onTap: () => launchUrl(Uri.parse(AppConfig.privacyPolicyUrl)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: t.colorScheme.error),
                  onPressed: () async {
                    final ok = await confirmDialog(context, 'تسجيل الخروج', 'هل تريد تسجيل الخروج؟', confirm: 'خروج');
                    if (ok) {
                      await AdminRepo.logEvent('logout');
                      await supa.auth.signOut();
                    }
                  },
                  icon: const Icon(Icons.logout),
                  label: const Text('تسجيل الخروج'),
                ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
