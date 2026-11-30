import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart'
    show FlutterErrorDetails, PlatformDispatcher;
import 'package:logging/logging.dart';
import 'package:alamode_app/view/home.dart';
import 'package:alamode_app/view/favorite.dart';
import 'package:alamode_app/view/memo.dart';
import 'package:alamode_app/view/user.dart';
import 'package:alamode_app/view/auth.dart';
import 'package:alamode_app/widgets/header.dart';
import 'package:alamode_app/services/auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

// テーマ定義
const List<Map<String, dynamic>> appThemes = [
  {'key': 'blue', 'name': '花束に添えて', 'color': Color(0xFF1C6ECD)},
  {'key': 'pink', 'name': '愛と知る', 'color': Color(0xFFE8629A)},
  {'key': 'gold', 'name': 'オン・ユア・サイド', 'color': Color(0xFFcfb346)},
  {'key': 'green', 'name': '季節の待ち合わせ', 'color': Color(0xFFc9d406)},
];

final ValueNotifier<int> themeNotifier = ValueNotifier<int>(0);
final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();
final navigatorKey = GlobalKey<NavigatorState>();
final appLogger = Logger('App');

class AppColors {
  static const Color primaryColor = Color(0xFF1C6ECD);
  static const Color blackDark = Color(0xFF1A1A1A);
  static const Color blackLight =
      Color(0xFF666666); // 白/淡色背景でWCAG AA(4.5:1)を満たす濃さ
  static const Color greyDark = Color(0xFFCCCCCC);
  static const Color greyMedium = Color(0xFFE6E6E6);
  static const Color greyLight = Color(0xFFF5F5F5);
  static const Color errorColor = Color(0xFFB9727C);
  static const Color favoriteColor = Color(0xFFB9727C);
  static const Color starColor = Colors.amber;
  static const Color inputBorderColor = Color(0xFFB8B8B8);
  static const Color inputFocusColor = primaryColor;
  static const Color dialogBackground = Color(0xFFFAFAFA);
  static const Color cardBackground = Colors.white;
  static const Color shadowColor = Color(0x1A000000);
  static const Color warmWhite = Colors.white; // 背景付きロゴ等と馴染むよう真っ白に統一
}

/// 本アプリは配布形態がWebサイトのみのため、PC等の横幅が広いブラウザで
/// 開かれることがある。画面全体に横幅の上限を設けず各画面・各ダイアログが
/// 個別にウィンドウ幅いっぱいまで間延びしてしまっていたのを、ここ一箇所で
/// スマホアプリ的な最大幅に収めて中央寄せすることで解消する
/// （MaterialAppのbuilderでNavigator全体を包むため、ダイアログや
/// プッシュ遷移した画面にも等しく適用される）。
class ResponsiveAppShell extends StatelessWidget {
  final Widget child;
  static const double maxContentWidth = 480;

