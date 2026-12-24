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

/// サブ画面のAppBarは画面全幅に表示されるため、デスクトップ等の広い画面では
/// 戻る矢印・ゴミ箱などの操作要素が画面の物理的な端(ResponsiveWidthBoxが
/// 作るカラムの外側、グレーの余白の上)に表示されてしまう。この関数で
/// カラム(既定760px)の左右端と揃うパディング幅を計算し、AppBarの
/// leading/actionsにそのパディングを足して内側に寄せるために使う。
double responsiveSidePadding(BuildContext context, {double maxWidth = 760}) {
  final screenWidth = MediaQuery.of(context).size.width;
  return ((screenWidth - maxWidth) / 2).clamp(0.0, double.infinity);
}

/// AppBarの`leading`はデフォルトで幅56pxに固定されるため、上記の
/// `responsiveSidePadding`をそのまま`leading`内の`Padding`に足しただけでは
/// (デスクトップ幅で値が大きくなると)ボタンがその固定幅の外に押し出され、
/// 見た目はそれらしく描画されても実際のタップ判定領域から外れてクリック
/// 不能になる不具合があった。`AppBar(leadingWidth: ...)`にこの値を渡し、
/// 枠自体をパディング分広げることで解消する。`buttonWidth`は矢印ボタン
/// 自体の幅(タップ領域44px以上を確保しつつ、既定のIconButtonは48px)。
double responsiveLeadingWidth(BuildContext context,
    {double buttonWidth = 48, double maxWidth = 760}) {
  return buttonWidth + responsiveSidePadding(context, maxWidth: maxWidth);
}
