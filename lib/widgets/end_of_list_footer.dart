import 'package:flutter/material.dart';
import 'package:alamode_app/main.dart';

/// 一覧(Search/Memo/Favorite)の最後に表示する飾り。スクロールしないと
/// 辿り着けないほどの件数がある時だけ、呼び出し側が条件付きで表示する
/// (件数が少なくスクロール不要な一覧では出さない)。
/// レース小モチーフ(lace.webpをテーマ色60%に着色)+「— fin —」の2段構成。
class EndOfListFooter extends StatelessWidget {
  const EndOfListFooter({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 48, bottom: 64),
      child: Column(
        children: [
          SizedBox(
            width: 64,
            height: 20,
            child: ColorFiltered(
              colorFilter: ColorFilter.mode(
                Theme.of(context).primaryColor.withValues(alpha: 0.6),
                BlendMode.srcIn,
              ),
              child: Image.asset(
                'assets/images/lace.webp',
                fit: BoxFit.contain,
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            '— fin —',
            style: TextStyle(
              fontFamily: 'PlayfairDisplay',
              fontSize: 11,
              letterSpacing: 11 * 0.15,
              color: AppColors.greyDark,
            ),
          ),
        ],
      ),
    );
  }
}
