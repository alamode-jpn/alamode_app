import 'package:flutter/material.dart';
import 'package:alamode_app/main.dart';

/// 商品写真が無い場合に表示するカテゴリー別の線画プレースホルダー。
/// 背景は白、外周に1本だけの細い罫を付ける(ベージュ面・個別の枠は使わない)。
/// 線画は「画像エリアの高さ」を基準に70〜80%の大きさで中央表示し、幅は
/// 利用可能な幅いっぱいまで使う(高さだけで正方形相当にクランプしない)。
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
        final width = constraints.maxWidth.isFinite ? constraints.maxWidth : 200.0;
        // heightが有限値ならそれを使い、double.infinity等が渡された場合は
        // 親から与えられた実際の高さ制約にフォールバックする。
        final resolvedHeight =
            height.isFinite ? height : (constraints.maxHeight.isFinite ? constraints.maxHeight : 110.0);
        final iconHeight = resolvedHeight * 0.75;
        return Container(
          width: double.infinity,
          height: resolvedHeight,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: AppColors.greyDark.withValues(alpha: 0.6)),
          ),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: iconHeight, maxWidth: width),
            child: Image.asset(getImagePath(category), fit: BoxFit.contain),
          ),
        );
      },
    );
  }
}
