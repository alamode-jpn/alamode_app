import 'package:flutter/material.dart';
import 'package:alamode_app/main.dart';

/// 商品写真が無い場合に表示するカテゴリー別の線画プレースホルダー。
/// 画像セル内の白空白をゼロにするため、他の画像セルと同様にBoxFit.coverで
/// 枠いっぱいに表示する(containでの中央小表示・余白は廃止)。
class CategoryPlaceholder extends StatelessWidget {
  final String? category;
  final double height;

  const CategoryPlaceholder({super.key, this.category, this.height = 110});

  static const _imageCategories = {
    'クッキー': 'assets/images/cookie.webp',
    'ショコラ': 'assets/images/chocolat.webp',
    '和菓子': 'assets/images/wagashi.webp',
    '焼き菓子': 'assets/images/baked.webp',
    'ゼリー・プリン': 'assets/images/pudding.webp',
    'その他': 'assets/images/others.webp',
  };

  static String getImagePath(String? category) =>
      _imageCategories[category] ?? 'assets/images/others.webp';

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // heightが有限値ならそれを使い、double.infinity等が渡された場合は
        // 親から与えられた実際の高さ制約にフォールバックする。
        final resolvedHeight =
            height.isFinite ? height : (constraints.maxHeight.isFinite ? constraints.maxHeight : 110.0);
        return Container(
          width: double.infinity,
          height: resolvedHeight,
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: AppColors.greyDark.withValues(alpha: 0.6)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Image.asset(getImagePath(category), fit: BoxFit.cover),
        );
      },
    );
  }
}
