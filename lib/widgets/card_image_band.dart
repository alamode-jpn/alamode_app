import 'package:flutter/material.dart';
import 'package:alamode_app/main.dart';
import 'package:alamode_app/widgets/category_placeholder.dart';

/// Search/Fav/Memoの商品カードに共通する画像帯。
/// 高さはカード幅に対する比率(幅×0.5、180〜340pxでクランプ)で決め、画像の
/// 枚数(0〜3枚)によらず同じカード幅では同じ高さになる。
/// - 写真(1〜3枚): 全セル同じBoxFit.coverで空白なく埋める。2〜3枚は等幅に並べ、
///   仕切りは白2pxのみ。角丸は帯全体に付け、セルごとには付けない。
/// - 0枚: カテゴリ別の線画を、帯の高さの70〜80%の大きさで中央に大きく表示する。
///   白地＋帯全体の外周に1本だけの細い罫（セルごとの枠は付けない）。
class CardImageBand extends StatelessWidget {
  final List<String> imageUrls;
  final List<String?> categories;
  final double borderRadius;
  final Widget Function(BuildContext context, String url) imageBuilder;

  const CardImageBand({
    super.key,
    required this.imageUrls,
    required this.imageBuilder,
    this.categories = const [null],
    this.borderRadius = 6,
  });

  static double heightForWidth(double width) {
    return (width * 0.5).clamp(180.0, 340.0);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite ? constraints.maxWidth : 350.0;
        final height = heightForWidth(width);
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
              ? _buildPlaceholder(width, height)
              : Row(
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

  Widget _buildPlaceholder(double bandWidth, double bandHeight) {
    const gap = 12.0;
    final gapTotal = gap * (categories.length - 1);
    final maxIconWidth = categories.isEmpty
        ? bandWidth
        : (bandWidth - gapTotal) / categories.length;
    final iconSize = (bandHeight * 0.75).clamp(0.0, maxIconWidth);
    return Container(
      alignment: Alignment.center,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < categories.length; i++) ...[
            if (i > 0) const SizedBox(width: gap),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: iconSize, maxWidth: iconSize),
              child: Image.asset(
                CategoryPlaceholder.getImagePath(categories[i]),
                fit: BoxFit.contain,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
