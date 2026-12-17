import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:alamode_app/main.dart';
import 'package:alamode_app/view/memo.dart'
    show CommonWidgets, PresentManagementService;

class AuthService {
  static final AuthService instance = AuthService._();
  AuthService._();

  User? get currentUser => supabase.auth.currentUser;
  bool get isLoggedIn => currentUser != null;
  String? get userId => currentUser?.id;

  Stream<AuthState> get authStateChanges => supabase.auth.onAuthStateChange;

  Future<void> signIn(String email, String password) async {
    await supabase.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
    await handleSignedIn();
  }

  Future<void> signUp(String email, String password, String userName) async {
    await supabase.auth.signUp(
      email: email.trim(),
      password: password,
    );
    // メール確認が必須の場合、signUp直後はセッションが無く(session == null)、
    // auth.uid()がnullになるためuserテーブルへの書き込みはRLSで弾かれる。
    // その場合はここでは何もせず、メール内リンクをクリックした際に
    // main.dartのauthStateChangesリスナー経由でhandleSignedIn()が呼ばれる。
    await handleSignedIn();
  }

  /// ログイン済み状態を検知した際に必ず呼ぶ処理。
  /// signIn()/signUp()からの呼び出しに加え、メール確認リンクや
  /// マジックリンクのクリックでセッションが確立した場合(main.dartの
  /// authStateChangesリスナー)にも呼ばれる。すべて冪等。
  Future<void> handleSignedIn() async {
    final user = currentUser;
    if (user == null) return;
    await _ensureUserRecord(user.id, user.email ?? '');
    await migrateLocalData();
    await migrateFavorites();
  }

  Future<void> signOut() async {
    await supabase.auth.signOut();
  }

  Future<void> resetPassword(String email) async {
    await supabase.auth.resetPasswordForEmail(email.trim());
  }

  Future<void> _ensureUserRecord(String uid, String email) async {
    final existing = await supabase
        .from('user')
        .select('user_id')
        .eq('user_id', uid)
        .maybeSingle();
    if (existing == null) {
      await supabase.from('user').insert({
        'user_id': uid,
        'user_name': email,
        'user_createdate': DateTime.now().toIso8601String(),
        'user_update': DateTime.now().toIso8601String(),
      });
    }
  }

  Future<Map<String, dynamic>?> getUserProfile() async {
    final uid = userId;
    if (uid == null) return null;
    return await supabase
        .from('user')
        .select('user_name, user_birthday, user_gender')
        .eq('user_id', uid)
        .maybeSingle();
  }

  Future<String?> getUserName() async {
    final profile = await getUserProfile();
    return profile?['user_name'] as String?;
  }

  Future<String> getOrCreateWho(String uid, String name) async {
    final existing = await supabase
        .from('who')
        .select('who_id')
        .eq('user_id', uid)
        .eq('who_name', name)
        .maybeSingle();
    if (existing != null) return existing['who_id'] as String;

    final result = await supabase.from('who').insert({
      'user_id': uid,
      'who_name': name,
      'who_createdate': DateTime.now().toIso8601String(),
      'who_update': DateTime.now().toIso8601String(),
    }).select('who_id').single();
    return result['who_id'] as String;
  }

  Future<void> migrateLocalData() async {
    final uid = userId;
    if (uid == null) return;

    final prefs = await SharedPreferences.getInstance();

    // どのpresent_idまで移行済みかを記録し、未移行の項目だけを毎回移行する
    // （_migratePresentItemは毎回insertするだけで重複チェックをしないため、
    // 成功済みの項目まで再送すると重複登録になってしまう）。
    // 以前は「一度でも移行が完了したら以後は一切実行しない」という真偽値1つの
    // フラグで判定していたが、これだとログアウト→ゲストとして再度記録→再ログイン
    // を繰り返した場合に、2回目以降にゲストとして記録したデータが永久に
    // Supabaseへ移行されないままになる不具合があった。項目単位の移行済みID
    // 一覧だけで判定することで、ログイン・ログアウトを何度繰り返しても
    // その都度未移行分だけが正しく移行されるようにしている。
    // さらに、移行済みの項目はpresent_list（ゲスト用ローカル保存）からも
    // 取り除く。取り除かないと、移行済みの記録がいつまでもpresent_listに
    // 残り続け、再度ログアウトするたびに「移行済みのはずの記録」がゲスト
    // 一覧に再出現し、Supabase側とは別物として編集・削除できてしまう
    // （本人には同じ記録に見えるのに、実体は2つに分かれて食い違っていく）。
    final migratedIdsKey = 'migrated_present_ids_$uid';
    final migratedIds = (prefs.getStringList(migratedIdsKey) ?? []).toSet();
    final presentList = prefs.getStringList('present_list') ?? [];
    final remaining = <String>[];
    for (final item in presentList) {
      try {
        final data = Map<String, dynamic>.from(jsonDecode(item));
        final presentId = data['present_id'] as String?;
        if (presentId != null && migratedIds.contains(presentId)) {
          continue; // 移行済み。present_listからも取り除く。
        }
        await _migratePresentItem(uid, data);
        if (presentId != null) migratedIds.add(presentId);
      } catch (_) {
        // 失敗した項目は次回ログイン時に再試行できるようpresent_listに残す。
        remaining.add(item);
      }
    }
    await prefs.setStringList(migratedIdsKey, migratedIds.toList());
    await prefs.setStringList('present_list', remaining);
  }

