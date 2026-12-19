import 'package:flutter/material.dart';

/// 各タブの見出し上部に表示する装飾レース帯。
/// assets/images/lace.webpは単色(黒)の線画(1456x800)として作ってあり、
/// ColorFilteredで現在のテーマカラーに着色して表示する(テーマ変更に追従
/// させるため。着色しないと黒のまま出てしまう)。
/// 単一のモチーフ画像であり横に繰り返すタイルではないため、BoxFit.contain
/// で中央に1つだけ表示し、元の比率のまま縦横に引き伸ばさない。
class LaceBand extends StatelessWidget {
  final double height;

  const LaceBand({super.key, this.height = 64});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: ColorFiltered(
        colorFilter: ColorFilter.mode(
          Theme.of(context).primaryColor.withValues(alpha: 0.55),
          BlendMode.srcIn,
        ),
        child: Image.asset(
          'assets/images/lace.webp',
          height: height,
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}
