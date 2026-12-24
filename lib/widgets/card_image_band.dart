import 'package:flutter/material.dart';
import 'package:alamode_app/main.dart';
import 'package:alamode_app/widgets/category_placeholder.dart';

/// Search/Fav/Memoの商品カードに共通する画像帯。
/// 高さはカード幅に対する比率(幅×0.5、180〜340pxでクランプ)で決め、画像の
/// 枚数(0〜3枚)によらず同じカード幅では同じ高さになる。
/// 写真(1〜3枚)・0枚(カテゴリ別の線画)いずれもBoxFit.coverで枠いっぱいに
/// 埋め、画像セル内に白空白が出ないようにする。2〜3枚は等幅に並べ、
/// 仕切りは白2pxのみ。角丸は帯全体に付け、セルごとには付けない。
class CardImageBand extends StatelessWidget {
  final List<String> imageUrls;
  final List<String?> categories;
  final double borderRadius;
  final Widget Function(BuildContext context, String url) imageBuilder;
  // 幅に対する高さの比率(width / height)。呼び出し側のカードデザインに
  // 合わせて指定する(例: Search/Favグリッドは3:2・4:3、Memoは幅×0.38)。
  final double aspectRatio;

  const CardImageBand({
    super.key,
    required this.imageUrls,
    required this.imageBuilder,
    this.categories = const [null],
    this.borderRadius = 6,
    this.aspectRatio = 2.0,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite ? constraints.maxWidth : 350.0;
        final height = width / aspectRatio;
        return Container(
          height: height,
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(borderRadius),
            border: imageUrls.isEmpty
                ? Border.all(color: AppColors.greyDark.withValues(alpha: 0.6))
                : null,
          ),
          clipBehavior: Clip.antiAlias,
          child: imageUrls.isEmpty
              ? _buildPlaceholder()
              : Row(
                  // stretchにしないと各セルの高さが画像の縦横比任せになり、
                  // BoxFit.coverを指定していてもセル内に白空白が残ってしまう。
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (int i = 0; i < imageUrls.length; i++) ...[
                      if (i > 0) Container(width: 2, color: Colors.white),
                      Expanded(child: imageBuilder(context, imageUrls[i])),
                    ],
                  ],
                ),
        );
      },
    );
  }

  Widget _buildPlaceholder() {
    final cats = categories.isEmpty ? const <String?>[null] : categories;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < cats.length; i++) ...[
          if (i > 0) Container(width: 2, color: Colors.white),
          Expanded(
            child: Image.asset(
              CategoryPlaceholder.getImagePath(cats[i]),
              fit: BoxFit.cover,
            ),
          ),
        ],
      ],
    );
  }
}
