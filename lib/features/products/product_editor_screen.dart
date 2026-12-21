import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';
import '../../core/format.dart';
import '../../data/models.dart';
import '../../state/supplier_controller.dart';
import '../../widgets/common.dart';
import 'product_helpers.dart';
import 'product_preview.dart';

/// شاشة تعديل المنتج للمورد:
/// السعر، السعر قبل الخصم، الكلفة، حد التنبيه، والمخزون (إجمالي / مقاس / لون / مصفوفة مقاس×لون).
class ProductEditorScreen extends StatefulWidget {
  const ProductEditorScreen({super.key, required this.product});

  final Map<String, dynamic> product;

  @override
  State<ProductEditorScreen> createState() => _ProductEditorScreenState();
}

class _ProductEditorScreenState extends State<ProductEditorScreen> {
  late Map<String, dynamic> _product;
  late String _currency;

  late final TextEditingController _price;
  late final TextEditingController _oldPrice;
  late final TextEditingController _cost;
  late final TextEditingController _threshold;
  late final TextEditingController _stockTotal;

  final List<String> _sizes = <String>[];
  final List<ProductColorItem> _colors = <ProductColorItem>[];
  final Map<String, TextEditingController> _sizeCtrls =
      <String, TextEditingController>{};
  final Map<String, TextEditingController> _colorCtrls =
      <String, TextEditingController>{};
  final Map<String, TextEditingController> _variantCtrls =
      <String, TextEditingController>{};

  String _mode = 'total';
  bool _codEnabled = true;
  bool _saving = false;
  String? _error;

  static bool _boolOf(dynamic v, {bool fallback = true}) {
    if (v == null) return fallback;
    if (v is bool) return v;
    if (v is num) return v != 0;
    final s = v.toString().trim().toLowerCase();
    if (s == 'true' || s == '1' || s == 'yes') return true;
    if (s == 'false' || s == '0' || s == 'no') return false;
    return fallback;
  }

  @override
  void initState() {
    super.initState();
    _product = Map<String, dynamic>.from(widget.product);
    _currency = SupplierController.productCurrencyOf(_product);
    final d = _product;
    _codEnabled = _boolOf(d['codEnabled']);

    _price = TextEditingController(text: _numText(d['price']));
    _oldPrice = TextEditingController(text: _numText(d['oldPrice']));
    _cost = TextEditingController(text: _numText(d['cost'] ?? d['costPrice']));
    _threshold = TextEditingController(
      text: _intText(d['threshold'] ?? d['lowStockThreshold'] ?? 5, fallback: '5'),
    );
    _stockTotal = TextEditingController(text: _intText(d['stock'] ?? 0, fallback: '0'));

    _initSizes(d);
    _initColors(d);
    _initStockControllers(d);
    _mode = _initialMode(d);
  }

  static String _numText(dynamic v) {
    if (v == null) return '';
    final n = asDouble(v);
    if (n == 0 && asString(v).trim().isEmpty) return '';
    if (n == n.roundToDouble()) return n.round().toString();
    return n.toString();
  }

  static String _intText(dynamic v, {String fallback = '0'}) {
    if (v == null) return fallback;
    final s = asString(v).trim();
    if (s.isEmpty) return fallback;
    final n = double.tryParse(s);
    if (n == null) return fallback;
    return n.round().toString();
  }

  /// يقبل الفاصلة العربية/اللاتينية كفاصلة عشرية أيضاً (مثال: 12,5).
  static double? _parseNum(String raw) {
    var s = raw.trim().replaceAll(' ', '').replaceAll('٬', '').replaceAll('،', ',');
    if (s.isEmpty) return null;
    if (s.contains(',') && s.contains('.')) {
      // عند وجود النقطتين معاً: الفاصلة فاصلة آلاف والنقطة عشرية.
      s = s.replaceAll(',', '');
    } else {
      s = s.replaceAll(',', '.');
    }
    return double.tryParse(s);
  }