  const ResponsiveAppShell({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.greyLight,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: maxContentWidth),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.warmWhite,
              boxShadow: [
                BoxShadow(
                  color: AppColors.shadowColor,
                  blurRadius: 16,
                ),
              ],
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // logging パッケージはRoot Loggerにリスナーを設定しない限りどこにも出力されない。
  // これが未設定だったため、アプリ各所のpresentLogger.warning()等が今まで
  // コンソールにすら出ておらず、開発者が実行時エラーに全く気づけない状態だった。
  Logger.root.level = Level.WARNING;
  Logger.root.onRecord.listen((record) {
    // ignore: avoid_print
    print('[${record.level.name}] ${record.loggerName}: ${record.message}'
        '${record.error != null ? '\n${record.error}' : ''}');
  });

  // Flutterフレームワーク内（widgetのbuild等）で起きた捕捉されない例外をログに残す。
  // 現状は外部のクラッシュ収集サービス(Sentry等)を導入していないため、最低限
  // ブラウザのコンソールから追えるようにする（本番運用開始後に導入する場合は
  // ここでサービスへの送信も追加すればよい）。
  FlutterError.onError = (FlutterErrorDetails details) {
    appLogger.severe(
        'Uncaught Flutter error', details.exception, details.stack);
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    appLogger.severe('Uncaught platform error', error, stack);
    return true;
  };

  final corinthia = FontLoader('Corinthia')
    ..addFont(rootBundle.load('assets/fonts/Corinthia/Corinthia-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Corinthia/Corinthia-Bold.ttf'));
  await corinthia.load();

  final pinyon = FontLoader('PinyonScript')
    ..addFont(
        rootBundle.load('assets/fonts/Pinyon_Script/PinyonScript-Regular.ttf'));
  await pinyon.load();

  final prefs = await SharedPreferences.getInstance();
  final savedKey = prefs.getString('theme_key') ?? 'blue';
  themeNotifier.value =
      appThemes.indexWhere((t) => t['key'] == savedKey).clamp(0, 3);

  await Supabase.initialize(
    url: 'https://bdmtimgiqtcximckagle.supabase.co',
    anonKey:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImJkbXRpbWdpcXRjeGltY2thZ2xlIiwicm9sZSI6ImFub24iLCJpYXQiOjE3Njk5NTkwNDAsImV4cCI6MjA4NTUzNTA0MH0.rolHffP2nRWabyhuJxN4Vsx7uuxaYRpaDXpcpGQ0xUw',
  );

  // メール確認リンク・マジックリンクのクリックでセッションが確立した場合など、
  // signIn()/signUp()を経由しないログイン検知にも対応するグローバルリスナー。
  // userレコード作成・データ移行はhandleSignedIn()内で冪等に処理される。
  AuthService.instance.authStateChanges.listen((data) {
    if (data.session == null) return;
    if (data.event == AuthChangeEvent.signedIn) {
      AuthService.instance.handleSignedIn();
      scaffoldMessengerKey.currentState?.showSnackBar(
        const SnackBar(content: Text('ログインが完了しました')),
      );
      _maybeShowPhotoPublishNoticeDialog();
    } else if (data.event == AuthChangeEvent.initialSession) {
      AuthService.instance.handleSignedIn();
    }
  });

  runApp(MyApp());
}

final supabase = Supabase.instance.client;

/// 初回ログイン後に一度だけ、投稿写真が他ユーザーにも公開されうる旨を
/// 改めてポップアップで案内する（ログイン画面の注意書きだけでは見落とす
/// 可能性があるため、二重に案内する）。
bool _photoNoticeInFlight = false;

Future<void> _maybeShowPhotoPublishNoticeDialog() async {
  final uid = AuthService.instance.userId;
  if (uid == null || _photoNoticeInFlight) return;
  _photoNoticeInFlight = true;
  try {
    await _showPhotoPublishNoticeDialogIfNeeded(uid);
  } finally {
    _photoNoticeInFlight = false;
  }
}

Future<void> _showPhotoPublishNoticeDialogIfNeeded(String uid) async {
  final prefs = await SharedPreferences.getInstance();
  final key = 'photo_publish_notice_seen_$uid';
  if (prefs.getBool(key) ?? false) return;
  await prefs.setBool(key, true);

  // ログイン画面のNavigator.popが先に終わるのを待ってから表示する
  // （でないとpop()がこのダイアログ自体を閉じてしまう）。
  await Future.delayed(const Duration(milliseconds: 500));
  final context = navigatorKey.currentContext;
  if (context == null) return;
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('写真の公開について'),
      content: const Text(
        'ログイン中にMemoへ投稿した写真は、その商品ページで他のユーザーにも'
        'おすすめとして表示されます。\n\n'
        '投稿ごとに公開・非公開を切り替えられます（Memoの登録・編集画面）。',
        style: TextStyle(height: 1.6),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('わかりました'),
        ),
      ],
    ),
  );
}

class MyApp extends StatelessWidget {
  MyApp({super.key});

  final ThemeData appTheme = ThemeData(
    scaffoldBackgroundColor: AppColors.warmWhite,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      iconTheme: IconThemeData(color: AppColors.blackDark),
      titleTextStyle: TextStyle(
        fontFamily: 'NotoSerifJP',
        color: AppColors.blackDark,
        fontSize: 17,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.5,
      ),
    ),
    textTheme: const TextTheme(
      bodyLarge: TextStyle(
        fontFamily: 'NotoSerifJP',
        color: AppColors.blackDark,
      ),
      bodyMedium: TextStyle(
        fontFamily: 'NotoSerifJP',
        color: AppColors.blackDark,
      ),
      titleLarge: TextStyle(
        fontFamily: 'PlayfairDisplay',
        color: AppColors.blackDark,
        fontWeight: FontWeight.w500,
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 2,
      shadowColor: AppColors.shadowColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: AppColors.primaryColor,
      foregroundColor: Colors.white,
      elevation: 2,
    ),
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primaryColor,
      primary: AppColors.primaryColor,
      error: AppColors.errorColor,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.primaryColor,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.blackDark,
      contentTextStyle: const TextStyle(
        fontFamily: 'NotoSerifJP',
        color: Colors.white,
        fontSize: 14,
      ),
      actionTextColor: AppColors.primaryColor.withValues(alpha: 0.85),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    ),
    fontFamily: 'NotoSerifJP',
  );

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: themeNotifier,
      builder: (context, themeIndex, _) {
        final primaryColor = appThemes[themeIndex]['color'] as Color;
        return MaterialApp(
          title: 'ア・ラ・モード a la mode',
          navigatorKey: navigatorKey,
          scaffoldMessengerKey: scaffoldMessengerKey,
          builder: (context, child) => Overlay(
            initialEntries: [
              OverlayEntry(
                builder: (context) => SelectionArea(
                  child: ResponsiveAppShell(
                    child: child ?? const SizedBox.shrink(),
                  ),
                ),
              ),
            ],
          ),
          theme: appTheme.copyWith(
            primaryColor: primaryColor,
            colorScheme: ColorScheme.fromSeed(
              seedColor: primaryColor,
              primary: primaryColor,
              error: AppColors.errorColor,
              brightness: Brightness.light,
            ),
            elevatedButtonTheme: ElevatedButtonThemeData(
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
            ),
            progressIndicatorTheme:
                ProgressIndicatorThemeData(color: primaryColor),
            floatingActionButtonTheme: FloatingActionButtonThemeData(
              backgroundColor: primaryColor,
              foregroundColor: Colors.white,
              elevation: 2,
            ),
          ),
          home: MainApp(),
        );
      },
    );
  }
}

