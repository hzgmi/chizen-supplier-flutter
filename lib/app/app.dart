import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../data/login_identity.dart';
import '../features/admin/admin_console_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/unlinked_screen.dart';
import '../features/shell/supplier_shell.dart';
import '../state/supplier_controller.dart';
import '../widgets/common.dart';
import 'theme.dart';

class ChizenSupplierApp extends StatefulWidget {
  const ChizenSupplierApp({super.key});

  @override
  State<ChizenSupplierApp> createState() => _ChizenSupplierAppState();
}

class _ChizenSupplierAppState extends State<ChizenSupplierApp> {
  late final SupplierController _controller;

  @override
  void initState() {
    super.initState();
    _controller = SupplierController();
    _controller.start();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SupplierScope(
      controller: _controller,
      child: MaterialApp(
        title: 'CHIZEN Supplier',
        debugShowCheckedModeBanner: false,
        theme: buildAdminTheme(),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        scrollBehavior: const _SupplierScrollBehavior(),
        home: const _RootGate(),
      ),
    );
  }
}

class _SupplierScrollBehavior extends MaterialScrollBehavior {
  const _SupplierScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        ...super.dragDevices,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
      };
}

class _RootGate extends StatelessWidget {
  const _RootGate();

  @override
  Widget build(BuildContext context) {
    final c = SupplierScope.of(context);

    switch (c.status) {
      case SupplierStatus.boot:
      case SupplierStatus.loading:
        final ident = c.phone.isNotEmpty
            ? c.phone
            : (isSyntheticSupplierEmail(c.email) ? '' : c.email);
        return BootScreen(
          message: c.status == SupplierStatus.loading && ident.isNotEmpty
              ? 'جارٍ تجهيز حساب $ident...'
              : 'جارٍ تجهيز تطبيق الموردين...',
        );
      case SupplierStatus.signedOut:
        return const LoginScreen();
      case SupplierStatus.unlinked:
        return const UnlinkedScreen();
      case SupplierStatus.error:
        return MessageScreen(
          icon: '⚠️',
          title: 'تعذر الاتصال بخادم الموردين',
          message: (c.dataError ?? 'حدث خطأ غير متوقع.').toString(),
          actionLabel: '🔄 إعادة المحاولة',
          onAction: c.retry,
          secondaryLabel: 'تسجيل الخروج',
          onSecondary: c.signOut,
        );
      case SupplierStatus.ready:
        if (!c.linked && c.isAdmin) {
          return const AdminConsoleScreen(standalone: true);
        }
        return const SupplierShell();
    }
  }
}