  void _initSizes(Map<String, dynamic> d) {
    final seen = <String>{};
    void add(dynamic raw) {
      final s = asString(raw).trim();
      if (s.isEmpty || !seen.add(s)) return;
      _sizes.add(s);
    }

    for (final k in const ['sizes', 'shoeSizes', 'kidSizes']) {
      for (final s in asList(d[k])) {
        add(s);
      }
    }
    if (_sizes.isEmpty) {
      for (final k in asMap(d['sizeStock']).keys) {
        add(k);
      }
    }
    if (_sizes.isEmpty) {
      for (final k in asMap(d['variantStock']).keys) {
        final parts = k.split('|');
        if (parts.length > 1) add(parts.sublist(1).join('|'));
      }
    }
  }

  void _initColors(Map<String, dynamic> d) {
    final seen = <String>{};
    void add(ProductColorItem c) {
      final key = c.hex.trim().isEmpty ? c.name.trim() : c.hex.trim().toLowerCase();
      if (key.isEmpty || !seen.add(key)) return;
      _colors.add(c);
    }

    for (final c in productColors(d)) {
      add(c);
    }
    if (_colors.isEmpty) {
      for (final k in asMap(d['colorStock']).keys) {
        final raw = k.trim();
        if (raw.isEmpty) continue;
        final hex = normalizeHexColor(raw, fallback: '');
        if (hex.isEmpty) {
          add(ProductColorItem(name: raw, hex: raw));
        } else {
          add(ProductColorItem(name: raw, hex: hex));
        }
      }
    }
    if (_colors.isEmpty) {
      for (final k in asMap(d['variantStock']).keys) {
        final parts = k.split('|');
        if (parts.length > 1) {
          final raw = parts.first.trim();
          if (raw.isEmpty) continue;
          final hex = normalizeHexColor(raw, fallback: '');
          add(ProductColorItem(name: raw, hex: hex.isEmpty ? raw : hex));
        }
      }
    }
  }

  static String _colorKey(ProductColorItem c) {
    final hex = c.hex.trim().isEmpty ? '' : normalizeHexColor(c.hex, fallback: '');
    return (hex.isEmpty ? c.hex : hex).trim().toLowerCase();
  }

  static String _variantKey(ProductColorItem c, String size) => '${_colorKey(c)}|$size';

  void _initStockControllers(Map<String, dynamic> d) {
    final sizeMap = asMap(d['sizeStock']);
    for (final s in _sizes) {
      _sizeCtrls[s] = TextEditingController(text: _intText(sizeMap[s], fallback: ''));
    }
    final colorMap = asMap(d['colorStock']);
    for (final c in _colors) {
      final key = _colorKey(c);
      _colorCtrls[key] = TextEditingController(
        text: _intText(colorMap[key] ?? colorMap[c.hex.toLowerCase()], fallback: ''),
      );
    }
    final variantMap = asMap(d['variantStock']);
    for (final c in _colors) {
      for (final s in _sizes) {
        final key = _variantKey(c, s);
        _variantCtrls[key] = TextEditingController(
          text: _intText(variantMap[key], fallback: ''),
        );
      }
    }
  }

  String _initialMode(Map<String, dynamic> d) {
    final stored = asString(d['stockMode']).trim();
    if (stored == 'matrix' && _sizes.isNotEmpty && _colors.isNotEmpty) return 'matrix';
    if (stored == 'sizes' && _sizes.isNotEmpty) return 'sizes';
    if (stored == 'colors' && _colors.isNotEmpty) return 'colors';
    if (stored == 'total') return 'total';
    if (_sizes.isNotEmpty && _colors.isNotEmpty && asMap(d['variantStock']).isNotEmpty) {
      return 'matrix';
    }
    if (_sizes.isNotEmpty && asMap(d['sizeStock']).isNotEmpty) return 'sizes';
    if (_colors.isNotEmpty && asMap(d['colorStock']).isNotEmpty) return 'colors';
    return 'total';
  }

