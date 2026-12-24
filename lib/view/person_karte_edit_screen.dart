import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:alamode_app/main.dart';
import 'package:alamode_app/services/person_service.dart';
import 'package:alamode_app/widgets/responsive_width.dart';

/// 相手カルテで使う好み・苦手タグの共通候補
/// (Search/Memoのカテゴリーに、個包装が喜ばれる等の属性タグを加えたもの)。
const List<String> kKarteTagOptions = [
  'クッキー',
  'ショコラ',
  '和菓子',
  '焼き菓子',
  'ゼリー・プリン',
  'その他',
  '個包装が喜ばれる',
  '甘さ控えめが好き',
];

const List<String> kRelationshipOptions = ['家族', '友人', '職場', '目上', 'その他'];

/// 相手カルテの編集画面。関係性・好み・苦手・アレルギー・お酒可否・予算帯を
/// 編集する。保存は明示ボタンのみで行い、未保存のまま閉じようとした場合は
/// 確認ダイアログを出す(登録フォームと同様の方針)。
class PersonKarteEditScreen extends StatefulWidget {
  final String whoId;
  final String whoName;
  final Map<String, dynamic> initialPerson;

  const PersonKarteEditScreen({
    super.key,
    required this.whoId,
    required this.whoName,
    required this.initialPerson,
  });

  @override
  State<PersonKarteEditScreen> createState() => _PersonKarteEditScreenState();
}

