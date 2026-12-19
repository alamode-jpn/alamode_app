import 'package:flutter/material.dart';
import 'package:alamode_app/main.dart';

/// デスクトップ等の広い画面でモバイル向けレイアウトが画面幅いっぱいに
/// 間延びして見えるのを防ぐため、コンテンツを中央寄せで最大幅に収める。
/// モバイル幅（maxWidth未満）では何も変えない。
/// 両サイドの余白はヘッダーのレース装飾などが途中で途切れて見えないよう、
/// 単色の背景で埋めてコンテンツをカードのように浮かせる。
class ResponsiveWidthBox extends StatelessWidget {
  final Widget child;
  final double maxWidth;

  const ResponsiveWidthBox({
    super.key,
    required this.child,
    this.maxWidth = 760,
  });

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.greyLight,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          // 影(boxShadow)は使わない。ぼかしが上端にもにじみ、ヘッダー直下の
          // 日付帯やレース帯の白地にグレーの帯として透けて見えてしまうため。
          child: ColoredBox(
            color: Colors.white,
            child: child,
          ),
        ),
      ),
    );
  }
}
