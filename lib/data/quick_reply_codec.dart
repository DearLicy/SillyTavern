import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../domain/models.dart';

/// Imports and exports SillyTavern Quick Reply Set version 2 JSON.
///
/// The importer is deliberately additive and bounded. It also accepts the
/// legacy `quickReplySlots` shape, but never evaluates messages or commands.
class QuickReplyCodec {
  const QuickReplyCodec._();

  static const _maxSets = 50;
  static const _maxItems = 200;
  static const _maxName = 80;
  static const _maxLabel = 120;
  static const _maxTitle = 240;
  static const _maxMessage = 20000;
  static const _uuid = Uuid();
  static const _pretty = JsonEncoder.withIndent('  ');

  static List<QuickReplySet> decodeSets(String raw) {
    if (raw.trim().isEmpty) throw const FormatException('快速回复 JSON 不能为空。');
    dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw const FormatException('快速回复不是有效的 JSON。');
    }
    final maps = _setMaps(decoded);
    if (maps.isEmpty) {
      throw const FormatException('没有找到 SillyTavern Quick Reply Set。');
    }
    final sets = <QuickReplySet>[];
    for (final map in maps.take(_maxSets)) {
      final itemsSource = map['qrList'] ?? map['quickReplySlots'];
      if (itemsSource is! List) continue;
      final name = _bounded(
        _text(map['name'] ?? map['presetName'] ?? map['title']),
        _maxName,
        fallback: '导入的快速回复',
      );
      final items = <QuickReplyItem>[];
      for (final value in itemsSource.take(_maxItems)) {
        if (value is! Map) continue;
        final item = Map<String, dynamic>.from(value);
        final message = _bounded(
          _text(item['message'] ?? item['mes']),
          _maxMessage,
        );
        if (message.trim().isEmpty) continue;
        final label = _bounded(
          _text(item['label']),
          _maxLabel,
          fallback: _fallbackLabel(message),
        );
        final hidden = item['isHidden'] == true || item['hidden'] == true;
        final enabled = item['enabled'] is bool
            ? item['enabled'] as bool
            : !hidden;
        items.add(
          QuickReplyItem(
            id: 'qri_${_uuid.v4()}',
            label: label,
            message: message,
            title: _bounded(
              _text(item['title'] ?? item['description']),
              _maxTitle,
            ),
            enabled: enabled,
            order: items.length,
          ),
        );
      }
      if (items.isEmpty) continue;
      sets.add(
        QuickReplySet(id: 'qrs_${_uuid.v4()}', name: name, items: items),
      );
    }
    if (sets.isEmpty) {
      throw const FormatException('快速回复集合中没有可导入的条目。');
    }
    return sets;
  }

  static String encodeSet(QuickReplySet set) {
    final items = [...set.items]..sort((a, b) => a.order.compareTo(b.order));
    return _pretty.convert({
      'version': 2,
      'name': set.name,
      'disableSend': false,
      'placeBeforeInput': false,
      'injectInput': true,
      'color': 'transparent',
      'onlyBorderColor': false,
      'idIndex': items.length + 1,
      'qrList': [
        for (var index = 0; index < items.length; index++)
          {
            'id': index + 1,
            'icon': '',
            'showLabel': true,
            'label': items[index].label,
            'title': items[index].title,
            'message': items[index].message,
            'contextList': const [],
            'preventAutoExecute': true,
            'isHidden': !items[index].enabled,
            'executeOnStartup': false,
            'executeOnUser': false,
            'executeOnAi': false,
            'executeOnChatChange': false,
            'executeOnGroupMemberDraft': false,
            'executeOnNewChat': false,
            'executeBeforeGeneration': false,
            'automationId': '',
          },
      ],
    });
  }

  static List<Map<String, dynamic>> _setMaps(dynamic root) {
    if (root is List) {
      return root.whereType<Map>().map(Map<String, dynamic>.from).toList();
    }
    if (root is! Map) return const [];
    final map = Map<String, dynamic>.from(root);
    if (map['qrList'] is List || map['quickReplySlots'] is List) {
      return [map];
    }
    for (final key in const [
      'quickReplyPresets',
      'presets',
      'sets',
      'quickReplies',
    ]) {
      final nested = map[key];
      if (nested is List) {
        return nested.whereType<Map>().map(Map<String, dynamic>.from).toList();
      }
    }
    final data = map['data'];
    if (data is Map) {
      return _setMaps(data);
    }
    return const [];
  }

  static String _text(Object? value) => value is String ? value.trim() : '';

  static String _bounded(String value, int limit, {String fallback = ''}) {
    final resolved = value.trim().isEmpty ? fallback : value.trim();
    if (resolved.length <= limit) return resolved;
    return resolved.substring(0, limit).trimRight();
  }

  static String _fallbackLabel(String message) {
    final firstLine = message.split(RegExp(r'\r?\n')).first.trim();
    final withoutCommand = firstLine.replaceFirst(
      RegExp(r'^/(?:send|input|insert|replace)\s+', caseSensitive: false),
      '',
    );
    return _bounded(withoutCommand, 24, fallback: '快捷回复');
  }
}
