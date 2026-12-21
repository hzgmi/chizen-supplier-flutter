import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../../state/supplier_controller.dart';
import '../../widgets/common.dart';
import 'product_editor_screen.dart';
import 'product_helpers.dart';
import 'product_preview_screen.dart';

class ProductsView extends StatefulWidget {
  const ProductsView({super.key});

  @override
  State<ProductsView> createState() => _ProductsViewState();
}

class _ProductsViewState extends State<ProductsView> {
  final TextEditingController _search = TextEditingController();
  String _filter = 'all';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  static double _threshold(Map<String, dynamic> p) {
    final raw = p['threshold'] ?? p['lowStockThreshold'];
    if (raw == null) return 5;
    final n = asDouble(raw);
    return n < 0 ? 5 : n;
  }

  List<Map<String, dynamic>> _filtered(List<Map<String, dynamic>> all) {
    final q = _search.text.trim().toLowerCase();
    return all.where((p) {
      final stock = asDouble(p['stock']);
      final th = _threshold(p);
      if (_filter == 'low' && !(stock > 0 && stock <= th)) return false;
      if (_filter == 'out' && stock > 0) return false;
      if (q.isEmpty) return true;
      final hay = [
        asString(p['name']),
        asString(p['brand']),
        asString(p['sku']),
        asString(p['category']),
        asString(p['subcat']),
      ].join(' ').toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final c = SupplierScope.of(context);
    final all = c.products;
    final list = _filtered(all);
    final lowCount = all.where((p) {
      final s = asDouble(p['stock']);
      return s > 0 && s <= _threshold(p);
    }).length;
    final outCount = all.where((p) => asDouble(p['stock']) <= 0).length;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final cols = w >= 1180 ? 3 : (w >= 760 ? 2 : 1);
        const spacing = 12.0;
        final pad = w >= 700 ? 20.0 : 14.0;
        final cardW = (w - pad * 2 - spacing * (cols - 1)) / cols;

        return ListView(
          padding: EdgeInsets.fromLTRB(pad, pad, pad, 28),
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
                    const Text(
                      'منتجاتي',
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      c.canEditPricing
                          ? '${all.length} منتج — يمكنك تعديل السعر والكلفة والمخزون حسب المقاس واللون.'
                          : '${all.length} منتج — يمكنك تعديل المخزون وحد التنبيه حسب المقاس واللون.',
                      style: const TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 12,
                        color: ChzColors.violetSoft,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                GradientButton(
                  label: c.refreshing ? 'جارٍ التحديث...' : 'تحديث',
                  icon: Icons.refresh_rounded,
                  busy: c.refreshing,
                  padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
                  onPressed: c.refreshing ? null : () => c.refreshProducts(),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ChzCard(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _search,
                    style: chzInputStyle,
                    onChanged: (_) => setState(() {}),
                    decoration: chzInput(
                      hint: 'ابحث باسم المنتج أو الماركة أو الرمز...',
                      prefixIcon: const Padding(
                        padding: EdgeInsetsDirectional.only(start: 12, end: 6),
                        child: Icon(Icons.search_rounded, color: ChzColors.violet, size: 20),
                      ),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              onPressed: () {
                                _search.clear();
                                setState(() {});
                              },
                              icon: const Icon(Icons.close_rounded,
                                  color: ChzColors.violet, size: 18),
                            ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _FilterChip(
                        label: 'الكل (${all.length})',
                        selected: _filter == 'all',
                        onTap: () => setState(() => _filter = 'all'),
                      ),
                      _FilterChip(
                        label: 'منخفض (${lowCount})',
                        selected: _filter == 'low',
                        color: ChzColors.amberLight,
                        onTap: () => setState(() => _filter = 'low'),
                      ),
                      _FilterChip(
                        label: 'نافد (${outCount})',
                        selected: _filter == 'out',
                        color: ChzColors.redLight,
                        onTap: () => setState(() => _filter = 'out'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (list.isEmpty)
              EmptyState(
                icon: all.isEmpty ? '📭' : '🔍',
                text: all.isEmpty
                    ? 'لا توجد منتجات مرتبطة بحساب هذا المورد حالياً.\nإذا كان لديك منتجات غير ظاهرة تواصل مع إدارة CHIZEN.'
                    : 'لا توجد منتجات مطابقة للبحث أو التصفية الحالية.',
              )
            else
              Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (final p in list)
                    SizedBox(
                      width: cardW,
                      child: _ProductCard(product: p),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.color = ChzColors.violet,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? color.withValues(alpha: 0.22) : const Color(0x14000000),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? color.withValues(alpha: 0.8) : ChzColors.borderSoft,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: selected ? Colors.white : ChzColors.violetSoft,
            ),
          ),
        ),
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product});

  final Map<String, dynamic> product;

  @override
  Widget build(BuildContext context) {
    final c = SupplierScope.read(context);
    final name = asString(product['name']).trim().isEmpty
        ? 'منتج بدون اسم'
        : asString(product['name']).trim();
    final brand = asString(product['brand']).trim();
    final currency = SupplierController.productCurrencyOf(product);
    final price = asDouble(product['price']);
    final priceYer = adminProductYer(product, c.rates);
    final cost = asDouble(product['cost'] ?? product['costPrice']);
    final costYer = currency == 'SAR'
        ? cost * c.rates.sar
        : (currency == 'USD' ? cost * c.rates.usd : cost);
    final stock = asDouble(product['stock']);
    final threshold = _ProductsViewState._threshold(product);
    final isOut = stock <= 0;
    final isLow = !isOut && stock <= threshold;
    final colors = productColors(product);
    final sizes = <String>{
      ...asList(product['sizes']).map((e) => asString(e)),
      ...asList(product['shoeSizes']).map((e) => asString(e)),
      ...asList(product['kidSizes']).map((e) => asString(e)),
    }.where((e) => e.trim().isNotEmpty).toList();
    final images = normalizeProductImages(product);
    final img = images.isEmpty ? '' : images.first;
    final canEditPricing = c.canEditPricing;
    final margin = priceYer - costYer;
    final active = product['active'] != false;

    return ChzCard(
      padding: const EdgeInsets.all(12),
      borderColor: isOut
          ? const Color(0x66EF4444)
          : (isLow ? const Color(0x66F59E0B) : ChzColors.border),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: img.isEmpty
                    ? Container(
                        width: 86,
                        height: 96,
                        color: const Color(0x33231A44),
                        alignment: Alignment.center,
                        child: const Icon(Icons.image_outlined,
                            color: ChzColors.violet, size: 28),
                      )
                    : ChzImage(
                        url: img,
                        width: 86,
                        height: 96,
                        fit: BoxFit.cover,
                        radius: 0,
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 13.5,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.35,
                      ),
                    ),
                    if (brand.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        brand,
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
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 5,
                      children: [
                        ToneBadge(
                          label: isOut
                              ? 'نافد المخزون'
                              : (isLow
                                  ? 'منخفض: ${formatInt(stock)}'
                                  : 'المخزون: ${formatInt(stock)}'),
                          tone: isOut
                              ? 'red'
                              : (isLow ? 'amber' : 'green'),
                        ),
                        if (!active)
                          const ToneBadge(label: 'مخفي', tone: 'violet'),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: const Color(0x590D0A24),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: ChzColors.borderSoft),
            ),
            child: Column(
              children: [
                _row('السعر', '${formatInt(price)} $currency  ≈ ${formatInt(priceYer)} ر.ي'),
                if (canEditPricing) ...[
                  const SizedBox(height: 5),
                  _row(
                    'الكلفة',
                    cost <= 0
                        ? 'غير محددة'
                        : '${formatInt(cost)} $currency  ≈ ${formatInt(costYer)} ر.ي',
                  ),
                  if (margin > 0 && priceYer > 0) ...[
                    const SizedBox(height: 5),
                    _row('هامش الربح', '${formatInt(margin)} ر.ي'),
                  ],
                ],
              ],
            ),
          ),
          if (sizes.isNotEmpty || colors.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 5,
              children: [
                if (sizes.isNotEmpty)
                  ToneBadge(
                    label: '📏 ${sizes.length} مقاس',
                    tone: 'blue',
                  ),
                if (colors.isNotEmpty)
                  ToneBadge(
                    label: '🎨 ${colors.length} لون',
                    tone: 'violet',
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: GradientButton(
                  label: 'تعديل',
                  icon: Icons.edit_rounded,
                  expand: true,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  fontSize: 12,
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ProductEditorScreen(product: product),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: GradientButton(
                  label: 'معاينة',
                  icon: Icons.visibility_rounded,
                  gradient: ChzColors.greenGradient,
                  expand: true,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  fontSize: 12,
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ProductPreviewScreen(product: product),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Row(
      children: [
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: ChzColors.violet,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.left,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 11.5,
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
        ),
      ],
    );
  }
}
