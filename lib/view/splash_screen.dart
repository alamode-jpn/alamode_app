import 'package:flutter/material.dart';
import 'package:alamode_app/main.dart';
import 'package:alamode_app/widgets/lace_band.dart';

/// 初回起動時にのみ表示するアプリ説明画面。SharedPreferencesの
/// `onboarding_seen`フラグで一度表示したら以後は出さない(main.dartの
/// `_AppEntryGate`が判定し、2回目以降はこの画面自体を素通りする)。
/// デスクトップ等の広い画面でも全幅に間延びしないよう、他の画面と同じ
/// 760pxのカラムに収める。
class SplashOnboardingScreen extends StatelessWidget {
  final VoidCallback onStart;

  const SplashOnboardingScreen({super.key, required this.onStart});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: themeNotifier,
      builder: (context, themeIndex, _) {
        final key = appThemes[themeIndex]['key'] as String;
        final primaryColor = Theme.of(context).primaryColor;
        return Scaffold(
          backgroundColor: AppColors.warmWhite,
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                // 上部余白は画面高さの12%以内に収める(あまり背が高い画面で
                // 間延びして見えないよう、上限48pxでクランプする)。
                final topGap = (constraints.maxHeight * 0.12).clamp(0.0, 48.0);
                return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: constraints.maxHeight),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 32),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(height: topGap),
                              Image.asset('assets/images/logo/$key.webp', height: 56),
                              const SizedBox(height: 24),
                              const LaceBand(height: 32),
                              const SizedBox(height: 24),
                              const Text(
                                'お菓子を贈ったり、貰ったりした記録を\n気軽につけられるアプリです。',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 15,
                                  height: 1.6,
                                  color: AppColors.blackLight,
                                ),
                              ),
                              const SizedBox(height: 28),
                              _buildFeatureRow(
                                Icons.search_rounded,
                                primaryColor,
                                'Search',
                                'お菓子を探す',
                              ),
                              const SizedBox(height: 24),
                              _buildFeatureRow(
                                Icons.edit_rounded,
                                primaryColor,
                                'Memo',
                                '贈った・貰った記録をつける',
                              ),
                              const SizedBox(height: 24),
                              _buildFeatureRow(
                                Icons.favorite_rounded,
                                primaryColor,
                                'Fav',
                                '気になるお菓子をお気に入り登録',
                              ),
                              const SizedBox(height: 32),
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 320),
                                child: SizedBox(
                                  width: double.infinity,
                                  height: 52,
                                  child: ElevatedButton(
                                    onPressed: onStart,
                                    child: const Text(
                                      'はじめる',
                                      style: TextStyle(fontSize: 16),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 24),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildFeatureRow(
      IconData icon, Color primaryColor, String title, String description) {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: primaryColor.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: primaryColor, size: 22),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: primaryColor,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.blackLight,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
