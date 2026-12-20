import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../state/supplier_controller.dart';
import '../../widgets/common.dart';
import '../admin/admin_console_screen.dart';
import '../home/home_view.dart';
import '../notifications/notifications_view.dart';
import '../products/products_view.dart';
import '../settings/settings_view.dart';

enum SupplierTab { home, products, notifications, settings, admin }

class SupplierShell extends StatefulWidget {
  const SupplierShell({super.key});

  @override
  State<SupplierShell> createState() => _SupplierShellState();
}

class _SupplierShellState extends State<SupplierShell> {
  SupplierTab _tab = SupplierTab.home;
  SupplierController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final c = SupplierScope.read(context);
    if (!identical(c, _controller)) {
      _controller?.liveAlert.removeListener(_onLiveAlert);
      _controller = c;
      c.liveAlert.addListener(_onLiveAlert);
    }
  }

  @override
  void dispose() {
    _controller?.liveAlert.removeListener(_onLiveAlert);
    super.dispose();
  }

  void _onLiveAlert() {
    final n = _controller?.liveAlert.value;
    if (n == null) return;
    final title = (n['title'] ?? 'تنبيه مخزون').toString();
    final body = (n['body'] ?? '').toString();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showChzSnack(
        context,
        '🔔 $title — $body',
        duration: const Duration(seconds: 7),
      );
      _controller?.liveAlert.value = null;
    });
  }

  void _go(SupplierTab tab) {
    if (_tab == tab) return;
    setState(() => _tab = tab);
  }

  List<_NavItem> _items(SupplierController c) {
    return <_NavItem>[
      const _NavItem(SupplierTab.home, 'الرئيسية', Icons.dashboard_rounded),
      const _NavItem(SupplierTab.products, 'المنتجات', Icons.inventory_2_rounded),
      _NavItem(
        SupplierTab.notifications,
        'التنبيهات',
        Icons.notifications_rounded,
        badge: c.unreadNotifications,
      ),
      const _NavItem(SupplierTab.settings, 'الإعدادات', Icons.settings_rounded),
      if (c.isAdmin)
        const _NavItem(SupplierTab.admin, 'إدارة الموردين', Icons.admin_panel_settings_rounded),
    ];
  }

  Widget _body(SupplierController c) {
    switch (_tab) {
      case SupplierTab.home:
        return HomeView(
          onOpenProducts: () => _go(SupplierTab.products),
          onOpenNotifications: () => _go(SupplierTab.notifications),
        );
      case SupplierTab.products:
        return const ProductsView();
      case SupplierTab.notifications:
        return const NotificationsView();
      case SupplierTab.settings:
        return const SettingsView();
      case SupplierTab.admin:
        return const AdminConsoleScreen(embedded: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SupplierScope.of(context);
    final items = _items(c);
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 900;

    if (!wide) {
      final currentIndex = items.indexWhere((i) => i.tab == _tab);
      final safeIndex = currentIndex < 0 ? 0 : currentIndex;
      return Scaffold(
        backgroundColor: ChzColors.bg,
        appBar: AppBar(
          backgroundColor: ChzColors.layer,
          elevation: 0,
          titleSpacing: 12,
          title: Row(
            children: [
              const ChzLogo(size: 34, radius: 10),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'CHIZEN Supplier',
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      c.supplierName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: ChzColors.violet,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'تحديث',
              onPressed: c.refreshing ? null : () => c.refreshProducts(),
              icon: c.refreshing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: ChzColors.violet),
                    )
                  : const Icon(Icons.refresh_rounded, color: ChzColors.violet),
            ),
          ],
        ),
        body: Container(
          decoration: const BoxDecoration(gradient: ChzColors.scaffoldGradient),
          child: _body(c),
        ),
        bottomNavigationBar: Container(
          decoration: const BoxDecoration(
            color: ChzColors.layer,
            border: Border(top: BorderSide(color: ChzColors.borderSoft)),
          ),
          child: SafeArea(
            top: false,
            child: SizedBox(
              height: 64,
              child: Row(
                children: items
                    .map((item) => Expanded(
                          child: _BottomNavItem(
                            item: item,
                            selected: item.tab == _tab,
                            onTap: () => _go(item.tab),
                          ),
                        ))
                    .toList(),
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: ChzColors.bg,
      body: Container(
        decoration: const BoxDecoration(gradient: ChzColors.scaffoldGradient),
        child: Row(
          children: [
            Container(
              width: 238,
              decoration: const BoxDecoration(
                gradient: ChzColors.darkGradient,
                border: Border(left: BorderSide(color: ChzColors.borderSoft)),
              ),
              child: SafeArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
                      child: Row(
                        children: [
                          const ChzLogo(size: 42, radius: 12, withShadow: true),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ChzGradientText(
                                  'CHIZEN',
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 1.5,
                                  ),
                                ),
                                const Text(
                                  'SUPPLIER',
                                  style: TextStyle(
                                    fontFamily: 'Tajawal',
                                    fontSize: 9.5,
                                    letterSpacing: 3,
                                    color: ChzColors.violet,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0x1F9B4DFF),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: ChzColors.borderSoft),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              c.supplierName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Tajawal',
                                fontSize: 13.5,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              c.loginIdentityLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textDirection: TextDirection.ltr,
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                fontFamily: 'Tajawal',
                                fontSize: 10.5,
                                color: ChzColors.violet,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        children: [
                          for (final item in items)
                            _SideNavItem(
                              item: item,
                              selected: item.tab == _tab,
                              onTap: () => _go(item.tab),
                            ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                      child: GradientButton(
                        label: c.refreshing ? 'جارٍ التحديث...' : 'تحديث البيانات',
                        icon: Icons.refresh_rounded,
                        expand: true,
                        busy: c.refreshing,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        onPressed: c.refreshing ? null : () => c.refreshProducts(),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: TextButton.icon(
                        onPressed: c.signOut,
                        icon: const Icon(Icons.logout_rounded, size: 17, color: ChzColors.violet),
                        label: const Text(
                          'تسجيل الخروج',
                          style: TextStyle(
                            fontFamily: 'Tajawal',
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                            color: ChzColors.violet,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                ),
              ),
            ),
            Expanded(
              child: SafeArea(
                child: _body(c),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem {
  const _NavItem(this.tab, this.label, this.icon, {this.badge = 0});

  final SupplierTab tab;
  final String label;
  final IconData icon;
  final int badge;
}

class _SideNavItem extends StatelessWidget {
  const _SideNavItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: selected ? const Color(0x339B4DFF) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected ? ChzColors.violet.withValues(alpha: 0.45) : Colors.transparent,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  item.icon,
                  size: 19,
                  color: selected ? ChzColors.violetSoft : ChzColors.violet,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.label,
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                      color: selected ? Colors.white : ChzColors.violetSoft,
                    ),
                  ),
                ),
                if (item.badge > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: ChzColors.pink,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      item.badge > 99 ? '99+' : '${item.badge}',
                      style: const TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomNavItem extends StatelessWidget {
  const _BottomNavItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(
                item.icon,
                size: 22,
                color: selected ? ChzColors.violetSoft : ChzColors.violet,
              ),
              if (item.badge > 0)
                Positioned(
                  top: -6,
                  left: -10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: ChzColors.pink,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      item.badge > 9 ? '9+' : '${item.badge}',
                      style: const TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            item.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 10.5,
              fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
              color: selected ? Colors.white : ChzColors.violet,
            ),
          ),
        ],
      ),
    );
  }
}