  Future<void> _migratePresentItem(String uid, Map<String, dynamic> data) async {
    final whoName = data['present_who'] as String? ?? '';
    String? whoId;
    if (whoName.isNotEmpty) {
      whoId = await getOrCreateWho(uid, whoName);
    }

    final otherConditions = data['present_other_conditions'] as String? ?? '';
    final condStates = CommonWidgets.parseConditionString(otherConditions);
    String? condValue(String key) =>
        condStates[key] == 'unknown' ? null : condStates[key];

    // ゲスト時代は端末ローカル保存のキー文字列なので、ログインを機に
    // Supabase Storageへアップロードし直し、他ユーザーにも見える実URLにする。
    final presentService = PresentManagementService();
    Future<String?> migrateImage(String? key) =>
        key == null ? Future.value(null) : presentService.migrateLocalImageToStorage(key, uid);
    final imageUrl = await migrateImage(data['present_imageurl'] as String?);
    final imageUrl2 = await migrateImage(data['present_imageurl2'] as String?);
    final imageUrl3 = await migrateImage(data['present_imageurl3'] as String?);

    final useritemResult = await supabase.from('useritem').insert({
      'user_id': uid,
      'useritem_name': data['present_name'] ?? '',
      'useritem_brand': data['present_brand'] ?? '',
      'useritem_category': data['present_genre'] ?? '',
      'useritem_price': data['present_price'],
      'useritem_roomtemperature': condValue('常温'),
      'useritem_individualwrapping': condValue('個包装'),
      'useritem_online': condValue('オンライン購入'),
      'useritem_alcohol': condValue('洋酒'),
      'useritem_memo': data['present_memo'] ?? '',
      'useritem_URL': '',
      'useritem_image': imageUrl,
      'useritem_image2': imageUrl2,
      'useritem_image3': imageUrl3,
      'useritem_public': data['present_public'] ?? true,
      // ゲスト時代の記録はSearchの商品(item_id)に紐づいていないため、
      // 移行時点では常に非公開にする（公開は、ログイン後に商品との
      // 紐づけが確認されてから改めて選んでもらう）。
      'useritem_public_status': 'private',
      'useritem_createdate': data['present_createdate'] ?? DateTime.now().toIso8601String(),
      'useritem_update': DateTime.now().toIso8601String(),
    }).select('useritem_id').single();

    final useritemId = useritemResult['useritem_id'] as String;

    await supabase.from('event').insert({
      'user_id': uid,
      'useritem_id': useritemId,
      'event_how': data['present_type'] == 'received' ? 'treat' : 'present',
      'event_reaction_rating': data['present_reaction'] ?? 0,
      'event_taste_rating': 0,
      'event_memo': data['present_memo'] ?? '',
      'who_id': whoId,
      'event_date': data['present_date'] ?? DateTime.now().toIso8601String().substring(0, 10),
      'event_createdate': data['present_createdate'] ?? DateTime.now().toIso8601String(),
      'event_update': DateTime.now().toIso8601String(),
    });
  }

  Future<void> migrateFavorites() async {
    final uid = userId;
    if (uid == null) return;

    final prefs = await SharedPreferences.getInstance();

    // migrateLocalData()と同じ理由で、一度きりの真偽値フラグではなく項目単位の
    // 移行済みID一覧で判定する（ログアウト→ゲストとしてお気に入り追加→再ログイン
    // を繰り返しても、その都度未移行分だけが正しく移行されるように）。
    final migratedIdsKey = 'migrated_favorite_ids_$uid';
    final migratedIds = (prefs.getStringList(migratedIdsKey) ?? []).toSet();
    final localFavorites = prefs.getStringList('favorite') ?? [];
    for (final itemId in localFavorites) {
      if (migratedIds.contains(itemId)) continue;
      try {
        await supabase.from('favorite').upsert(
          {'user_id': uid, 'item_id': itemId},
          onConflict: 'user_id,item_id',
        );
        migratedIds.add(itemId);
      } catch (_) {
        // 失敗した項目はmigratedIdsに加えないため、次回ログイン時に再試行される。
      }
    }
    await prefs.setStringList(migratedIdsKey, migratedIds.toList());
  }
}
