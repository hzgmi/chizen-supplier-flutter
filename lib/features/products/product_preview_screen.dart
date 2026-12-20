import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../data/models.dart';
import '../../state/supplier_controller.dart';
import '../../widgets/common.dart';
import 'product_helpers.dart';
import 'product_preview.dart';

/// شاشة معاينة المنتج كما يظهر للعميل.
class ProductPreviewScreen extends StatelessWidget {
  const ProductPreviewScreen({super.key, required this.product});

  final Map<String, dynamic> product;

  @override
  Widget build(BuildContext context) {
    final c = SupplierScope.of(context);
    final name = asString(product['name']).trim().isEmpty
        ? 'منتج بدون اسم'
        : asString(product['name']).trim();
    final category = asString(product['categoryLabel'] ?? product['category']).trim();
    final subcat = asString(product['subcatLabel'] ?? product['subcat']).trim();
    return Scaffold(
      backgroundColor: ChzColors.bg,
      appBar: AppBar(
        backgroundColor: ChzColors.layer,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: ChzColors.violet),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          'معاينة: $name',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 15,
            fontWeight: FontWeight.w900,
            color: Colors.white,
          ),
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: ChzColors.scaffoldGradient),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 30),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: ProductPreview(
                  data: product,
                  rates: c.rates,
                  categoryLabel: category,
                  subcatLabel: subcat,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
