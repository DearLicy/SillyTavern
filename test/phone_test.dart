import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sillytavern_app/main.dart';
import 'package:sillytavern_app/core/library.dart';
import 'package:sillytavern_app/core/tavern.dart';
import 'package:sillytavern_app/mobile/room.dart';
import 'package:sillytavern_app/mobile/kit.dart';
import 'memory_vault.dart';

void main() {
  test('narration keeps inline code and links intact', () {
    expect(narration('（走近）你好(微笑)[链接](url)').toList(), [
      '（走近）',
      '你好',
      '(微笑)',
      '[链接](url)',
    ]);
    expect(narration('`函数(参数)`').length, 1);
  });
  testWidgets(
    'saved theme on cold start, library navigation and accessible sub-actions',
    (tester) async {
      final vault = MemoryVault();
      final app = Tavern(vault);
      app.prefs
        ..theme = 'dark'
        ..adult = true;
      app.prefs.people.add(Persona('a', '自定义身份', ''));
      await app.savePrefs();
      await app.saveRole(
        Role('r', {'name': '一', 'description': '角色正文', 'first_mes': '聊天正文'}),
      );
      await app.start(['r']);
      await tester.pumpWidget(TavernApp(Tavern(vault)));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.text('聊天'))).brightness,
        Brightness.dark,
      );
      await tester.drag(find.text('聊天正文'), const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(find.text('角色正文'), findsOneWidget);
      await tester.tap(
        find.byWidgetPredicate((w) => w is Glyph && w.label == '设置与工具'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('我的身份'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('编辑身份'), findsOneWidget);
      expect(find.bySemanticsLabel('删除身份'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'button feedback changes opacity, preserves dimensions and shows result',
    (tester) async {
      final app = Tavern(MemoryVault());
      await tester.pumpWidget(TavernApp(app));
      await tester.pumpAndSettle();
      final button = find.text('我已成年，开始使用');
      final before = tester.getRect(button);
      final gesture = await tester.startGesture(before.center);
      await tester.pump(const Duration(milliseconds: 160));
      await tester.pump();
      expect(tester.getRect(button), before);
      expect(
        find.byWidgetPredicate((w) => w is AnimatedOpacity && w.opacity == .55),
        findsWidgets,
      );
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('创建角色'), findsOneWidget);
    },
  );
  testWidgets('successful save replaces the button label before returning', (
    tester,
  ) async {
    final app = Tavern(MemoryVault())..prefs.adult = true;
    await tester.pumpWidget(TavernApp(app));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byWidgetPredicate((w) => w is Glyph && w.label == '设置与工具'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('生成设置'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).first, '测试提示词');
    await tester.tap(find.text('保存设置'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 190));
    expect(find.text('已保存'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pumpAndSettle();
    expect(app.prefs.prompt, '测试提示词');
    expect(find.text('设置与工具'), findsOneWidget);
  });
  for (final theme in ['light', 'dark']) {
    testWidgets(
      '$theme phone launch, create, keyboard, connect, cancel and reset',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(360, 740);
        addTearDown(tester.view.reset);
        final vault = MemoryVault();
        final app = Tavern(vault);
        app.prefs.theme = theme;
        await tester.pumpWidget(TavernApp(app));
        await tester.pumpAndSettle();
        Future<void> tap(Finder finder) async {
          await tester.ensureVisible(finder.first);
          await tester.pumpAndSettle();
          await tester.tap(finder.first);
          await tester.pumpAndSettle();
        }

        Finder glyph(String name) =>
            find.byWidgetPredicate((w) => w is Glyph && w.label == name);
        await tap(find.text('我已成年，开始使用'));
        expect(app.roles, isEmpty);
        expect(find.byType(BottomNavigationBar), findsNothing);
        expect(find.text('导入角色卡'), findsOneWidget);
        await tap(find.text('创建角色'));
        await tester.enterText(find.byType(EditableText).first, '行舟');
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(EditableText).at(2), '（回头）是你啊');
        await tester.pumpAndSettle();
        await tap(find.text('创建并聊天'));
        expect(find.byType(Room), findsOneWidget);
        expect(find.text('回头'), findsOneWidget);
        expect(tester.getTopLeft(find.text('回头')).dy, lessThan(230));
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(EditableText).first, '草稿');
        await tester.pumpAndSettle();
        expect(tester.getBottomLeft(glyph('发送')).dy, lessThanOrEqualTo(440));
        await tap(glyph('发送'));
        expect(find.text('DeepSeek'), findsOneWidget);
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        await tap(glyph('返回'));
        expect(find.text('草稿'), findsOneWidget);
        await tap(glyph('聊天设置'));
        await tap(find.text('清空本次聊天'));
        await tap(find.text('确认删除'));
        expect(find.text('草稿'), findsNothing);
        expect(app.stories.values.single.turns.length, 1);
        await tap(glyph('返回'));
        expect(find.text('行舟'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'swipe changes selected greeting only, long press branches independently',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final app = Tavern(MemoryVault());
      app.prefs.adult = true;
      await app.saveRole(
        Role('a', {
          'name': '甲',
          'first_mes': '开场一',
          'alternate_greetings': ['开场二'],
        }),
      );
      await app.start(['a']);
      await tester.pumpWidget(TavernApp(app));
      await tester.pumpAndSettle();
      await tester.tap(find.text('甲').last);
      await tester.pumpAndSettle();
      await tester.drag(find.text('开场一'), const Offset(-120, 0));
      await tester.pumpAndSettle();
      expect(find.text('开场二'), findsOneWidget);
      await tester.longPress(find.text('开场二'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('从这里创建分支'));
      await tester.pumpAndSettle();
      expect(app.stories.length, 2);
      expect(find.text('甲 · 分支'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
