import 'package:flutter/material.dart';

/// 各タブの見出し上部に表示する装飾レース帯。
/// assets/images/lace.webpは単色(黒)の線画として作ってあり、ColorFiltered
/// で現在のテーマカラーに着色して表示する(テーマ変更に追従させるため。
/// 着色しないと黒のまま出てしまう)。
/// 1つの柄(アーチ状モチーフ)が画像の端から端まで隙間なく収まっており、
/// 横に繰り返しても柄がつながるように作られているため、
/// ImageRepeat.repeatXで横一面にループ表示する(縦横の比率は
/// BoxFit.fitHeightで維持し、引き伸ばさない)。
class LaceBand extends StatelessWidget {
  final double height;

  const LaceBand({super.key, this.height = 64});

  @override
  Widget build(BuildContext context) {
    return ColorFiltered(
      colorFilter: ColorFilter.mode(
        Theme.of(context).primaryColor.withValues(alpha: 0.55),
        BlendMode.srcIn,
      ),
      child: Container(
        height: height,
        width: double.infinity,
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/lace.webp'),
            repeat: ImageRepeat.repeatX,
            fit: BoxFit.fitHeight,
          ),
        ),
      ),
    );
  }
}
