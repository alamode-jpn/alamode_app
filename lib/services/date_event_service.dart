import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:alamode_app/services/person_service.dart';
import 'package:alamode_app/view/memo.dart';

/// ヘッダー下のお知らせ一行(近い日付のイベント)1件分。
class DateEvent {
  final DateTime date;
  final String label;
  final bool isPersonal;
  final VoidCallback onTap;

  const DateEvent({
    required this.date,
    required this.label,
    required this.isPersonal,
    required this.onTap,
  });
}

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

/// 固定日(月日)の次回の発生日を返す。今日より前なら来年にする。
DateTime _nextFixedDate(DateTime today, int month, int day) {
  var d = DateTime(today.year, month, day);
  if (d.isBefore(today)) d = DateTime(today.year + 1, month, day);
  return d;
}

/// 「X月の第N曜日」の次回の発生日を返す(weekdayはDateTime.weekday準拠、
/// 月曜=1〜日曜=7)。今日より前なら来年にする。
DateTime _nextNthWeekday(DateTime today, int month, int weekday, int n) {
  DateTime compute(int year) {
    var d = DateTime(year, month, 1);
    final offset = (weekday - d.weekday + 7) % 7;
    return d.add(Duration(days: offset + 7 * (n - 1)));
  }

  var d = compute(today.year);
  if (d.isBefore(today)) d = compute(today.year + 1);
  return d;
}

const _weekdayKanji = ['月', '火', '水', '木', '金', '土', '日'];

String _formatLabel(DateTime date, String name) {
  final weekday = _weekdayKanji[date.weekday - 1];
  return '${date.month}/${date.day}($weekday)は$name';
}

/// 季節の節目(固定イベント)。ログイン有無によらず常に表示できる。
List<DateEvent> _seasonalEvents(DateTime today, VoidCallback onOpenSearch) {
  final entries = <(DateTime Function(DateTime), String)>[
    ((t) => _nextFixedDate(t, 2, 14), 'バレンタイン'),
    ((t) => _nextFixedDate(t, 3, 14), 'ホワイトデー'),
    ((t) => _nextNthWeekday(t, 5, DateTime.sunday, 2), '母の日'),
    ((t) => _nextNthWeekday(t, 6, DateTime.sunday, 3), '父の日'),
    ((t) => _nextFixedDate(t, 7, 15), 'お中元の目安'),
    ((t) => _nextNthWeekday(t, 9, DateTime.monday, 3), '敬老の日'),
    ((t) => _nextFixedDate(t, 10, 31), 'ハロウィン'),
    ((t) => _nextFixedDate(t, 12, 15), 'お歳暮の目安'),
    ((t) => _nextFixedDate(t, 12, 25), 'クリスマス'),
    ((t) => _nextFixedDate(t, 12, 31), '年末のご挨拶の目安'),
  ];
  return entries.map((e) {
    final date = e.$1(today);
    return DateEvent(
      date: date,
      label: _formatLabel(date, e.$2),
      isPersonal: false,
      onTap: onOpenSearch,
    );
  }).toList();
}

/// 相手カルテの誕生日・記念日、お返しの目安日、賞味期限の見守りなど、
/// ユーザーの記録・カルテ由来の個人的なイベント。
Future<List<DateEvent>> _personalEvents(
  PresentManagementService presentService, {
  required void Function(String whoId, String whoName) onOpenPerson,
  required void Function(Map<String, dynamic> present) onOpenPresent,
}) async {
  final today = _today();
  final windowEnd = today.add(const Duration(days: 30));
  final events = <DateEvent>[];
  // 賞味期限のお知らせをオフにしている場合、一覧バナー・カード表示と
  // 同様にヘッダーの日付イベントにも賞味期限を出さないようにする
  // (オフにしたのに見え方が揃っていないという不統一を解消するため)。
  final expiryNotifEnabled =
      (await SharedPreferences.getInstance()).getBool('expiry_notification_enabled') ??
          false;

  try {
    final birthdays = await PersonService.instance.getUpcomingBirthdays(withinDays: 30);
    for (final b in birthdays) {
      final daysUntil = b['days_until'] as int;
      final date = today.add(Duration(days: daysUntil));
      final whoId = b['who_id'] as String;
      final whoName = b['who_name'] as String;
      events.add(DateEvent(
        date: date,
        label: _formatLabel(date, '$whoNameの誕生日'),
        isPersonal: true,
        onTap: () => onOpenPerson(whoId, whoName),
      ));
    }
  } catch (_) {}

  try {
    final presents = await presentService.getAllPresents();
    for (final p in presents) {
      if (p['present_type'] != 'received') continue;
      final whoName = p['present_who'] as String? ?? '';

      // お返しの目安日(貰ってから30日後を目安とする、お返し済みは除く)。
      if (p['present_return_done'] != true) {
        final dateStr = p['present_date'] as String?;
        final receivedDate = dateStr == null ? null : DateTime.tryParse(dateStr);
        if (receivedDate != null) {
          final deadline = DateTime(receivedDate.year, receivedDate.month, receivedDate.day)
              .add(const Duration(days: 30));
          if (!deadline.isBefore(today) && !deadline.isAfter(windowEnd) && whoName.isNotEmpty) {
            events.add(DateEvent(
              date: deadline,
              label: _formatLabel(deadline, '${whoName}へのお返しの目安'),
              isPersonal: true,
              onTap: () => onOpenPresent(p),
            ));
          }
        }
      }

      // 賞味期限の見守り(食べ終わった記録は除く)。
      if (expiryNotifEnabled && p['present_eaten'] != true) {
        final bestBeforeStr = p['present_best_before'] as String?;
        final bestBefore = bestBeforeStr == null ? null : DateTime.tryParse(bestBeforeStr);
        if (bestBefore != null) {
          final date = DateTime(bestBefore.year, bestBefore.month, bestBefore.day);
          if (!date.isBefore(today) && !date.isAfter(windowEnd)) {
            final name = p['present_name'] as String? ?? 'お菓子';
            events.add(DateEvent(
              date: date,
              label: _formatLabel(date, '$nameの賞味期限'),
              isPersonal: true,
              onTap: () => onOpenPresent(p),
            ));
          }
        }
      }
    }
  } catch (_) {}

  return events;
}

/// ヘッダー下のお知らせ一行に表示するイベントを、今日から30日以内・近い順
/// (同日なら個人的なイベントを先)に最大5件まで計算する。
Future<List<DateEvent>> computeUpcomingDateEvents({
  required PresentManagementService presentService,
  required VoidCallback onOpenSearch,
  required void Function(String whoId, String whoName) onOpenPerson,
  required void Function(Map<String, dynamic> present) onOpenPresent,
}) async {
  final today = _today();
  final windowEnd = today.add(const Duration(days: 30));

  final all = <DateEvent>[
    ..._seasonalEvents(today, onOpenSearch),
    ...await _personalEvents(
      presentService,
      onOpenPerson: onOpenPerson,
      onOpenPresent: onOpenPresent,
    ),
  ].where((e) => !e.date.isBefore(today) && !e.date.isAfter(windowEnd)).toList();

  all.sort((a, b) {
    final cmp = a.date.compareTo(b.date);
    if (cmp != 0) return cmp;
    if (a.isPersonal == b.isPersonal) return 0;
    return a.isPersonal ? -1 : 1;
  });

  return all.take(5).toList();
}
