part of 'app_controller.dart';

extension QuickReplyManagement on AppController {
  QuickReplyConfig get quickReplyConfig => _snapshot.data.settings.quickReplies;

  Future<void> _saveQuickReplies(QuickReplyConfig config) async {
    _commit(
      _snapshot.data.copyWith(
        settings: _snapshot.data.settings.copyWith(quickReplies: config),
      ),
    );
    await flush();
  }

  Future<List<QuickReplySet>> importQuickReplySets(String raw) async {
    final decoded = QuickReplyCodec.decodeSets(raw);
    final existing = quickReplyConfig.sets;
    final names = existing.map((set) => set.name.toLowerCase()).toSet();
    final imported = <QuickReplySet>[];
    for (final set in decoded) {
      final name = _uniqueQuickReplyName(set.name, names);
      names.add(name.toLowerCase());
      imported.add(set.copyWith(name: name));
    }
    final sets = [...existing, ...imported];
    await _saveQuickReplies(
      QuickReplyConfig(
        activeSetId: quickReplyConfig.activeSetId.isEmpty
            ? imported.first.id
            : quickReplyConfig.activeSetId,
        sets: sets,
      ),
    );
    return imported;
  }

  String exportQuickReplySet(String setId) {
    final set = quickReplyConfig.sets
        .where((item) => item.id == setId)
        .firstOrNull;
    if (set == null) throw StateError('快速回复集合不存在。');
    return QuickReplyCodec.encodeSet(set);
  }

  Future<QuickReplySet> createQuickReplySet(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('集合名称不能为空。');
    if (trimmed.length > 80) throw ArgumentError('集合名称不能超过 80 个字符。');
    final names = quickReplyConfig.sets
        .map((set) => set.name.toLowerCase())
        .toSet();
    final set = QuickReplySet(
      id: 'qrs_${_uuid.v4()}',
      name: _uniqueQuickReplyName(trimmed, names),
    );
    await _saveQuickReplies(
      QuickReplyConfig(
        activeSetId: quickReplyConfig.activeSetId.isEmpty
            ? set.id
            : quickReplyConfig.activeSetId,
        sets: [...quickReplyConfig.sets, set],
      ),
    );
    return set;
  }

  Future<void> saveQuickReplySet(QuickReplySet set) async {
    final name = set.name.trim();
    if (name.isEmpty) throw ArgumentError('集合名称不能为空。');
    if (name.length > 80) throw ArgumentError('集合名称不能超过 80 个字符。');
    if (set.items.length > 200) throw ArgumentError('每个集合最多 200 条快捷回复。');
    for (final item in set.items) {
      if (item.label.trim().isEmpty) throw ArgumentError('快捷回复名称不能为空。');
      if (item.message.trim().isEmpty) throw ArgumentError('快捷回复内容不能为空。');
      if (item.label.length > 120) throw ArgumentError('快捷回复名称过长。');
      if (item.title.length > 240) throw ArgumentError('快捷回复说明过长。');
      if (item.message.length > 20000) throw ArgumentError('快捷回复内容过长。');
    }
    final duplicate = quickReplyConfig.sets.any(
      (item) =>
          item.id != set.id && item.name.toLowerCase() == name.toLowerCase(),
    );
    if (duplicate) throw ArgumentError('已有同名快速回复集合。');
    final ordered = [...set.items]..sort((a, b) => a.order.compareTo(b.order));
    final normalized = set.copyWith(
      name: name,
      items: [
        for (var index = 0; index < ordered.length; index++)
          ordered[index].copyWith(order: index),
      ],
    );
    final sets = [...quickReplyConfig.sets];
    final index = sets.indexWhere((item) => item.id == normalized.id);
    if (index < 0) {
      sets.add(normalized);
    } else {
      sets[index] = normalized;
    }
    await _saveQuickReplies(
      QuickReplyConfig(
        activeSetId: quickReplyConfig.activeSetId.isEmpty
            ? normalized.id
            : quickReplyConfig.activeSetId,
        sets: sets,
      ),
    );
  }

  Future<void> deleteQuickReplySet(String setId) async {
    final sets = quickReplyConfig.sets.where((set) => set.id != setId).toList();
    await _saveQuickReplies(
      QuickReplyConfig(
        activeSetId: quickReplyConfig.activeSetId == setId
            ? (sets.firstOrNull?.id ?? '')
            : quickReplyConfig.activeSetId,
        sets: sets,
      ),
    );
  }

  void selectQuickReplySet(String setId) {
    if (!quickReplyConfig.sets.any((set) => set.id == setId)) return;
    _commit(
      _snapshot.data.copyWith(
        settings: _snapshot.data.settings.copyWith(
          quickReplies: quickReplyConfig.copyWith(activeSetId: setId),
        ),
      ),
    );
  }

  /// Expands bounded chat macros and the two identity macros used by ST Quick
  /// Replies. Variable mutations remain scoped to this conversation.
  String expandQuickReplyTemplate(String threadId, String template) {
    final data = _snapshot.data;
    final thread = data.threads
        .where((item) => item.id == threadId)
        .firstOrNull;
    if (thread == null) return template;
    final relationship = data.relationshipForThread(thread);
    final character = relationship == null
        ? null
        : data.characterForRelationship(relationship);
    final persona = relationship?.personaId.isNotEmpty == true
        ? data.personaById(relationship!.personaId)
        : data.personaById(data.settings.currentPersonaId);
    final result = MacroEngine.expand(template, thread.variables);
    var text = result.text
        .replaceAll('{{char}}', character?.name ?? thread.title)
        .replaceAll('{{CHAR}}', character?.name ?? thread.title)
        .replaceAll('{{user}}', persona?.name ?? data.owner.displayName)
        .replaceAll('{{USER}}', persona?.name ?? data.owner.displayName);
    if (result.changed) {
      _commit(
        data.copyWith(
          threads: [
            for (final item in data.threads)
              item.id == threadId
                  ? item.copyWith(variables: result.variables)
                  : item,
          ],
        ),
      );
    }
    return text;
  }

  String _uniqueQuickReplyName(String base, Set<String> existingNames) {
    final trimmed = base.trim().isEmpty ? '快速回复' : base.trim();
    if (!existingNames.contains(trimmed.toLowerCase())) return trimmed;
    for (var index = 2; index < 1000; index++) {
      final candidate = '$trimmed ($index)';
      if (!existingNames.contains(candidate.toLowerCase())) return candidate;
    }
    return '$trimmed (${_uuid.v4().substring(0, 6)})';
  }
}
