import 'package:flutter/material.dart';
import 'package:alamode_app/main.dart';

/// 一覧(Search/Memo/Favorite)の最後に表示する飾り。スクロールしないと
/// 辿り着けないほどの件数がある時だけ、呼び出し側が条件付きで表示する
/// (件数が少なくスクロール不要な一覧では出さない)。
/// 「— fin —」のみのシンプルな表示(レースモチーフは削除済み)。
class EndOfListFooter extends StatelessWidget {
  const EndOfListFooter({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(top: 24, bottom: 64),
      child: Text(
        '— fin —',
        style: TextStyle(
          fontFamily: 'PlayfairDisplay',
          fontSize: 11,
          letterSpacing: 11 * 0.15,
          color: AppColors.greyDark,
        ),
      ),
    );
  }
}
