import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../../state/supplier_controller.dart';
import '../../widgets/common.dart';
import '../products/product_editor_screen.dart';
import '../products/product_helpers.dart';

class HomeView extends StatelessWidget {
  const HomeView({
    super.key,
    required this.onOpenProducts,
    required this.onOpenNotifications,
  });

  final VoidCallback onOpenProducts;
  final VoidCallback onOpenNotifications;

  @override
  Widget build(BuildContext context) {
    final c = SupplierScope.of(context);
    final low = c.products.where((p) {
      final stock = asDouble(p['stock']);
      return stock <= 0 || stock <= _threshold(p);
    }).toList()
      ..sort((a, b) => asDouble(a['stock']).compareTo(asDouble(b['stock'])));
    final recent = c.products.take(6).toList(growable: false);

    return RefreshIndicator(
      color: ChzColors.violet,
      backgroundColor: ChzColors.layer,
      onRefresh: () async {
        await c.refreshProducts();
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'مرحباً، ${c.supplierName} 👋',
                    style: const TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    c.canEditPricing
                        ? 'تحكم كامل بأسعار وكلفة المنتجات ومخزونها حسب المقاس واللون.'
                        : 'متابعة مخزون منتجاتك وتعديل الكميات وحد التنبيه حسب المقاس واللون.',
                    style: const TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 12,
                      color: ChzColors.violetSoft,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GradientButton(
                    label: 'المنتجات',
                    icon: Icons.inventory_2_rounded,
                    padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
                    onPressed: onOpenProducts,
                  ),
                  const SizedBox(width: 8),
                  ChzIconButton(
                    icon: Icons.refresh_rounded,
                    tooltip: 'تحديث',
                    onTap: c.refreshing ? null : () => c.refreshProducts(),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),
          ResponsiveGrid(
            minItemWidth: 155,
            maxColumns: 4,
            children: [
              KpiCard(
                icon: '📦',
                value: formatInt(c.products.length),
                label: 'إجمالي منتجاتك',
                trend: 'مرتبطة بموردك فقط',
                accent: ChzColors.purple,
                accent2: ChzColors.pink,
              ),
              KpiCard(
                icon: '⚠️',
                value: formatInt(low.length),
                label: 'منتجات مخزونها منخفض أو نافد',
                trend: low.isEmpty ? 'المخزون بحالة جيدة' : 'تحتاج متابعة فورية',
                accent: ChzColors.amber,
                accent2: ChzColors.red,
                valueColor: low.isEmpty ? ChzColors.greenLight : ChzColors.amberLight,
              ),
              if (c.canEditPricing)
                KpiCard(
                  icon: '💰',
                  value: '${formatInt(c.inventoryValueYer)} ر.ي',
                  label: 'قيمة المخزون بالكلفة',
                  trend: 'تقديري حسب الكلفة الحالية',
                  accent: ChzColors.green,
                  accent2: ChzColors.cyan,
                ),
              KpiCard(
                icon: '🔔',
                value: formatInt(c.unreadNotifications),
                label: 'تنبيهات غير مقروءة',
                trend: 'تنبيهات المخزون الفورية',
                accent: ChzColors.blue,
                accent2: ChzColors.purple,
              ),
            ],
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              const Expanded(child: SectionTitle('⚠️ منتجات تحتاج متابعة')),
              TextButton(
                onPressed: onOpenProducts,
                child: const Text(
                  'عرض الكل',
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontWeight: FontWeight.w800,
                    color: ChzColors.violet,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (low.isEmpty)
            const ChzCard(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Row(
                  children: [
                    Icon(Icons.verified_rounded, color: ChzColors.greenLight, size: 24),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'مخزون جميع منتجاتك فوق حد التنبيه. استمر في المتابعة!',
                        style: TextStyle(
                          fontFamily: 'Tajawal',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: ChzColors.violetSoft,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: low
                  .take(6)
                  .map((p) => SizedBox(
                        width: 330,
                        child: _LowStockTile(product: p),
                      ))
                  .toList(),
            ),
          const SizedBox(height: 22),
          Row(
            children: [
              const Expanded(child: SectionTitle('🕒 أحدث المنتجات')),
              if (c.unreadNotifications > 0)
                TextButton.icon(
                  onPressed: onOpenNotifications,
                  icon: const Icon(Icons.notifications_active_rounded,
                      size: 16, color: ChzColors.pink),
                  label: Text(
                    '${c.unreadNotifications} تنبيه جديد',
                    style: const TextStyle(
                      fontFamily: 'Tajawal',
                      fontWeight: FontWeight.w800,
                      color: ChzColors.pink,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (recent.isEmpty)
            const EmptyState(
              icon: '📭',
              text: 'لا توجد منتجات مرتبطة بحساب هذا المورد حالياً.',
            )
          else
            ResponsiveGrid(
              minItemWidth: 260,
              maxColumns: 3,
              children: recent
                  .map((p) => _RecentProductTile(
                        product: p,
                        onTap: () => _openEditor(context, p),
                      ))
                  .toList(),
            ),
        ],
      ),
    );
  }

  static double _threshold(Map<String, dynamic> p) {
    final raw = p['threshold'] ?? p['lowStockThreshold'];
    if (raw == null) return 5;
    final n = asDouble(raw);
    return n < 0 ? 5 : n;
  }

  static void _openEditor(BuildContext context, Map<String, dynamic> p) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProductEditorScreen(product: p),
      ),
    );
  }
}

class _LowStockTile extends StatelessWidget {
  const _LowStockTile({required this.product});

  final Map<String, dynamic> product;

  @override
  Widget build(BuildContext context) {
    final c = SupplierScope.read(context);
    final stock = asDouble(product['stock']);
    final threshold = HomeView._threshold(product);
    final low = stock <= threshold;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ProductEditorScreen(product: product),
          ),
        ),
        child: ChzCard(
          padding: const EdgeInsets.all(12),
          borderColor: low ? const Color(0x66F59E0B) : ChzColors.border,
          child: Row(
            children: [
              _Thumb(product: product, size: 54),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      asString(product['name']).trim().isEmpty
                          ? 'منتج بدون اسم'
                          : asString(product['name']).trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      stock <= 0
                          ? 'نفد المخزون (0)'
                          : 'المتبقي ${formatInt(stock)} — حد التنبيه ${formatInt(threshold)}',
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: stock <= 0 ? ChzColors.redLight : ChzColors.amberLight,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.edit_rounded, size: 18, color: ChzColors.violet),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentProductTile extends StatelessWidget {
  const _RecentProductTile({required this.product, required this.onTap});

  final Map<String, dynamic> product;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = SupplierScope.read(context);
    final cur = SupplierController.productCurrencyOf(product);
    final price = asDouble(product['price']);
    final stock = asDouble(product['stock']);
    final threshold = HomeView._threshold(product);
    final low = stock <= threshold;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: ChzCard(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              _Thumb(product: product, size: 62),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      asString(product['name']).trim().isEmpty
                          ? 'منتج بدون اسم'
                          : asString(product['name']).trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${formatInt(price)} $cur · ${formatInt(adminProductYer(product, c.rates))} ر.ي',
                      style: const TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: ChzColors.violetSoft,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      stock <= 0 ? 'نفد المخزون' : 'المخزون: ${formatInt(stock)}',
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: stock <= 0
                            ? ChzColors.redLight
                            : (low ? ChzColors.amberLight : ChzColors.greenLight),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.product, required this.size});

  final Map<String, dynamic> product;
  final double size;

  @override
  Widget build(BuildContext context) {
    final images = normalizeProductImages(product);
    final url = images.isEmpty ? '' : images.first;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: url.isEmpty
          ? Container(
              width: size,
              height: size,
              color: const Color(0x33231A44),
              alignment: Alignment.center,
              child: const Icon(Icons.image_outlined, color: ChzColors.violet, size: 24),
            )
          : ChzImage(
              url: url,
              width: size,
              height: size,
              fit: BoxFit.cover,
              radius: 0,
            ),
    );
  }
}