  @override
  void dispose() {
    _price.dispose();
    _oldPrice.dispose();
    _cost.dispose();
    _threshold.dispose();
    _stockTotal.dispose();
    for (final c in _sizeCtrls.values) {
      c.dispose();
    }
    for (final c in _colorCtrls.values) {
      c.dispose();
    }
    for (final c in _variantCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  double get _rate {
    if (_currency == 'SAR') return SupplierScope.read(context).rates.sar;
    if (_currency == 'USD') return SupplierScope.read(context).rates.usd;
    return 1;
  }

  static int _qty(TextEditingController c) {
    final t = c.text.trim();
    if (t.isEmpty) return 0;
    return int.tryParse(t) ?? 0;
  }

  int get _thresholdValue {
    final n = int.tryParse(_threshold.text.trim());
    return n == null || n < 0 ? 5 : n;
  }

  int get _computedTotal {
    switch (_mode) {
      case 'sizes':
        var total = 0;
        for (final s in _sizes) {
          total += _qty(_sizeCtrls[s]!);
        }
        return total;
      case 'colors':
        var total = 0;
        for (final c in _colors) {
          total += _qty(_colorCtrls[_colorKey(c)]!);
        }
        return total;
      case 'matrix':
        var total = 0;
        for (final c in _colors) {
          for (final s in _sizes) {
            total += _qty(_variantCtrls[_variantKey(c, s)]!);
          }
        }
        return total;
      default:
        return _qty(_stockTotal);
    }
  }

  List<String> _lowItemsForPreview() {
    final th = _thresholdValue;
    final out = <String>[];
    if (_mode == 'sizes' || _mode == 'matrix') {
      for (final s in _sizes) {
        var total = 0;
        if (_mode == 'sizes') {
          total = _qty(_sizeCtrls[s]!);
        } else {
          for (final c in _colors) {
            total += _qty(_variantCtrls[_variantKey(c, s)]!);
          }
        }
        if (total <= th) out.add('$s: $total');
      }
    }
    if (_mode == 'colors' || _mode == 'matrix') {
      for (final c in _colors) {
        var total = 0;
        if (_mode == 'colors') {
          total = _qty(_colorCtrls[_colorKey(c)]!);
        } else {
          for (final s in _sizes) {
            total += _qty(_variantCtrls[_variantKey(c, s)]!);
          }
        }
        if (total <= th) out.add('${c.name}: $total');
      }
    }
    if (_mode == 'matrix' && out.isEmpty) {
      for (final c in _colors) {
        for (final s in _sizes) {
          final n = _qty(_variantCtrls[_variantKey(c, s)]!);
          if (n <= th) out.add('${c.name} / $s: $n');
        }
      }
    }
    return out;
  }

  int? _validateQty(TextEditingController c, String label) {
    final t = c.text.trim();
    if (t.isEmpty) return 0;
    final n = int.tryParse(t);
    if (n == null || n < 0) return null;
    if (n > 1000000) return null;
    return n;
  }

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    setState(() => _error = null);

    final c = SupplierScope.read(context);
    final canEditPricing = c.canEditPricing;
    final patch = <String, dynamic>{};

    if (canEditPricing) {
      final price = _parseNum(_price.text);
      if (price == null || price < 0) {
        setState(() => _error = 'أدخل سعراً صحيحاً غير سالب.');
        return;
      }

      double? oldPrice;
      final oldRaw = _oldPrice.text.trim();
      if (oldRaw.isNotEmpty) {
        oldPrice = _parseNum(oldRaw);
        if (oldPrice == null || oldPrice < 0) {
          setState(() => _error = 'السعر قبل الخصم غير صالح.');
          return;
        }
        if (oldPrice <= 0) oldPrice = null;
      }

      double? cost;
      final costRaw = _cost.text.trim();
      if (costRaw.isNotEmpty) {
        cost = _parseNum(costRaw);
        if (cost == null || cost < 0) {
          setState(() => _error = 'الكلفة غير صالحة.');
          return;
        }
      }

      patch['price'] = price;
      patch['oldPrice'] = oldPrice;
      patch['cost'] = cost;
    }

    final threshold = int.tryParse(_threshold.text.trim());
    if (threshold == null || threshold < 0) {
      setState(() => _error = 'حد التنبيه يجب أن يكون رقماً صحيحاً غير سالب.');
      return;
    }

    patch['threshold'] = threshold;
    patch['stockMode'] = _mode;
    patch['codEnabled'] = _codEnabled;

    if (_mode == 'total') {
      final total = int.tryParse(_stockTotal.text.trim());
      if (total == null || total < 0) {
        setState(() => _error = 'إجمالي المخزون يجب أن يكون رقماً صحيحاً غير سالب.');
        return;
      }
      patch['stock'] = total;
    } else if (_mode == 'sizes') {
      final map = <String, int>{};
      for (final s in _sizes) {
        final n = _validateQty(_sizeCtrls[s]!, 'مقاس $s');
        if (n == null) {
          setState(() => _error = 'كمية غير صالحة للمقاس $s.');
          return;
        }
        map[s] = n;
      }
      patch['sizeStock'] = map;
    } else if (_mode == 'colors') {
      final map = <String, int>{};
      for (final c in _colors) {
        final n = _validateQty(_colorCtrls[_colorKey(c)]!, 'اللون ${c.name}');
        if (n == null) {
          setState(() => _error = 'كمية غير صالحة للون ${c.name}.');
          return;
        }
        map[_colorKey(c)] = n;
      }
      patch['colorStock'] = map;
    } else {
      final variants = <String, int>{};
      final sizeTotals = <String, int>{for (final s in _sizes) s: 0};
      final colorTotals = <String, int>{for (final c in _colors) _colorKey(c): 0};
      for (final c in _colors) {
        for (final s in _sizes) {
          final n = _validateQty(_variantCtrls[_variantKey(c, s)]!, 'المقاس واللون');
          if (n == null) {
            setState(() => _error = 'كمية غير صالحة للون ${c.name} بمقاس $s.');
            return;
          }
          variants[_variantKey(c, s)] = n;
          sizeTotals[s] = (sizeTotals[s] ?? 0) + n;
          colorTotals[_colorKey(c)] = (colorTotals[_colorKey(c)] ?? 0) + n;
        }
      }
      patch['variantStock'] = variants;
      patch['sizeStock'] = sizeTotals;
      patch['colorStock'] = colorTotals;
    }

    setState(() => _saving = true);
    final id = asString(_product['id']).trim();
    final err = await c.saveProduct(id, patch);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _saving = false;
        _error = err;
      });
      return;
    }
    Map<String, dynamic>? updated;
    for (final p in c.products) {
      if (asString(p['id']).trim() == id) {
        updated = Map<String, dynamic>.from(p);
        break;
      }
    }
    setState(() {
      _saving = false;
      if (updated != null) _product = updated;
    });
    showChzSnack(
      context,
      canEditPricing
          ? '✅ تم حفظ السعر والكلفة والمخزون بنجاح.'
          : '✅ تم حفظ المخزون وحد التنبيه بنجاح.',
    );
    if (_lowItemsForPreview().isNotEmpty || _computedTotal <= threshold) {
      showChzSnack(
        context,
        '🔔 المنتج تحت حد التنبيه — سيصلك إشعار المخزون المنخفض.',
        duration: const Duration(seconds: 4),
      );
    }
  }

  Map<String, dynamic> _previewData() {
    final data = Map<String, dynamic>.from(_product);
    if (SupplierScope.read(context).canEditPricing) {
      final price = _parseNum(_price.text) ?? asDouble(_product['price']);
      final cost = _parseNum(_cost.text);
      data['price'] = price;
      data['cost'] = cost;
      final oldP = _parseNum(_oldPrice.text);
      if (oldP != null && oldP > 0) data['oldPrice'] = oldP;
    }
    data['threshold'] = _thresholdValue;
    data['stock'] = _computedTotal;
    if (_mode == 'sizes') {
      data['sizeStock'] = {
        for (final s in _sizes) s: _qty(_sizeCtrls[s]!),
      };
    } else if (_mode == 'colors') {
      data['colorStock'] = {
        for (final c in _colors) _colorKey(c): _qty(_colorCtrls[_colorKey(c)]!),
      };
    } else if (_mode == 'matrix') {
      data['variantStock'] = {
        for (final c in _colors)
          for (final s in _sizes)
            _variantKey(c, s): _qty(_variantCtrls[_variantKey(c, s)]!),
      };
    }
    return data;
  }

  void _openPreview() {
    final c = SupplierScope.read(context);
    final name = asString(_product['name']).trim();
    showProductPreviewDialog(
      context,
      data: _previewData(),
      rates: c.rates,
      categoryLabel: asString(_product['category']).trim(),
      subcatLabel: asString(_product['subcat']).trim(),
    );
    if (name.isEmpty) {
      // لا شيء؛ المعاينة تعرض "منتج بدون اسم".
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SupplierScope.of(context);
    final name = asString(_product['name']).trim().isEmpty
        ? 'منتج بدون اسم'
        : asString(_product['name']).trim();
    final brand = asString(_product['brand']).trim();
    final images = normalizeProductImages(_product);
    final img = images.isEmpty ? '' : images.first;
    final total = _computedTotal;
    final threshold = _thresholdValue;
    final lowItems = _lowItemsForPreview();
    final isLow = _mode == 'total' ? total <= threshold : lowItems.isNotEmpty;
    final canEditPricing = c.canEditPricing;
    final priceVal = canEditPricing
        ? (_parseNum(_price.text) ?? 0)
        : asDouble(_product['price']);
    final costVal = canEditPricing ? _parseNum(_cost.text) : null;
    final rate = _rate;
    final priceYer = priceVal * rate;
    final costYer = costVal == null ? null : costVal * rate;
    final marginYer = costYer == null ? null : priceYer - costYer;

    final canSizes = _sizes.isNotEmpty;
    final canColors = _colors.isNotEmpty;

    return Scaffold(
      backgroundColor: ChzColors.bg,
      appBar: AppBar(
        backgroundColor: ChzColors.layer,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: ChzColors.violet),
          onPressed: _saving ? null : () => Navigator.of(context).maybePop(),
        ),
        title: const Text(
          'تعديل المنتج',
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 16,
            fontWeight: FontWeight.w900,
            color: Colors.white,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 10),
            child: ChzIconButton(
              icon: Icons.visibility_rounded,
              tooltip: 'معاينة كما تظهر للعميل',
              onTap: _openPreview,
            ),
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: ChzColors.scaffoldGradient),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 1080;
              final pad = constraints.maxWidth >= 700 ? 20.0 : 14.0;
              final content = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error != null) InlineError(text: _error!),
                  _headerCard(name, brand, img),
                  const SizedBox(height: 12),
                  if (canEditPricing) ...[
                    _priceCard(currency: _currency, rate: rate, priceYer: priceYer, costYer: costYer, marginYer: marginYer),
                    const SizedBox(height: 12),
                  ] else ...[
                    const _PricingRestrictedCard(),
                    const SizedBox(height: 12),
                  ],
                  _stockCard(
                    total: total,
                    threshold: threshold,
                    lowItems: lowItems,
                    isLow: isLow,
                    canSizes: canSizes,
                    canColors: canColors,
                  ),
                  const SizedBox(height: 12),
                  _codCard(),
                  const SizedBox(height: 16),
                  GradientButton(
                    label: _saving ? 'جارٍ حفظ التعديلات...' : 'حفظ التعديلات',
                    icon: Icons.save_rounded,
                    expand: true,
                    busy: _saving,
                    fontSize: 14,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    onPressed: _saving ? null : _save,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    canEditPricing
                        ? 'تُحفظ التعديلات عبر خادم CHIZEN الآمن، ويتم تحديث السعر بالعملات ومؤشرات المخزون تلقائياً.'
                        : 'تُحفظ تعديلات المخزون وحد التنبيه عبر خادم CHIZEN الآمن، وتُحدَّث مؤشرات المخزون تلقائياً.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 11,
                      color: ChzColors.violet,
                      fontWeight: FontWeight.w700,
                      height: 1.6,
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
              );

              if (!wide) {
                return SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(pad, pad, pad, 26),
                  child: content,
                );
              }
              return Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(pad, pad, pad, 26),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 920),
                    child: content,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _headerCard(String name, String brand, String img) {
    return ChzCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: img.isEmpty
                ? Container(
                    width: 76,
                    height: 86,
                    color: const Color(0x33231A44),
                    alignment: Alignment.center,
                    child: const Icon(Icons.image_outlined, color: ChzColors.violet, size: 26),
                  )
                : ChzImage(url: img, width: 76, height: 86, fit: BoxFit.cover, radius: 0),
          ),
          const SizedBox(width: 12),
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
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    height: 1.35,
                  ),
                ),
                if (brand.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    brand,
                    style: const TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: ChzColors.violet,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 5,
                  children: [
                    ToneBadge(
                      label: '💱 العملة: $_currency',
                      tone: _currency == 'YER' ? 'violet' : 'blue',
                    ),
                    if (_sizes.isNotEmpty)
                      ToneBadge(label: '📏 ${_sizes.length} مقاس', tone: 'blue'),
                    if (_colors.isNotEmpty)
                      ToneBadge(label: '🎨 ${_colors.length} لون', tone: 'violet'),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _priceCard({
    required String currency,
    required double rate,
    required double priceYer,
    required double? costYer,
    required double? marginYer,
  }) {
    return ChzCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('💰 السعر والكلفة'),
          const SizedBox(height: 4),
          Text(
            'العملة الأصلية للمنتج: $currency${currency == 'YER' ? '' : ' (1 $currency ≈ ${formatInt(rate)} ر.ي)'}',
            style: const TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: ChzColors.violet,
            ),
          ),
          const SizedBox(height: 12),
          ResponsiveGrid(
            minItemWidth: 210,
            maxColumns: 3,
            spacing: 10,
            runSpacing: 10,
            children: [
              TextField(
                controller: _price,
                enabled: !_saving,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                style: chzInputStyle,
                textDirection: TextDirection.ltr,
                onChanged: (_) => setState(() {}),
                decoration: chzInput(
                  label: 'السعر ($currency) *',
                  hint: '0',
                  prefixIcon: const Padding(
                    padding: EdgeInsetsDirectional.only(start: 12, end: 6),
                    child: Icon(Icons.sell_rounded, color: ChzColors.violet, size: 18),
                  ),
                ),
              ),
              TextField(
                controller: _oldPrice,
                enabled: !_saving,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                style: chzInputStyle,
                textDirection: TextDirection.ltr,
                onChanged: (_) => setState(() {}),
                decoration: chzInput(
                  label: 'السعر قبل الخصم ($currency)',
                  hint: 'اتركه فارغاً إن لم يوجد خصم',
                  prefixIcon: const Padding(
                    padding: EdgeInsetsDirectional.only(start: 12, end: 6),
                    child: Icon(Icons.local_offer_outlined, color: ChzColors.violet, size: 18),
                  ),
                ),
              ),
              TextField(
                controller: _cost,
                enabled: !_saving,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                style: chzInputStyle,
                textDirection: TextDirection.ltr,
                onChanged: (_) => setState(() {}),
                decoration: chzInput(
                  label: 'الكلفة ($currency)',
                  hint: 'كلفة شراء الوحدة',
                  prefixIcon: const Padding(
                    padding: EdgeInsetsDirectional.only(start: 12, end: 6),
                    child: Icon(Icons.payments_outlined, color: ChzColors.violet, size: 18),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0x590D0A24),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: ChzColors.borderSoft),
            ),
            child: Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                _miniStat('السعر بالريال اليمني', '${formatInt(priceYer)} ر.ي'),
                if (costYer != null)
                  _miniStat('الكلفة بالريال اليمني', '${formatInt(costYer)} ر.ي'),
                if (marginYer != null)
                  _miniStat(
                    'هامش الربح',
                    '${formatInt(marginYer)} ر.ي',
                    color: marginYer < 0
                        ? ChzColors.redLight
                        : (marginYer == 0 ? ChzColors.amberLight : ChzColors.greenLight),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniStat(String label, String value, {Color? color}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: ChzColors.violet,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 13,
            fontWeight: FontWeight.w900,
            color: color ?? Colors.white,
          ),
        ),
      ],
    );
  }

  Widget _stockCard({
    required int total,
    required int threshold,
    required List<String> lowItems,
    required bool isLow,
    required bool canSizes,
    required bool canColors,
  }) {
    return ChzCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('📦 المخزون وحد التنبيه'),
          const SizedBox(height: 10),
          TextField(
            controller: _threshold,
            enabled: !_saving,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: chzInputStyle,
            textDirection: TextDirection.ltr,
            onChanged: (_) => setState(() {}),
            decoration: chzInput(
              label: 'حد التنبيه (عدد الوحدات)',
              hint: '5',
              prefixIcon: const Padding(
                padding: EdgeInsetsDirectional.only(start: 12, end: 6),
                child: Icon(Icons.notifications_active_outlined,
                    color: ChzColors.violet, size: 18),
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'طريقة توزيع المخزون',
            style: TextStyle(
              fontFamily: 'Tajawal',
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: ChzColors.violet,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChipPill(
                label: 'إجمالي فقط',
                active: _mode == 'total',
                onTap: _saving ? () {} : () => setState(() => _mode = 'total'),
              ),
              if (canSizes)
                ChipPill(
                  label: 'حسب المقاس',
                  active: _mode == 'sizes',
                  onTap: _saving ? () {} : () => setState(() => _mode = 'sizes'),
                ),
              if (canColors)
                ChipPill(
                  label: 'حسب اللون',
                  active: _mode == 'colors',
                  onTap: _saving ? () {} : () => setState(() => _mode = 'colors'),
                ),
              if (canSizes && canColors)
                ChipPill(
                  label: 'مقاس × لون',
                  active: _mode == 'matrix',
                  onTap: _saving ? () {} : () => setState(() => _mode = 'matrix'),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (_mode == 'total')
            TextField(
              controller: _stockTotal,
              enabled: !_saving,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: chzInputStyle,
              textDirection: TextDirection.ltr,
              onChanged: (_) => setState(() {}),
              decoration: chzInput(
                label: 'إجمالي الكمية المتوفرة',
                hint: '0',
                prefixIcon: const Padding(
                  padding: EdgeInsetsDirectional.only(start: 12, end: 6),
                  child: Icon(Icons.inventory_2_outlined, color: ChzColors.violet, size: 18),
                ),
              ),
            )
          else if (_mode == 'sizes')
            _sizesGrid()
          else if (_mode == 'colors')
            _colorsGrid()
          else
            _matrixGrid(),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: isLow ? const Color(0x26F59E0B) : const Color(0x2622C55E),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isLow ? const Color(0x66F59E0B) : const Color(0x5522C55E),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 5,
                  children: [
                    Text(
                      'إجمالي المخزون: ${formatInt(total)}',
                      style: const TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      isLow
                          ? '⚠️ تحت حد التنبيه ($threshold)'
                          : '✅ المخزون أعلى من حد التنبيه ($threshold)',
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: isLow ? ChzColors.amberLight : ChzColors.greenLight,
                      ),
                    ),
                  ],
                ),
                if (lowItems.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    'مقاسات/ألوان منخفضة: ${lowItems.take(12).join('، ')}${lowItems.length > 12 ? ' و${lowItems.length - 12} أخرى' : ''}',
                    style: const TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: ChzColors.violetSoft,
                      height: 1.6,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _codCard() {
    return ChzCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionTitle('💵 الدفع عند الاستلام'),
                SizedBox(height: 6),
                Text(
                  'عند التعطيل يظهر للعميل: هذا المنتج لا يتوفر له دفع عند الاستلام.',
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: ChzColors.violet,
                    height: 1.6,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Switch(
            value: _codEnabled,
            activeColor: ChzColors.violet,
            onChanged: _saving
                ? null
                : (v) => setState(() => _codEnabled = v),
          ),
        ],
      ),
    );
  }

  Widget _qtyField({
    required TextEditingController controller,
    required String label,
    required String hint,
  }) {
    final n = int.tryParse(controller.text.trim());
    final low = n != null && n <= _thresholdValue;
    return TextField(
      controller: controller,
      enabled: !_saving,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      style: chzInputStyle,
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: hint,
        labelText: label,
        isDense: true,
        filled: true,
        fillColor: ChzColors.fieldFill,
        hintStyle: TextStyle(
          color: ChzColors.violet.withValues(alpha: 0.55),
          fontSize: 13,
          fontFamily: 'Tajawal',
        ),
        labelStyle: TextStyle(
          color: low ? ChzColors.amberLight : ChzColors.violet,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          fontFamily: 'Tajawal',
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: BorderSide(
            color: low ? const Color(0x88F59E0B) : ChzColors.border,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: BorderSide(
            color: low ? ChzColors.amber : ChzColors.purple,
            width: 1.4,
          ),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: ChzColors.borderSoft),
        ),
      ),
    );
  }

  Widget _sizesGrid() {
    return ResponsiveGrid(
      minItemWidth: 128,
      maxColumns: 5,
      spacing: 9,
      runSpacing: 9,
      children: [
        for (final s in _sizes)
          _qtyField(
            controller: _sizeCtrls[s]!,
            label: 'مقاس $s',
            hint: '0',
          ),
      ],
    );
  }

  Widget _colorsGrid() {
    return ResponsiveGrid(
      minItemWidth: 160,
      maxColumns: 3,
      spacing: 9,
      runSpacing: 9,
      children: [
        for (final c in _colors)
          Row(
            children: [
              _colorDot(c),
              const SizedBox(width: 7),
              Expanded(
                child: _qtyField(
                  controller: _colorCtrls[_colorKey(c)]!,
                  label: c.name,
                  hint: '0',
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _matrixGrid() {
    final bySize = <String, List<ProductColorItem>>{};
    for (final s in _sizes) {
      bySize[s] = _colors;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'أدخل كمية كل لون لكل مقاس (الخلايا الفارغة تعني 0).',
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: ChzColors.violet,
          ),
        ),
        const SizedBox(height: 8),
        for (final entry in bySize.entries) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 9),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0x400D0A24),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: ChzColors.borderSoft),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'مقاس ${entry.key}',
                  style: const TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    color: ChzColors.violetSoft,
                  ),
                ),
                const SizedBox(height: 7),
                Wrap(
                  spacing: 9,
                  runSpacing: 9,
                  children: [
                    for (final c in entry.value)
                      SizedBox(
                        width: 132,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                _colorDot(c),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    c.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: 'Tajawal',
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: ChzColors.violet,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            _qtyField(
                              controller: _variantCtrls[_variantKey(c, entry.key)]!,
                              label: 'الكمية',
                              hint: '0',
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _colorDot(ProductColorItem c) {
    Color? col;
    final hex = c.hex.replaceAll('#', '');
    if (hex.length == 6) {
      final v = int.tryParse(hex, radix: 16);
      if (v != null) col = Color(0xFF000000 | v);
    }
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        color: col ?? const Color(0x33FFFFFF),
        shape: BoxShape.circle,
        border: Border.all(color: ChzColors.border),
      ),
    );
  }
}

/// بطاقة توضيحية لبقية الموردين: السعر والكلفة غير قابلين للتعديل من حسابهم.
class _PricingRestrictedCard extends StatelessWidget {
  const _PricingRestrictedCard();

  @override
  Widget build(BuildContext context) {
    return const ChzCard(
      padding: EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lock_outline_rounded, color: ChzColors.violet, size: 20),
          SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionTitle('🔒 الأسعار والكلفة'),
                SizedBox(height: 6),
                Text(
                  'تعديل سعر البيع والسعر قبل الخصم والكلفة متاح فقط لحساب «توريد شيزن». يمكنك من هنا تعديل المخزون وحد التنبيه حسب المقاس واللون.',
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: ChzColors.violetSoft,
                    height: 1.6,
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
