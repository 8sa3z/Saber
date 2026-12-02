import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config.dart';
import '../../core/permissions.dart';
import '../../core/providers.dart';
import '../../core/push.dart';
import '../../data/notifications_repo.dart';
import '../../data/repositories.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/common.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final profile = ref.watch(currentProfileProvider).value!;
    final settings = ref.watch(settingsProvider).value ?? {};
    final mode = ref.watch(themeModeProvider);
    final idle = (settings['security']?['inactivity_minutes'] as num?)?.toInt() ?? 0;
    final narrow = MediaQuery.sizeOf(context).width < 900;

    return Scaffold(
      appBar: AppBar(title: Text(narrow ? 'المزيد' : 'الإعدادات'), actions: const [SearchAction()]),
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
                          leading: const Icon(Icons.mark_chat_unread_outlined),
                          title: const Text('تذكير المرضى بالواتساب'),
                          trailing: const Icon(Icons.chevron_left),
                          onTap: () => context.go('/reminders'),
                        ),
                        ListTile(
                          leading: const Icon(Icons.inventory_2_outlined),
                          title: const Text('المخزن والموردين'),
                          trailing: const Icon(Icons.chevron_left),
                          onTap: () => context.go('/inventory'),
                        ),
                        ListTile(
                          leading: const Icon(Icons.insights_outlined),
                          title: const Text('الأرقام'),
                          trailing: const Icon(Icons.chevron_left),
                          onTap: () => context.go('/stats'),
                        ),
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
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.mark_chat_unread_outlined),
                          title: const Text('تذكير المرضى بالواتساب'),
                          trailing: const Icon(Icons.chevron_left),
                          onTap: () => context.go('/reminders'),
                        ),
                        ListTile(
                          leading: const Icon(Icons.receipt_outlined),
                          title: const Text('المصروفات'),
                          trailing: const Icon(Icons.chevron_left),
                          onTap: () => context.go('/expenses'),
                        ),
                      ],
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
                      Text(
                        idle == 0
                            ? 'تسجيل الخروج التلقائي: متوقف (الحساب يبقى مفتوح لحد ما تطلع بنفسك)'
                            : 'تسجيل الخروج التلقائي بعد $idle دقيقة من عدم النشاط',
                      ),
                      if (profile.canEditSettings) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final m in const [0, 15, 30, 60, 120, 480])
                              ChoiceChip(
                                label: Text(m == 0 ? 'متوقف' : (m >= 60 ? '${m ~/ 60} ساعة' : '$m د')),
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
                if (profile.isDoctor) ...[
                  const SizedBox(height: 12),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.backup_outlined),
                      title: const Text('النسخ الاحتياطي والاسترجاع'),
                      subtitle: const Text('نسخة تلقائية كل ليلة · تنزيل واسترجاع'),
                      trailing: const Icon(Icons.chevron_left),
                      onTap: () => context.go('/backup'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.timeline),
                      title: const Text('مراحل العلاج'),
                      subtitle: const Text('إضافة مراحل وترتيبها حسب تسلسل العلاج بعيادتك'),
                      trailing: const Icon(Icons.chevron_left),
                      onTap: () => context.go('/settings/stages'),
                    ),
                  ),
                ],
                if (profile.canEditSettings) ...[
                  const SizedBox(height: 12),
                  _TemplatesCard(settings: settings['whatsapp'] ?? const {}),
                ],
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
                      await Push.stop();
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

/// قوالب رسائل الواتساب (الطبيب)
class _TemplatesCard extends ConsumerWidget {
  const _TemplatesCard({required this.settings});
  final Map<String, dynamic> settings;

  static const _items = [
    ('reminder_template', 'تذكير بموعد', Icons.event_note_outlined, MessageTemplates.reminder),
    ('missed_template', 'فاته موعد', Icons.event_busy_outlined, MessageTemplates.missed),
    ('overdue_template', 'قسط متأخر', Icons.schedule_outlined, MessageTemplates.overdue),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SectionCard(
      title: 'رسائل الواتساب',
      icon: Icons.chat_outlined,
      padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
      child: Column(
        children: [
          for (final (key, label, icon, fallback) in _items)
            ListTile(
              leading: Icon(icon),
              title: Text(label),
              subtitle: Text(
                (settings[key] as String?)?.trim().isNotEmpty == true ? settings[key] as String : fallback,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () => _edit(context, ref, key, label, (settings[key] as String?) ?? fallback, fallback),
            ),
        ],
      ),
    );
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    String key,
    String label,
    String current,
    String fallback,
  ) async {
    final c = TextEditingController(text: current);
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('رسالة: $label'),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(controller: c, maxLines: 7, minLines: 4),
              const SizedBox(height: 8),
              Text(
                'الكلمات اللي تتبدل تلقائياً: {name} اسم المريض · {date} التاريخ · {time} الوقت · {amount} المبلغ',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => c.text = fallback, child: const Text('الرسالة الأصلية')),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('حفظ')),
        ],
      ),
    );
    c.dispose();
    if (saved == null || saved.isEmpty || !context.mounted) return;
    await runAction(context, () => AdminRepo.updateSetting('whatsapp', {key: saved}), success: 'تم الحفظ');
    ref.invalidate(settingsProvider);
  }
}
