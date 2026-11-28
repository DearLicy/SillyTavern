import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sillytavern_app/application/app_controller.dart';
import 'package:sillytavern_app/data/quick_reply_codec.dart';
import 'package:sillytavern_app/domain/quick_reply.dart';

import 'fixtures/fake_store.dart';
import 'fixtures/sample_data.dart';

Future<AppController> _loadedController(FakeStore store) async {
  final controller = AppController(
    store: store,
    keyStore: FakeKeyStore(),
    toolKeyStore: FakeKeyStore(),
    attachmentStore: MemoryAttachments(),
  );
  for (var i = 0; i < 40 && controller.state.loading; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  return controller;
}

void main() {
  group('QuickReplyCommand', () {
    test('parses plain text and the safe command subset', () {
      expect(QuickReplyCommand.parse('继续写下去').mode, QuickReplyMode.insert);
      expect(QuickReplyCommand.parse('/insert 继续').text, '继续');
      expect(
        QuickReplyCommand.parse('/input 新草稿').mode,
        QuickReplyMode.replace,
      );
      expect(QuickReplyCommand.parse('/send 你好').mode, QuickReplyMode.send);
      expect(QuickReplyCommand.parse('/send 你好').text, '你好');
      expect(QuickReplyCommand.parse('/trigger').supported, isFalse);
      expect(QuickReplyCommand.parse('/trigger').command, 'trigger');
    });

    test('encodes slash-leading insert text without making it executable', () {
      expect(
        QuickReplyCommand.encode(QuickReplyMode.insert, '/trigger'),
        '/insert /trigger',
      );
      expect(
        QuickReplyCommand.parse('/insert /trigger').mode,
        QuickReplyMode.insert,
      );
      expect(QuickReplyCommand.parse('/insert /trigger').text, '/trigger');
      expect(
        QuickReplyCommand.encode(QuickReplyMode.send, '现在发送'),
        '/send 现在发送',
      );
    });
  });

  group('QuickReplyCodec', () {
    test('imports ST v2 sets, hidden state and fallback labels', () {
      final sets = QuickReplyCodec.decodeSets(
        jsonEncode({
          'version': 2,
          'name': '日常动作',
          'qrList': [
            {'id': 1, 'label': '看看窗外', 'message': '我看了看窗外。', 'isHidden': false},
            {'id': 2, 'message': '/send 我先去倒杯水。', 'isHidden': true},
          ],
        }),
      );

      expect(sets, hasLength(1));
      expect(sets.single.name, '日常动作');
      expect(sets.single.items, hasLength(2));
      expect(sets.single.items.first.label, '看看窗外');
      expect(sets.single.items.last.label, '我先去倒杯水。');
      expect(sets.single.items.last.enabled, isFalse);
      expect(
        QuickReplyCommand.parse(sets.single.items.last.message).mode,
        QuickReplyMode.send,
      );
    });

    test('imports legacy quickReplySlots', () {
      final sets = QuickReplyCodec.decodeSets(
        jsonEncode({
          'name': 'Legacy',
          'quickReplySlots': [
            {'label': '继续', 'mes': '/send 继续。', 'hidden': false},
          ],
        }),
      );
      expect(sets.single.name, 'Legacy');
      expect(sets.single.items.single.message, '/send 继续。');
    });

    test('exported v2 JSON can be imported again', () {
      final source = QuickReplyCodec.decodeSets(
        jsonEncode({
          'name': '往返集合',
          'qrList': [
            {'label': '环境', 'message': '雨声变得更近了。'},
            {'label': '动作', 'message': '/input （后退半步）', 'isHidden': true},
          ],
        }),
      ).single;
      final encoded = QuickReplyCodec.encodeSet(source);
      final decoded = QuickReplyCodec.decodeSets(encoded).single;

      expect(decoded.name, '往返集合');
      expect(decoded.items.map((item) => item.label), ['环境', '动作']);
      expect(decoded.items.map((item) => item.message), [
        '雨声变得更近了。',
        '/input （后退半步）',
      ]);
      expect(decoded.items.last.enabled, isFalse);
    });

    test('rejects malformed and empty data', () {
      expect(
        () => QuickReplyCodec.decodeSets('{'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => QuickReplyCodec.decodeSets('{"version":2,"qrList":[]}'),
        throwsA(isA<FormatException>()),
      );
    });
  });

  test('controller imports additive sets and expands chat macros', () async {
    final seed = buildSeedData();
    final store = FakeStore(seed);
    final controller = await _loadedController(store);
    addTearDown(controller.dispose);

    final imported = await controller.importQuickReplySets(
      jsonEncode({
        'version': 2,
        'name': '日常动作',
        'qrList': [
          {
            'label': '叫名字',
            'message': '{{char}}看着{{user}}，{{setvar::qr_mood::安静}}',
          },
        ],
      }),
    );
    expect(imported, hasLength(1));
    expect(controller.quickReplyConfig.activeSetId, imported.single.id);
    expect(controller.quickReplyConfig.activeSet?.items, hasLength(1));

    final expanded = controller.expandQuickReplyTemplate(
      'thread_gu',
      imported.single.items.single.message,
    );
    expect(expanded, '顾言看着林澈，');
    final thread = controller.state.data.threads.firstWhere(
      (item) => item.id == 'thread_gu',
    );
    expect(thread.variables['qr_mood'], '安静');

    final exported = controller.exportQuickReplySet(imported.single.id);
    expect(exported, contains('日常动作'));
    expect(exported, isNot(contains('/send')));
  });

  test('duplicate imported set names are made unique', () async {
    final controller = await _loadedController(FakeStore(buildSeedData()));
    addTearDown(controller.dispose);
    final payload = jsonEncode({
      'version': 2,
      'name': '常用',
      'qrList': [
        {'label': '好', 'message': '好。'},
      ],
    });

    await controller.importQuickReplySets(payload);
    final second = await controller.importQuickReplySets(payload);
    expect(second.single.name, '常用 (2)');
    expect(controller.quickReplyConfig.sets, hasLength(2));
  });
}