Widget buildStarRating(BuildContext context, num rating, {double size = 20}) {
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: List.generate(5, (index) {
      return Icon(
        Icons.star_rounded,
        size: size,
        color: index < rating
            ? AppColors.starColor
            : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.1),
      );
    }),
  );
}

class AdUtils {
  // Google AdSenseの審査通過後にtrueにする（現状は広告枠自体を非表示にしている）。
  static const bool adsEnabled = false;

  static int calculateListItemCount(int itemCount) {
    if (itemCount <= 3) return itemCount;
    return itemCount + ((itemCount - 1) ~/ 3);
  }

  static bool shouldShowAdAt(int index) {
    return index > 0 && (index + 1) % 4 == 0;
  }

  static int getActualItemIndex(int listIndex) {
    final adCount = (listIndex) ~/ 4;
    return listIndex - adCount;
  }

  static Widget buildAdBanner() {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
      height: 80,
      decoration: BoxDecoration(
        color: AppColors.greyMedium.withValues(alpha: 0.8),
        border: Border.all(color: AppColors.greyMedium, width: 1),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: AppColors.greyMedium.withValues(alpha: 0.8),
            spreadRadius: 0,
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Stack(
        children: [
          Container(
            width: double.infinity,
            height: double.infinity,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.greyLight, AppColors.greyMedium],
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Center(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.ads_click, color: AppColors.blackLight, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'スポンサード',
                    style: TextStyle(
                      color: AppColors.blackLight,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            top: 6,
            right: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.greyDark,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                '広告',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class MainApp extends StatefulWidget {
  final PresentManagementService presentService = PresentManagementService();
  MainApp({super.key});

  @override
  _MainAppState createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> {
  int _selectedIndex = 2;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _checkFirstLaunchPrompt());
  }

  Future<void> _checkFirstLaunchPrompt() async {
    if (AuthService.instance.isLoggedIn) return;
    final prefs = await SharedPreferences.getInstance();
    final dismissed = prefs.getBool('login_popup_dismissed') ?? false;
    final firstDone = prefs.getBool('first_launch_done') ?? false;
    if (!dismissed && !firstDone && mounted) {
      await prefs.setBool('first_launch_done', true);
      if (!mounted) return;
      final result = await showDialog<String>(
        context: context,
        barrierDismissible: true,
        builder: (_) => const LoginPromptDialog(),
      );
      if (result == 'login' && mounted) {
        await Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const LoginScreen()));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const Header(),
      body: _getSelectedScreen(_selectedIndex),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border(
            top: BorderSide(
                color: AppColors.greyMedium.withValues(alpha: 0.6), width: 0.5),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(0, 5, 0, 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _buildFooterIconWithText(Icons.search_rounded, "Search", 0),
            _buildFooterIconWithText(Icons.favorite_rounded, "Fav", 1),
            _buildFooterIconWithText(Icons.edit_rounded, "Memo", 2),
            _buildFooterIconWithText(Icons.settings_rounded, "Setting", 3),
          ],
        ),
      ),
    );
  }

  Widget _buildFooterIconWithText(IconData icon, String label, int index) {
    final isSelected = _selectedIndex == index;
    final primary = Theme.of(context).primaryColor;
    return GestureDetector(
      onTap: () => setState(() => _selectedIndex = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        decoration: BoxDecoration(
          color:
              isSelected ? primary.withValues(alpha: 0.06) : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 25,
              color: isSelected
                  ? primary
                  : AppColors.blackLight.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 0),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'PinyonScript',
                fontSize: 22,
                color: isSelected
                    ? primary
                    : AppColors.blackLight.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _getSelectedScreen(int index) {
    switch (index) {
      case 0:
        return const HomeScreen();
      case 1:
        return const FavoriteScreen();
      case 2:
        return PresentList(
          presentService: widget.presentService,
        );
      case 3:
        return const UserScreen();
      default:
        return Container();
    }
  }
}
