import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/providers.dart';
import '../models/models.dart';
import 'common.dart';
import 'global_search.dart';

class NavItem {
  const NavItem(this.path, this.label, this.icon, this.selectedIcon, {this.roles});
  final String path;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Set<StaffRole>? roles; // null = الكل

  bool allowed(StaffRole r) => roles == null || roles!.contains(r);
}

/// أقسام التطبيق — كل قسم يظهر فقط لمن عنده صلاحية عليه.
/// المراحل القادمة (السجل السريري، المالية، المخزون...) تضاف هنا.
const navItems = <NavItem>[
  NavItem('/', 'الرئيسية', Icons.space_dashboard_outlined, Icons.space_dashboard),
  NavItem('/patients', 'المرضى', Icons.people_alt_outlined, Icons.people_alt),
  NavItem('/appointments', 'المواعيد', Icons.calendar_month_outlined, Icons.calendar_month),
  NavItem('/payments', 'الدفعات', Icons.receipt_long_outlined, Icons.receipt_long),
  NavItem('/finance', 'المالية', Icons.account_balance_outlined, Icons.account_balance, roles: {StaffRole.doctor}),
  NavItem('/expenses', 'المصروفات', Icons.receipt_outlined, Icons.receipt, roles: {StaffRole.secretary}),
  NavItem('/admin/users', 'الحسابات', Icons.manage_accounts_outlined, Icons.manage_accounts, roles: {StaffRole.doctor}),
  NavItem('/admin/audit', 'سجل النشاط', Icons.history_outlined, Icons.history, roles: {StaffRole.doctor}),
  NavItem('/settings', 'الإعدادات', Icons.settings_outlined, Icons.settings),
];

/// على الموبايل: شريط سفلي بأهم الأقسام + "المزيد". على الشاشات العريضة: قائمة جانبية.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.child, required this.location});
  final Widget child;
  final String location;

  static const _mobilePrimary = ['/', '/patients', '/appointments', '/payments'];

  int _indexFor(List<NavItem> items) {
    var best = 0;
    var bestLen = -1;
    for (var i = 0; i < items.length; i++) {
      final p = items[i].path;
      final match = p == '/' ? location == '/' : location.startsWith(p);
      if (match && p.length > bestLen) {
        best = i;
        bestLen = p.length;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(currentProfileProvider);
    final profile = profileAsync.value;
    if (profile == null) {
      return Scaffold(
        body: profileAsync.hasError && !profileAsync.isLoading
            ? ErrorView(error: profileAsync.error!, onRetry: () => ref.invalidate(currentProfileProvider))
            : const LoadingView(),
      );
    }
    final items = navItems.where((n) => n.allowed(profile.role)).toList();
    final wide = MediaQuery.sizeOf(context).width >= 900;

    final shortcuts = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.keyK, control: true): () => openGlobalSearch(context),
      const SingleActivator(LogicalKeyboardKey.slash): () => openGlobalSearch(context),
    };

    if (wide) {
      final idx = _indexFor(items);
      return CallbackShortcuts(
        bindings: shortcuts,
        child: Scaffold(
          body: Row(
            children: [
              _SideNav(items: items, selected: idx, profile: profile),
              const VerticalDivider(width: 1),
              Expanded(child: child),
            ],
          ),
        ),
      );
    }

    final primary = items.where((n) => _mobilePrimary.contains(n.path)).toList();
    final idx = _indexFor(items);
    final selectedPath = items[idx].path;
    var bottomIdx = primary.indexWhere((n) => n.path == selectedPath);
    if (bottomIdx < 0) bottomIdx = primary.length; // "المزيد"

    return CallbackShortcuts(
      bindings: shortcuts,
      child: Scaffold(
        body: child,
        bottomNavigationBar: NavigationBar(
          selectedIndex: bottomIdx,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          onDestinationSelected: (i) {
            if (i < primary.length) {
              context.go(primary[i].path);
            } else {
              context.go('/settings');
            }
          },
          destinations: [
            for (final n in primary)
              NavigationDestination(icon: Icon(n.icon), selectedIcon: Icon(n.selectedIcon), label: n.label),
            const NavigationDestination(icon: Icon(Icons.menu), selectedIcon: Icon(Icons.menu_open), label: 'المزيد'),
          ],
        ),
      ),
    );
  }
}

class _SideNav extends StatelessWidget {
  const _SideNav({required this.items, required this.selected, required this.profile});
  final List<NavItem> items;
  final int selected;
  final Profile profile;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Material(
      color: t.navigationRailTheme.backgroundColor,
      child: SizedBox(
        width: 248,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
                child: Row(
                  children: [
                    Image.asset('assets/images/logo.png', width: 48, height: 48),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('عيادة د. أحمد شيخو', style: t.textTheme.titleSmall),
                          Text(
                            'لتقويم الأسنان',
                            style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(42),
                    alignment: AlignmentDirectional.centerStart,
                  ),
                  onPressed: () => openGlobalSearch(context),
                  icon: const Icon(Icons.search, size: 20),
                  label: Row(
                    children: [
                      const Expanded(
                        child: Text('بحث عن مريض', style: TextStyle(fontWeight: FontWeight.w400)),
                      ),
                      Text(
                        'Ctrl+K',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w400, color: t.colorScheme.outline),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (var i = 0; i < items.length; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: ListTile(
                          selected: i == selected,
                          selectedTileColor: t.colorScheme.primary.withValues(alpha: 0.12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          leading: Icon(i == selected ? items[i].selectedIcon : items[i].icon),
                          title: Text(items[i].label, style: const TextStyle(fontWeight: FontWeight.w600)),
                          onTap: () => context.go(items[i].path),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(),
              ListTile(
                leading: CircleAvatar(child: Icon(profile.role.icon, size: 20)),
                title: Text(profile.fullName, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(profile.role.label),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

/// زر البحث في شريط العنوان (للموبايل)
class SearchAction extends StatelessWidget {
  const SearchAction({super.key});
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width >= 900) return const SizedBox.shrink();
    return IconButton(
      tooltip: 'بحث عن مريض',
      icon: const Icon(Icons.search),
      onPressed: () => openGlobalSearch(context),
    );
  }
}
