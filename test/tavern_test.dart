import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:sillytavern_app/mobile/files.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sillytavern_app/core/cards.dart';
import 'package:sillytavern_app/core/context.dart';
import 'package:sillytavern_app/core/gateway.dart';
import 'package:sillytavern_app/core/library.dart';
import 'package:sillytavern_app/core/tavern.dart';
import 'memory_vault.dart';

http.Response reply(String text) => http.Response.bytes(
  utf8.encode(
    encode({
      'choices': [
        {
          'message': {'content': text},
        },
      ],
    }),
  ),
  200,
);
const link = Connection(model: 'test');
final role = Role('r', {
  'name': '南',
  'description': '{{char}} 会写诗',
  'first_mes': '你好，{{user}}',
  'alternate_greetings': ['晚上好', '晚上好'],
});

void main() {
  late Tavern app;
  late MemoryVault store;
  late Future<http.Response> Function(http.Request) handler;
  late List<Json> sent;
  setUp(() async {
    store = MemoryVault();
    sent = [];
    handler = (q) async => reply('第${sent.length}条');
    app = Tavern(
      store,
      createClient: () => Gateway(
        client: MockClient((req) async {
          if (req.method == 'POST') {
            sent.add(jsonDecode(utf8.decode(req.bodyBytes)));
          }
          return handler(req);
        }),
      ),
    );
    await app.load();
    await app.saveRole(role);
    await app.connect(link, 'unit-test-only');
  });
  test('empty vault has no roles, settings, chats or network', () async {
    final blank = Tavern(
      MemoryVault(),
      createClient: () => throw StateError('unexpected'),
    );
    await blank.load();
    expect(blank.roles, isEmpty);
    expect(blank.stories, isEmpty);
    expect(blank.ready, isFalse);
    expect(blank.prefs.adult, isFalse);
    expect(blank.prefs.connection.base, 'https://api.deepseek.com');
  });
  test(
    'key binding, restore, rollback and clearing use separate storage',
    () async {
      expect(store.rows.toString(), isNot(contains('unit-test-only')));
      final restored = Tavern(store);
      await restored.load();
      expect(restored.ready, isTrue);
      const other = Connection(model: 'other', base: 'https://example.org');
      await expectLater(app.models(other, ''), throwsA(isA<ServiceError>()));
      await expectLater(app.connect(other, ''), throwsA(isA<ServiceError>()));
      final old = store.key;
      store.fail = true;
      await expectLater(
        app.connect(other, 'unused-test-value'),
        throwsStateError,
      );
      expect(store.key, old);
      expect(app.prefs.connection.model, link.model);
      store.fail = false;
      await app.savePrefs();
      expect(app.storageError, isNull);
      await app.disconnect();
      expect(store.key, isEmpty);
    },
  );
  test('models accepts compatible envelopes and normalizes paths', () async {
    const url = Connection(
      base: 'https://example.org/openai/v1/chat/completions/',
    );
    handler = (req) async {
      expect(req.url.path, '/openai/v1/models');
      return http.Response('{"data":[{"id":"B"},"A","A"]}', 200);
    };
    expect(await app.models(url, 'test'), ['A', 'B']);
    expect(
      const Connection(base: 'https://example.org/').endpoint().path,
      '/v1/chat/completions',
    );
    expect(
      () => const Connection(base: 'http://example.org').endpoint(),
      throwsFormatException,
    );
  });
  test(
    'character card preserves fields and prefers ccv3, rejects broken PNG',
    () {
      List<int> chunk(String type, String name) {
        final bytes = latin1.encode(
          '$type\x00${base64.encode(utf8.encode(encode({
            'data': {'name': name},
          })))}',
        );
        return [
          ...(ByteData(4)..setUint32(0, bytes.length)).buffer.asUint8List(),
          ...ascii.encode('tEXt'),
          ...bytes,
          0,
          0,
          0,
          0,
        ];
      }

      final png = Uint8List.fromList([
        ...Cards.signature,
        ...chunk('chara', '旧'),
        ...chunk('ccv3', '新'),
      ]);
      expect(Cards.readPng(png)['name'], '新');
      expect(
        () => Cards.readPng(png.sublist(0, png.length - 3)),
        throwsFormatException,
      );
      expect(
        Cards.readText(Cards.write(role)),
        containsPair('description', role.description),
      );
      expect(() => Cards.readText('{}'), throwsFormatException);
    },
  );
  test(
    'edited PNG contains only the new portable card and still decodes',
    () async {
      final icon = File('assets/brand/app_icon_1024.png').readAsBytesSync();
      final original = Cards.writePng(role, icon);
      final edited = Role('r', {
        ...role.fields,
        'name': '改名',
        'extensions': {'extra': '保留'},
      }, hasImage: true);
      final image = (await portraitCard(edited, original))!;
      final fields = Cards.readPng(image);
      expect(fields['name'], '改名');
      expect(fields['extensions']['extra'], '保留');
      final text = latin1.decode(image);
      expect('tEXtchara'.allMatches(text).length, 1);
      expect('tEXtccv3'.allMatches(text).length, 1);
      final codec = await ui.instantiateImageCodec(image);
      final frame = await codec.getNextFrame();
      expect(frame.image.width, 1024);
      frame.image.dispose();
      codec.dispose();
      expect(() => Cards.writePng(role, Uint8List(100)), throwsFormatException);
    },
  );
  test(
    'JSONL preserves selected reply and filters empty and duplicate swipes',
    () async {
      final s = await app.start(
        ['r'],
        transcript:
            '{"user_name":"A"}\n{"mes":"a","is_user":true}\n{"mes":"c","swipes":["a","","b","a"],"swipe_id":2}\n{"mes":" "}',
      );
      expect(s.turns.length, 2);
      expect(s.turns.last.choices.length, 2);
      expect(s.turns.last.current.text, 'c');
      final copy = await app.start(['r'], transcript: Cards.chat(s, '南', 'A'));
      expect(copy.turns.last.selected, 1);
      expect(copy.title, isNot(s.title));
    },
  );
  test(
    'persona, selected greeting, embedded book, optional facts and note are scoped',
    () async {
      app.prefs.people.add(Persona('p', '松', '画家'));
      app.prefs.lore.addAll([
        {
          'key': ['晚上'],
          'content': '路灯',
        },
        {'constant': true, 'disable': true, 'content': '排除'},
      ]);
      final extra = Role(role.id, {
        ...role.fields,
        'character_book': {
          'entries': [
            {'constant': true, 'content': '旧城'},
          ],
        },
      });
      await app.saveRole(extra);
      final s = await app.start(['r'], personaId: 'p');
      expect(s.turns.single.current.text, '你好，松');
      expect(s.turns.single.choices.length, 2);
      s.note = '放慢';
      s.facts.add('见过雪');
      await app.edit(s, 0, select: 1);
      final text = encode(compose(app.prefs, s, app.roles, extra));
      for (final item in ['松', '南 会写诗', '画家', '旧城', '路灯', '见过雪', '放慢', '晚上好']) {
        expect(text, contains(item));
      }
      expect(text, isNot(contains('你好')));
      expect(text, isNot(contains('排除')));
      final other = await app.start(['r']);
      expect(
        encode(compose(app.prefs, other, app.roles, extra)),
        isNot(contains('见过雪')),
      );
    },
  );
  test(
    'new variants preserve original, continue and remove without extra user turns',
    () async {
      final s = await app.start(['r']);
      await app.run(s, ActionType.send, input: '继续');
      await app.run(s, ActionType.swipe);
      expect(encode(sent.last), isNot(contains('第1条')));
      expect(s.turns.length, 3);
      expect(s.turns.last.choices.length, 2);
      await app.run(s, ActionType.resume);
      expect(s.turns.last.current.text, '第2条第3条');
      await app.edit(s, 2, removeChoice: true);
      expect(s.turns.last.current.text, '第2条');
      await app.edit(s, 2, select: 0);
      await app.run(s, ActionType.send, input: '再说一句');
      expect(encode(sent.last), contains('第1条'));
      expect(encode(sent.last), isNot(contains('第2条')));
    },
  );
  test(
    'empty SSE retries once as JSON, no empty turn or duplicate on manual retry',
    () async {
      final s = await app.start(['r']);
      handler = (_) async => http.Response(
        'data: {"choices":[{"delta":{"reasoning_content":"private"}}]}\n\ndata: [DONE]\n',
        200,
      );
      await app.run(s, ActionType.send, input: 'hello');
      expect(sent.map((m) => m['stream']), [true, false]);
      expect(s.turns.length, 2);
      expect(app.failed[s.id], ActionType.retry);
      handler = (_) async => reply('ok');
      await app.run(s, ActionType.retry);
      expect(s.turns.length, 3);
      expect(s.turns.last.current.text, 'ok');
      handler = (_) async => http.Response('private', 401);
      await app.run(s, ActionType.swipe);
      expect(app.errors[s.id], isNot(contains('private')));
      expect(s.turns.last.current.text, 'ok');
    },
  );
  test('SSE strips hidden reasoning and accepts text parts', () async {
    final s = await app.start(['r']);
    handler = (_) async => http.Response(
      'data: {"choices":[{"delta":{"content":"<thi"}}]}\n\ndata: {"choices":[{"delta":{"content":"nk>hidden</think>Hi"}}]}\n\ndata: {"choices":[{"delta":{"content":[{"type":"text","text":"!"}]}}]}\n\ndata: [DONE]\n',
      200,
    );
    await app.run(s, ActionType.send, input: 'go');
    expect(s.turns.last.current.text, 'Hi!');
    expect(store.rows.toString(), isNot(contains('hidden')));
  });
  test('Anthropic separates system and handles content block deltas', () async {
    await app.connect(
      const Connection(
        base: 'https://example.org',
        model: 'model',
        protocol: Protocol.anthropic,
      ),
      'test',
    );
    handler = (req) async {
      expect(req.url.path, '/v1/messages');
      expect(sent.single['system'], contains('南'));
      expect(sent.single['messages'].last['role'], 'user');
      return http.Response(
        'event: content_block_delta\ndata: {"delta":{"type":"text_delta","text":"hello"}}\n\ndata: {"type":"message_stop"}\n',
        200,
      );
    };
    final s = await app.start(['r']);
    await app.run(s, ActionType.send, input: 'test');
    expect(s.turns.last.current.text, 'hello');
  });
  test(
    'new message interrupts previous generation and late result is ignored',
    () async {
      final s = await app.start(['r']);
      final started = Completer<void>();
      final delayed = Completer<http.Response>();
      handler = (_) {
        started.complete();
        return delayed.future;
      };
      final first = app.run(s, ActionType.send, input: 'first');
      await started.future;
      handler = (_) async => reply('new');
      await app.run(s, ActionType.send, input: 'second');
      delayed.complete(reply('stale'));
      await first;
      expect(s.turns.last.current.text, 'new');
      expect(encode(s), isNot(contains('stale')));
      expect(s.turns.where((t) => t.user).length, 2);
    },
  );
  test(
    'group names, muted roles, scoped context and blocked continuation',
    () async {
      await app.saveRole(Role('b', {'name': '东', 'description': '独立设定'}));
      final s = await app.start(['r', 'b']);
      handler = (_) async => reply('东：在');
      await app.run(s, ActionType.send, input: '东，来一下');
      expect(s.turns.last.current.text, '在');
      expect(s.turns.last.current.speaker, 'b');
      s.muted.add('b');
      await expectLater(
        app.run(s, ActionType.resume),
        throwsA(isA<ServiceError>()),
      );
      await app.run(s, ActionType.send, input: '东');
      expect(s.turns.last.current.speaker, 'r');
      expect(encode(sent.last), isNot(contains('独立设定')));
    },
  );
  test('branch isolation, restart, deletion and persisted draft', () async {
    final s = await app.start(['r']);
    s.facts.add('事实');
    s.memo = '背景';
    s.note = '作者';
    await app.run(s, ActionType.send, input: '继续');
    final fork = await app.branch(s, 2);
    await app.edit(fork, 0, text: '分支开场');
    app.draft(fork, '草稿');
    app.flushDraft(fork);
    await app.restart(s);
    expect(s.turns.length, 1);
    expect(s.note, isEmpty);
    expect(s.facts, isEmpty);
    final restored = Tavern(store);
    await restored.load();
    final copy = restored.stories[fork.id]!;
    expect(copy.draft, '草稿');
    expect(copy.memo, '背景');
    expect(copy.facts, ['事实']);
    expect(copy.turns.first.current.text, '分支开场');
    await expectLater(app.deleteRole('r'), throwsFormatException);
    await app.delete(s);
    await app.delete(fork);
    await app.deleteRole('r');
    expect(app.roles, isEmpty);
    expect(app.stories, isEmpty);
  });
  test(
    'opt-in incremental summary keeps six recent turns and invalidates edits',
    () async {
      final s = await app.start(['r']);
      for (var i = 0; i < 11; i++) {
        s.turns.add(Turn([Choice('消息$i', 'r', '南')]));
      }
      await app.summarize(s);
      expect(sent, isEmpty);
      s.autoMemo = true;
      handler = (_) async => reply('事实摘要');
      await app.summarize(s);
      expect(sent.single['stream'], false);
      expect(s.summarized, 6);
      expect(s.memo, '事实摘要');
      final c = compose(app.prefs, s, app.roles, role);
      expect(c.length, 7);
      expect(c.first['content'], contains('事实摘要'));
      await app.edit(s, 0, text: '改写');
      expect(s.memo, isEmpty);
      expect(s.summarized, 0);
    },
  );
}
