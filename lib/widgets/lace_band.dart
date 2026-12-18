import 'package:flutter/material.dart';

/// 各タブの見出し上部に表示する装飾レース帯。
/// assets/images/lace.webpは単色(黒)の線画として作ってあり、ColorFilteredで
/// 現在のテーマカラーに着色して表示する(テーマ変更に追従させるため)。
/// 画像自体が表示幅(最大760px)の2倍以上あるため、どのビューポート幅でも
/// 継ぎ目が目立たない前提で作ってあるが、念のためrepeatXのままにしてある。
class LaceBand extends StatelessWidget {
  final double height;

  const LaceBand({super.key, this.height = 28});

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
