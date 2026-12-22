import 'package:flutter/material.dart';

/// 各タブの見出し上部に表示する装飾レース帯。
/// assets/images/lace.webpは単色(黒)の塗りつぶし柄として作ってあり、
/// ColorFilteredで現在のテーマカラーに着色して表示する(テーマ変更に
/// 追従させるため。着色しないと黒のまま出てしまう)。塗りつぶし柄は
/// ほぼ不透明なため、alphaを上げすぎるとテーマカラーより濃く・黒に
/// 近く見えてしまう。淡いテーマカラーの装飾に留めるため0.6程度にする。
/// 1つの柄(アーチ状モチーフ)が画像の端から端まで隙間なく収まっており、
/// 横に繰り返しても柄がつながるように作られているため、
/// ImageRepeat.repeatXで横一面にループ表示する(縦横の比率は
/// BoxFit.fitHeightで維持し、引き伸ばさない)。
class LaceBand extends StatelessWidget {
  final double height;

  const LaceBand({super.key, this.height = 40});

  @override
  Widget build(BuildContext context) {
    return ColorFiltered(
      colorFilter: ColorFilter.mode(
        Theme.of(context).primaryColor.withValues(alpha: 0.6),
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
