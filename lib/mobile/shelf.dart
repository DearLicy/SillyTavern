import 'package:flutter/material.dart';
import '../core/library.dart';
import '../core/tavern.dart';
import 'connect.dart';
import 'art.dart';
import 'kit.dart';
import 'room.dart';
import 'roles.dart';
import 'studio.dart';

class Welcome extends StatelessWidget {
  const Welcome(this.app, {super.key});
  final Tavern app;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: CustomScrollView(
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(26, 34, 26, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Spacer(),
                  const CardFan(),
                  const SizedBox(height: 32),
                  const Text(
                    'SillyTavern APP',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '带上你的角色，写下新的故事',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16, color: context.quiet),
                  ),
                  const Spacer(flex: 2),
                  Panel(
                    children: [
                      const RowLink(
                        FIcons.smartphone,
                        '资料保存在本机',
                        null,
                        detail: '角色卡与聊天记录由你管理',
                        end: SizedBox.shrink(),
                      ),
                      const RowLink(
                        FIcons.keyRound,
                        '使用自己的模型密钥',
                        null,
                        detail: '对话和设定会发送给所选服务商，生成内容可能产生费用。',
                        end: SizedBox.shrink(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Center(child: Caption('仅限年满 18 岁且达到当地法定成年年龄的用户。')),
                  const SizedBox(height: 8),
                  Primary('我已成年，开始使用', () async {
                    app.prefs.adult = true;
                    try {
                      await app.savePrefs();
                    } catch (_) {
                      app.prefs.adult = false;
                      rethrow;
                    }
                  }, icon: FIcons.arrowRight),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class LibraryLoading extends StatefulWidget {
  const LibraryLoading({super.key});
  @override
  State<LibraryLoading> createState() => _LibraryLoadingState();
}

class _LibraryLoadingState extends State<LibraryLoading> {
  bool show = false;
  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 150), () {
      if (mounted) setState(() => show = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    Widget bar(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: context.soft,
        borderRadius: BorderRadius.circular(18),
      ),
    );
    return Scaffold(
      body: show
          ? SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(22),
                children: [
                  Align(alignment: Alignment.centerLeft, child: bar(180, 32)),
                  const SizedBox(height: 24),
                  bar(double.infinity, 44),
                  for (var i = 0; i < 3; i++)
                    Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: Row(
                        children: [
                          bar(52, 52),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                bar(105, 16),
                                const SizedBox(height: 8),
                                bar(double.infinity, 14),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            )
          : null,
    );
  }
}

class Shelf extends StatefulWidget {
  const Shelf(this.app, {super.key});
  final Tavern app;
  @override
  State<Shelf> createState() => _ShelfState();
}

class _ShelfState extends State<Shelf> {
  Tavern get app => widget.app;
  final search = TextEditingController();
  bool cards = false;
  double drag = 0;

  void selectTab(int index) {
    if (cards == (index == 1) || app.stories.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      search.clear();
      cards = index == 1;
    });
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void add() => sheet<void>(context, '添加到酒馆', (ctx) {
    void go(VoidCallback action) {
      Navigator.pop(ctx);
      action();
    }

    return Column(
      children: [
        RowLink(
          FIcons.userRoundPlus,
          '创建角色',
          () => go(() => open(context, RoleEditor(app))),
        ),
        RowLink(
          FIcons.fileDown,
          '导入角色卡',
          () => go(() => importCard(context, app)),
          detail: 'PNG 或 JSON',
        ),
        if (app.roles.length > 1)
          RowLink(
            FIcons.userRoundPlus,
            '发起群聊',
            () => go(() => open(context, GroupEditor(app))),
          ),
      ],
    );
  });

  void manage(Story story) => sheet<void>(
    context,
    story.title,
    (ctx) => Column(
      children: [
        RowLink(FIcons.pin, story.pinned ? '取消置顶' : '置顶', () {
          Navigator.pop(ctx);
          story.pinned = !story.pinned;
          app.save(story, changed: false);
        }),
        RowLink(FIcons.textCursorInput, '重命名', () async {
          Navigator.pop(ctx);
          final name = await ask(context, '会话名称', value: story.title, lines: 1);
          if (name != null) {
            story.title = name;
            await app.save(story, changed: false);
          }
        }),
        RowLink(FIcons.trash2, '删除会话', () async {
          Navigator.pop(ctx);
          if (await confirm(
            context,
            '删除这段会话？',
            '会话内容、摘要和固定记忆将一起删除，角色卡和分支保留。',
          )) {
            await app.delete(story);
          }
        }, danger: true),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final query = search.text.trim().toLowerCase();
      final stories = app.recent
          .where(
            (s) =>
                query.isEmpty ||
                s.title.toLowerCase().contains(query) ||
                s.members.any(
                  (id) =>
                      app.roles[id]?.name.toLowerCase().contains(query) ??
                      false,
                ) ||
                s.turns.any(
                  (t) => t.current.text.toLowerCase().contains(query),
                ),
          )
          .toList();
      final roles = app.roles.values
          .where(
            (r) =>
                [r.name, ...r.tags].any((s) => s.toLowerCase().contains(query)),
          )
          .toList();
      final empty = app.roles.isEmpty;
      final listCards = cards || app.stories.isEmpty;
      return Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 12, 10),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'SillyTavern',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -.8,
                        ),
                      ),
                    ),
                    Glyph(
                      FIcons.settings2,
                      '设置与工具',
                      raised: true,
                      () => open(context, Studio(app)),
                    ),
                    if (!empty) Glyph(FIcons.plus, '添加', add, solid: true),
                  ],
                ),
              ),
              if (app.storageError != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    app.storageError!,
                    style: TextStyle(color: context.colors.error),
                  ),
                ),
              if (empty)
                Expanded(
                  child: CustomScrollView(
                    slivers: [
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Spacer(),
                              const CardFan(),
                              const SizedBox(height: 26),
                              const Text(
                                '想和谁聊天？',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 27,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                '写下名字和性格，或导入已有的角色卡。',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: context.quiet,
                                  fontSize: 15,
                                  height: 1.55,
                                ),
                              ),
                              const SizedBox(height: 36),
                              Primary(
                                '创建角色',
                                () => open(context, RoleEditor(app)),
                                icon: FIcons.plus,
                              ),
                              const SizedBox(height: 12),
                              Primary(
                                '导入角色卡',
                                () => importCard(context, app),
                                outline: true,
                                icon: FIcons.download,
                              ),
                              const Spacer(flex: 2),
                              RowLink(
                                FIcons.keyRound,
                                app.ready ? app.prefs.connection.model : '连接模型',
                                () => open<bool>(context, Connect(app)),
                                detail: app.ready ? '已选择模型' : '可以等到第一次发送消息时再连接',
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else ...[
                if (app.stories.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 4, 18, 14),
                    child: Segments(['聊天', '角色卡'], cards ? 1 : 0, selectTab),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
                  child: Field(
                    search,
                    listCards ? '搜索角色或标签' : '搜索角色、会话或消息',
                    changed: (_) => setState(() {}),
                    leading: const Padding(
                      padding: EdgeInsets.only(left: 12),
                      child: Icon(FIcons.search, size: 19),
                    ),
                    trailing: search.text.isEmpty
                        ? null
                        : Glyph(
                            FIcons.x,
                            '清除搜索',
                            () => setState(search.clear),
                            size: 18,
                          ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart: (_) => drag = 0,
                    onHorizontalDragUpdate: (event) =>
                        drag += event.primaryDelta ?? 0,
                    onHorizontalDragEnd: (_) {
                      if (drag.abs() > 60) selectTab(drag < 0 ? 1 : 0);
                    },
                    child: AnimatedSwitcher(
                      duration: Duration(
                        milliseconds: context.reduced ? 0 : 180,
                      ),
                      child: (listCards ? roles.isEmpty : stories.isEmpty)
                          ? const Center(child: Text('没有匹配的内容'))
                          : ListView.builder(
                              key: PageStorageKey(listCards),
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              itemCount: listCards
                                  ? roles.length
                                  : stories.length,
                              itemBuilder: (context, i) {
                                if (listCards) {
                                  final r = roles[i];
                                  return RowLink(
                                    FIcons.userRound,
                                    r.name,
                                    () => open(context, RolePage(app, r.id)),
                                    start: Face(app, r, size: 54),
                                    detail: r.tags.isNotEmpty
                                        ? r.tags.join(' · ')
                                        : r.description,
                                  );
                                }
                                final s = stories[i];
                                final last = s.turns.lastOrNull;
                                final person = app.prefs.persona(s.personaId);
                                final preview = s.draft.isNotEmpty
                                    ? '[草稿] ${s.draft}'
                                    : last == null
                                    ? '开始对话'
                                    : '${last.user
                                          ? '你：'
                                          : s.group
                                          ? '${last.current.name}：'
                                          : ''}${last.current.text}';
                                return Touch(
                                  tap: () => open(context, Room(app, s)),
                                  hold: () => manage(s),
                                  child: Container(
                                    decoration: s.pinned
                                        ? context.panel()
                                        : null,
                                    margin: const EdgeInsets.symmetric(
                                      vertical: 2,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                      horizontal: 10,
                                    ),
                                    child: Row(
                                      children: [
                                        Face(
                                          app,
                                          s.group
                                              ? null
                                              : app.roles[s.members.first],
                                          size: 52,
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      s.title,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        fontSize: 17,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                  ),
                                                  if (s.pinned)
                                                    Icon(
                                                      FIcons.pin,
                                                      size: 14,
                                                      color: context.quiet,
                                                    ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    shortTime(s.updated),
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      color: context.quiet,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                '${person.id.isEmpty ? '' : '${person.name} · '}${preview.replaceAll(RegExp(r'\s+'), ' ')}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 14.5,
                                                  color: context.quiet,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}
