import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sillytavern_app/domain/models.dart';
import 'package:sillytavern_app/router/app_router.dart';

import 'fixtures/sample_data.dart';
import 'widget_test.dart' as fixture;

QuickReplyConfig _config({
  String message = '我看了看窗外。',
  String label = '看窗外',
  String id = 'qri-insert',
}) => QuickReplyConfig(
  activeSetId: 'qrs-test',
  sets: [
    QuickReplySet(
      id: 'qrs-test',
      name: '日常动作',
      items: [QuickReplyItem(id: id, label: label, message: message)],
    ),
  ],
);

void main() {
  testWidgets('chat quick reply inserts at the composer without bottom nav', (
    tester,
  ) async {
    final data = buildSeedData();
    final container = await fixture.start(
      tester,
      data.copyWith(
        settings: data.settings.copyWith(
          ageConfirmed: true,
          quickReplies: _config(),
        ),
      ),
    );
    container.read(appRouterProvider).push('/chat/thread_gu');
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('quick-reply-qri-insert')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('root-bottom-bar')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('quick-reply-qri-insert')));
    await tester.pump(const Duration(milliseconds: 120));

    final editable = tester.widget<EditableText>(
      find.byType(EditableText).last,
    );
    expect(editable.controller.text, '我看了看窗外。');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    container.dispose();
  });

  testWidgets('replace quick reply independently rewrites the draft', (
    tester,
  ) async {
    final data = buildSeedData();
    final container = await fixture.start(
      tester,
      data.copyWith(
        settings: data.settings.copyWith(
          ageConfirmed: true,
          quickReplies: _config(
            id: 'qri-replace',
            label: '重写草稿',
            message: '/input （把视线移回窗外）',
          ),
        ),
      ),
    );
    container.read(appRouterProvider).push('/chat/thread_gu');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).last, '旧草稿');
    await tester.tap(find.byKey(const ValueKey('quick-reply-qri-replace')));
    await tester.pump(const Duration(milliseconds: 120));

    final editable = tester.widget<EditableText>(
      find.byType(EditableText).last,
    );
    expect(editable.controller.text, '（把视线移回窗外）');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    container.dispose();
  });

  testWidgets('unsupported ST slash command is blocked with feedback', (
    tester,
  ) async {
    final data = buildSeedData();
    final container = await fixture.start(
      tester,
      data.copyWith(
        settings: data.settings.copyWith(
          ageConfirmed: true,
          quickReplies: _config(
            id: 'qri-unsupported',
            label: '触发命令',
            message: '/trigger',
          ),
        ),
      ),
    );
    container.read(appRouterProvider).push('/chat/thread_gu');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('quick-reply-qri-unsupported')));
    await tester.pump(const Duration(milliseconds: 120));

    expect(find.textContaining('未支持的 Slash Command'), findsOneWidget);
    final editable = tester.widget<EditableText>(
      find.byType(EditableText).last,
    );
    expect(editable.controller.text, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpWidget(const SizedBox());
    container.dispose();
  });

  testWidgets('quick reply manager is a full-screen mobile page', (
    tester,
  ) async {
    final data = buildSeedData();
    final container = await fixture.start(
      tester,
      data.copyWith(
        settings: data.settings.copyWith(
          ageConfirmed: true,
          quickReplies: _config(),
        ),
      ),
    );
    container.read(appRouterProvider).go('/quick-replies');
    await tester.pumpAndSettle();

    expect(find.text('快速回复'), findsWidgets);
    expect(find.text('日常动作'), findsWidgets);
    expect(find.text('看窗外'), findsOneWidget);
    expect(find.text('新增'), findsOneWidget);
    expect(find.byKey(const ValueKey('root-bottom-bar')), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    container.dispose();
  });
}
