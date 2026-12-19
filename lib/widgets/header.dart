import 'package:flutter/material.dart';
import 'package:alamode_app/main.dart';

class Header extends StatelessWidget implements PreferredSizeWidget {
  const Header({super.key});

  @override
  Size get preferredSize => const Size.fromHeight(46);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      // 背景は常にbackgroundColor(白)で確実に塗りつぶす。デスクトップ等の
      // 広い画面での左右のグレー帯はflexibleSpaceで上に重ねるだけの
      // 付加的な装飾とし、万一レイアウトがずれても白自体は常に保たれる
      // ようにする（本体を囲うResponsiveWidthBoxと同じ760pxに合わせる）。
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      toolbarHeight: 46,
      flexibleSpace: LayoutBuilder(
        builder: (context, constraints) {
          final sideWidth = (constraints.maxWidth - 760) / 2;
          if (sideWidth <= 0) return const SizedBox.shrink();
          return Row(
            children: [
              Container(width: sideWidth, color: AppColors.greyLight),
              const Spacer(),
              Container(width: sideWidth, color: AppColors.greyLight),
            ],
          );
        },
      ),
      title: ValueListenableBuilder<int>(
        valueListenable: themeNotifier,
        builder: (context, themeIndex, _) {
          final key = appThemes[themeIndex]['key'] as String;
          // 下の日付帯・レース帯との余白を詰めるため、上下非対称にする
          // (上は画面上端からのクリアランス確保、下はできるだけ詰める)。
          return Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 2),
            child: Image.asset(
              'assets/images/logo/$key.webp',
              height: 32,
            ),
          );
        },
      ),
      centerTitle: true,
    );
  }
}
