import 'package:flutter/material.dart';
import 'package:alamode_app/main.dart';
import 'package:alamode_app/widgets/category_placeholder.dart';

/// Search/Fav/Memoの商品カードに共通する画像帯。
/// 画像の枚数(0〜3枚)によらず高さを固定し、見た目の揺れを無くす。
/// - 1枚: カード幅いっぱいの大きな写真（横長の帯で小さく見せない）。
/// - 2〜3枚: 等幅に並べ、仕切りは細い白線のみ。
/// - 0枚: カテゴリ別の線画を、色を付けずに白地＋細い罫の枠で図版のように見せる。
class CardImageBand extends StatelessWidget {
  final List<String> imageUrls;
  final List<String?> categories;
  final double height;
  final double borderRadius;
  final Widget Function(BuildContext context, String url) imageBuilder;

  const CardImageBand({
    super.key,
    required this.imageUrls,
    required this.imageBuilder,
    this.categories = const [null],
    this.height = 150,
    this.borderRadius = 6,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: imageUrls.isEmpty
            ? _buildPlaceholder()
            : Row(
                children: [
                  for (int i = 0; i < imageUrls.length; i++) ...[
                    if (i > 0) Container(width: 2, color: Colors.white),
                    Expanded(child: imageBuilder(context, imageUrls[i])),
                  ],
                ],
              ),
      ),
    );
  }

  Widget _buildPlaceholder() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          for (int i = 0; i < categories.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: _buildFramedIcon(categories[i])),
          ],
        ],
      ),
    );
  }

  Widget _buildFramedIcon(String? category) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.greyDark, width: 1),
      ),
      padding: const EdgeInsets.all(14),
      child: Image.asset(
        CategoryPlaceholder.getImagePath(category),
        fit: BoxFit.contain,
      ),
    );
  }
}