class _PersonKarteEditScreenState extends State<PersonKarteEditScreen> {
  late String? _relationship;
  late TextEditingController _relationshipOtherController;
  late Set<String> _preferenceTags;
  late TextEditingController _preferenceNoteController;
  late Set<String> _dislikeTags;
  late TextEditingController _dislikeNoteController;
  late bool _allergyNone;
  late TextEditingController _allergyController;
  late String _alcoholOk;
  late TextEditingController _budgetMinController;
  late TextEditingController _budgetMaxController;

  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.initialPerson;
    final rel = p['who_relationship'] as String?;
    _relationship = (rel != null && kRelationshipOptions.contains(rel))
        ? rel
        : (rel != null && rel.isNotEmpty ? 'その他' : null);
    _relationshipOtherController = TextEditingController(
        text: _relationship == 'その他' ? rel : '');
    _preferenceTags = {
      ...((p['who_preference_tags'] as List?)?.cast<String>() ?? const [])
    };
    _preferenceNoteController =
        TextEditingController(text: p['who_preference_note'] as String? ?? '');
    _dislikeTags = {
      ...((p['who_dislike_tags'] as List?)?.cast<String>() ?? const [])
    };
    _dislikeNoteController =
        TextEditingController(text: p['who_dislike_note'] as String? ?? '');
    final allergy = p['who_allergy'] as String?;
    _allergyNone = allergy == '';
    _allergyController =
        TextEditingController(text: (allergy != null && allergy.isNotEmpty) ? allergy : '');
    _alcoholOk = p['who_alcohol_ok'] as String? ?? 'unknown';
    _budgetMinController =
        TextEditingController(text: (p['who_budget_min'] as num?)?.toString() ?? '');
    _budgetMaxController =
        TextEditingController(text: (p['who_budget_max'] as num?)?.toString() ?? '');
  }

  @override
  void dispose() {
    _relationshipOtherController.dispose();
    _preferenceNoteController.dispose();
    _dislikeNoteController.dispose();
    _allergyController.dispose();
    _budgetMinController.dispose();
    _budgetMaxController.dispose();
    super.dispose();
  }

  String _snapshot() {
    return [
      _relationship == 'その他' ? _relationshipOtherController.text : _relationship,
      (_preferenceTags.toList()..sort()).join(','),
      _preferenceNoteController.text,
      (_dislikeTags.toList()..sort()).join(','),
      _dislikeNoteController.text,
      _allergyNone ? '(なし)' : _allergyController.text,
      _alcoholOk,
      _budgetMinController.text,
      _budgetMaxController.text,
    ].join('|');
  }

  late final String _initialSnapshot = _snapshot();
  bool get _isDirty => _snapshot() != _initialSnapshot;

  Future<void> _attemptClose() async {
    if (!_isDirty) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('保存せずに閉じますか？'),
        content: const Text('入力した内容はまだ保存されていません。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('入力を続ける'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.errorColor),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('保存せず閉じる'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) Navigator.of(context).pop();
  }

  Future<void> _save() async {
    setState(() => _isSaving = true);
    try {
      final relationship = _relationship == 'その他'
          ? _relationshipOtherController.text.trim()
          : _relationship;
      await PersonService.instance.updateKarte(
        widget.whoId,
        relationship: (relationship == null || relationship.isEmpty) ? null : relationship,
        preferenceTags: _preferenceTags.toList(),
        preferenceNote: _preferenceNoteController.text.trim().isEmpty
            ? null
            : _preferenceNoteController.text.trim(),
        dislikeTags: _dislikeTags.toList(),
        dislikeNote: _dislikeNoteController.text.trim().isEmpty
            ? null
            : _dislikeNoteController.text.trim(),
        allergy: _allergyNone
            ? ''
            : (_allergyController.text.trim().isEmpty
                ? null
                : _allergyController.text.trim()),
        alcoholOk: _alcoholOk,
        budgetMin: int.tryParse(_budgetMinController.text),
        budgetMax: int.tryParse(_budgetMaxController.text),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.error(context, '保存に失敗しました: $e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Widget _buildSectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: AppColors.blackLight,
        ),
      ),
    );
  }

  Widget _buildTagWrap(Set<String> selected, void Function(String) onToggle) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: kKarteTagOptions.map((tag) {
        final isSelected = selected.contains(tag);
        final primary = Theme.of(context).primaryColor;
        return GestureDetector(
          onTap: () => onToggle(tag),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: isSelected ? Colors.white : AppColors.greyLight,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isSelected ? primary : AppColors.greyLight,
              ),
            ),
            child: Text(
              tag,
              style: TextStyle(
                fontSize: 13,
                color: isSelected ? primary : AppColors.blackLight,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _attemptClose();
      },
      child: Scaffold(
        appBar: AppBar(
          leadingWidth: responsiveLeadingWidth(context),
          titleSpacing: 16,
          leading: Padding(
            padding: EdgeInsets.only(left: responsiveSidePadding(context)),
            child: const BackButton(),
          ),
          title: Text('${widget.whoName}さんのカルテ'),
        ),
        body: ResponsiveWidthBox(
          child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionLabel('関係性'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: kRelationshipOptions.map((rel) {
                  final isSelected = _relationship == rel;
                  final primary = Theme.of(context).primaryColor;
                  return GestureDetector(
                    onTap: () => setState(() => _relationship = isSelected ? null : rel),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: isSelected ? Colors.white : AppColors.greyLight,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: isSelected ? primary : AppColors.greyLight),
                      ),
                      child: Text(
                        rel,
                        style: TextStyle(
                          fontSize: 13,
                          color: isSelected ? primary : AppColors.blackLight,
                          fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              if (_relationship == 'その他') ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _relationshipOtherController,
                  maxLength: 20,
                  decoration: const InputDecoration(
                    hintText: '関係性を入力',
                    isDense: true,
                  ),
                ),
              ],
              const SizedBox(height: 24),
              _buildSectionLabel('好み'),
              _buildTagWrap(_preferenceTags, (tag) {
                setState(() {
                  if (!_preferenceTags.remove(tag)) _preferenceTags.add(tag);
                });
              }),
              const SizedBox(height: 8),
              TextField(
                controller: _preferenceNoteController,
                maxLength: 200,
                maxLines: 2,
                decoration: const InputDecoration(hintText: '自由記述(任意)'),
              ),
              const SizedBox(height: 24),
              _buildSectionLabel('苦手'),
              _buildTagWrap(_dislikeTags, (tag) {
                setState(() {
                  if (!_dislikeTags.remove(tag)) _dislikeTags.add(tag);
                });
              }),
              const SizedBox(height: 8),
              TextField(
                controller: _dislikeNoteController,
                maxLength: 200,
                maxLines: 2,
                decoration: const InputDecoration(hintText: '自由記述(任意)'),
              ),
              const SizedBox(height: 24),
              _buildSectionLabel('アレルギー'),
              Row(
                children: [
                  Checkbox(
                    value: _allergyNone,
                    onChanged: (v) => setState(() => _allergyNone = v ?? false),
                  ),
                  const Text('アレルギーなし'),
                ],
              ),
              if (!_allergyNone)
                TextField(
                  controller: _allergyController,
                  maxLength: 100,
                  decoration: const InputDecoration(hintText: '例: 乳製品、卵、小麦 など'),
                ),
              const SizedBox(height: 24),
              _buildSectionLabel('お酒'),
              Row(
                children: [
                  ChoiceChip(
                    label: const Text('可'),
                    selected: _alcoholOk == 'yes',
                    onSelected: (_) => setState(() => _alcoholOk = 'yes'),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('不可'),
                    selected: _alcoholOk == 'no',
                    onSelected: (_) => setState(() => _alcoholOk = 'no'),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('未確認'),
                    selected: _alcoholOk == 'unknown',
                    onSelected: (_) => setState(() => _alcoholOk = 'unknown'),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              _buildSectionLabel('予算帯(よく贈る金額の目安・任意)'),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _budgetMinController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(hintText: '下限(円)'),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Text('〜'),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _budgetMaxController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(hintText: '上限(円)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _save,
                  style: ElevatedButton.styleFrom(
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: _isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('保存'),
                ),
              ),
            ],
          ),
          ),
        ),
      ),
    );
  }
}
