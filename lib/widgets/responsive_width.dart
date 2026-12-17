import 'package:flutter/material.dart';

/// デスクトップ等の広い画面でモバイル向けレイアウトが画面幅いっぱいに
/// 間延びして見えるのを防ぐため、コンテンツを中央寄せで最大幅に収める。
/// モバイル幅（maxWidth未満）では何も変えない。
class ResponsiveWidthBox extends StatelessWidget {
  final Widget child;
  final double maxWidth;

  const ResponsiveWidthBox({
    super.key,
    required this.child,
    this.maxWidth = 600,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
