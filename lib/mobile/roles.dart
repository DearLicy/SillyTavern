import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../core/cards.dart';
import '../core/library.dart';
import '../core/tavern.dart';
import 'files.dart';
import 'kit.dart';
import 'room.dart';

Future<void> importCard(BuildContext context, Tavern app) async {
  final choice = await sheet<int>(
    context,
    '导入角色卡',
    (ctx) => Column(
      children: [
        RowLink(
          FIcons.folderOpen,
          '从文件选择',
          () => Navigator.pop(ctx, 0),
          detail: '原始 PNG 或 JSON 文件',
        ),
        RowLink(FIcons.clipboard, '粘贴 JSON', () => Navigator.pop(ctx, 1)),
        const Caption('导入后请先检查角色设定与提示词。卡片里的脚本不会运行。'),
      ],
    ),
  );
  if (choice == null || !context.mounted) return;
  try {
    Uint8List? portrait;
    Json fields;
    if (choice == 0) {
      final bytes = await readDocument();
      if (bytes == null) return;
      if (bytes.isNotEmpty && bytes.first == 137) {
        fields = Cards.readPng(bytes);
        portrait = bytes;
      } else {
        fields = Cards.readText(utf8.decode(bytes));
      }
    } else {
      final source = await ask(context, '粘贴 JSON', hint: '粘贴角色卡内容', lines: 7);
      if (source == null) return;
      fields = Cards.readText(source);
    }
    final role = Role(newId(), fields, hasImage: portrait != null);
    await app.saveRole(role, portrait: portrait);
    if (context.mounted) open(context, RolePage(app, role.id));
  } catch (e) {
    if (context.mounted) {
      toast(
        context,
        e is FormatException ? '无法读取角色卡，请选择原始 PNG 或完整的角色 JSON' : explain(e),
      );
    }
  }
}

class RoleEditor extends StatefulWidget {
  const RoleEditor(this.app, {super.key, this.editing});
  final Tavern app;
  final Role? editing;
  @override
  State<RoleEditor> createState() => _RoleEditorState();
}

class _RoleEditorState extends State<RoleEditor> {
  late final role = widget.editing ?? Role(newId(), {});
  final controls = <String, TextEditingController>{};
  late final alternatives = strings(role.fields['alternate_greetings']);
  bool advanced = false;
  Uint8List? portrait;

  TextEditingController field(String k) => controls.putIfAbsent(
    k,
    () => TextEditingController(
      text: k == 'tags' ? role.tags.join('、') : str(role.fields[k]),
    ),
  );
  @override
  void dispose() {
    for (final c in controls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> image() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        requestFullMetadata: false,
        maxWidth: 1200,
        maxHeight: 1200,
      );
      if (file == null) return;
      if (await file.length() > 16 * 1024 * 1024) throw const FormatException();
      final data = await file.readAsBytes();
      if (mounted) setState(() => portrait = data);
    } catch (_) {
      if (mounted) toast(context, '无法加载头像，请选择 16 MB 以内的图片');
    }
  }

  Future<void> save() async {
    final data = <String, dynamic>{
      ...role.fields,
      for (final e in controls.entries) e.key: e.value.text.trim(),
      'alternate_greetings': alternatives,
      'tags': field('tags').text
          .split(RegExp('[,，、]'))
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toSet()
          .toList(),
    };
    final app = widget.app;
    await app.saveRole(
      Role(role.id, data, hasImage: portrait != null || role.hasImage),
      portrait: portrait,
    );
    if (!mounted) return;
    if (widget.editing != null) return;
    final story = await app.start([role.id]);
    if (mounted) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => Room(app, story)),
      );
    }
  }

  Future<void> alternative([int? index]) async {
    final text = await ask(
      context,
      '备选开场白',
      value: index == null ? '' : alternatives[index],
      lines: 6,
    );
    if (text == null || !mounted) return;
    setState(() {
      if (index == null) {
        alternatives.add(text);
      } else {
        alternatives[index] = text;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    Widget entry(String key, String title, String hint, [int lines = 5]) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Field(
            field(key),
            hint,
            title: title,
            lines: lines,
            changed: key == 'name' ? (_) => setState(() {}) : null,
          ),
        );
    return PageShell(
      widget.editing == null ? '创建角色' : '编辑角色卡',
      ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          RowLink(
            FIcons.camera,
            portrait == null && !role.hasImage ? '添加头像' : '更换头像',
            image,
            start: portrait != null
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Image.memory(
                      portrait!,
                      width: 62,
                      height: 62,
                      fit: BoxFit.cover,
                    ),
                  )
                : role.hasImage
                ? Face(widget.app, role, size: 62)
                : Container(
                    width: 62,
                    height: 62,
                    decoration: BoxDecoration(
                      color: context.soft,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Icon(FIcons.camera),
                  ),
          ),
          const SizedBox(height: 12),
          entry('name', '名字', '角色怎么称呼？', 1),
          entry('description', '角色设定', '写下身份、性格和说话方式'),
          entry('first_mes', '开场白（可选）', '新对话开始时，角色先说的话', 4),
          const Divider(),
          RowLink(
            FIcons.slidersHorizontal,
            '更多设定',
            () => setState(() => advanced = !advanced),
            detail: '情景、对话示例、备选开场白与提示词',
            end: Icon(advanced ? FIcons.chevronUp : FIcons.chevronDown),
          ),
          if (advanced) ...[
            const Caption('{{char}} 代表角色，{{user}} 代表你的身份。'),
            entry('personality', '性格', '性格特征'),
            entry('scenario', '情景', '对话发生在哪里？'),
            entry('mes_example', '对话示例', '用 <START> 分隔不同的对话'),
            for (final (i, text) in alternatives.indexed)
              RowLink(
                FIcons.messageCircle,
                text,
                () => alternative(i),
                end: Glyph(
                  FIcons.x,
                  '移除备选开场白',
                  () => setState(() => alternatives.removeAt(i)),
                ),
              ),
            RowLink(FIcons.plus, '添加备选开场白', alternative),
            const SizedBox(height: 14),
            entry('tags', '标签', '用逗号分隔', 1),
            entry('creator_notes', '创作者备注', '仅用于阅读'),
            entry('system_prompt', '角色系统提示词', '在全局提示词之后加入'),
            entry('post_history_instructions', '历史后提示词', '放在最近的对话之后'),
          ],
        ],
      ),
      footer: Primary(
        widget.editing == null ? '创建并聊天' : '保存修改',
        field('name').text.trim().isEmpty ? null : save,
        success: widget.editing == null ? null : '已保存',
        onDone: () => Navigator.pop(context),
      ),
    );
  }
}

class RolePage extends StatelessWidget {
  const RolePage(this.app, this.id, {super.key});
  final Tavern app;
  final String id;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final role = app.roles[id];
      if (role == null) return const Scaffold();
      final chats = app.recent.where((s) => s.members.contains(id)).toList();
      return PageShell(
        '角色卡',
        ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Center(child: Face(app, role, size: 88)),
            const SizedBox(height: 14),
            Center(
              child: Text(
                role.name,
                style: const TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (role.tags.isNotEmpty)
              Center(child: Caption(role.tags.join(' · '))),
            const SizedBox(height: 16),
            if (role.description.isNotEmpty)
              Text(
                role.description,
                style: const TextStyle(fontSize: 16, height: 1.6),
              ),
            if (str(role.fields['creator_notes']).isNotEmpty)
              Caption(str(role.fields['creator_notes'])),
            if (role.openings.isNotEmpty)
              Caption('开场白 · ${role.openings.first}'),
            const SizedBox(height: 20),
            if (chats.isNotEmpty)
              Panel(
                children: [
                  for (final story in chats)
                    RowLink(
                      FIcons.messageCircle,
                      story.title,
                      () => open(context, Room(app, story)),
                      detail:
                          '${story.turns.length} 条消息 · ${shortTime(story.updated)}',
                    ),
                ],
              ),
            const SizedBox(height: 14),
            Panel(
              children: [
                RowLink(FIcons.fileDown, '导入聊天记录', () async {
                  try {
                    final text = await readTextFile(context, '导入 JSONL');
                    if (text == null) return;
                    final story = await app.start([id], transcript: text);
                    if (context.mounted) open(context, Room(app, story));
                  } catch (_) {
                    if (context.mounted) toast(context, '无法导入，请检查单聊 JSONL 文件');
                  }
                }, detail: '单聊 JSONL 文件，会另建一段会话'),
                RowLink(
                  FIcons.share,
                  '导出角色卡',
                  () => exportFile(
                    context,
                    role.name,
                    Cards.write(role),
                    'json',
                    card: role.hasImage
                        ? () async =>
                              portraitCard(role, await app.portrait(role.id))
                        : null,
                  ),
                  detail: role.hasImage ? '带头像的 PNG 或纯文字 JSON' : 'JSON 格式，不含头像',
                ),
              ],
            ),
            const SizedBox(height: 16),
            RowLink(FIcons.trash2, '删除角色卡', () async {
              if (chats.isNotEmpty) {
                toast(context, '请先删除相关会话，或从群聊中移除此角色');
                return;
              }
              if (await confirm(
                context,
                '删除 ${role.name}？',
                '角色资料和头像将从本机移除。',
              )) {
                await app.deleteRole(id);
                if (context.mounted) Navigator.pop(context);
              }
            }, danger: true),
          ],
        ),
        actions: [
          Glyph(
            FIcons.squarePen,
            '编辑角色卡',
            () => open(context, RoleEditor(app, editing: role)),
          ),
        ],
        footer: Primary(chats.isEmpty ? '开始聊天' : '新建会话', () async {
          final story = await app.start([id]);
          if (context.mounted) open(context, Room(app, story));
        }),
      );
    },
  );
}

class GroupEditor extends StatefulWidget {
  const GroupEditor(this.app, {super.key, this.story});
  final Tavern app;
  final Story? story;
  @override
  State<GroupEditor> createState() => _GroupEditorState();
}

class _GroupEditorState extends State<GroupEditor> {
  late final selected = {...?widget.story?.members};
  late final muted = {...?widget.story?.muted};
  late final title = TextEditingController(text: widget.story?.title);
  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final story = widget.story;
    final app = widget.app;
    if (story == null) {
      final group = await app.start(selected.toList(), title: title.text);
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => Room(app, group)),
        );
      }
    } else {
      app.cancel(story);
      if (title.text.trim().isNotEmpty) story.title = title.text.trim();
      story.members
        ..clear()
        ..addAll(selected);
      story.muted
        ..clear()
        ..addAll(muted.intersection(selected));
      await app.save(story, changed: false);
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => PageShell(
    widget.story == null ? '发起群聊' : '群聊成员',
    ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Field(title, '留空使用角色名字', title: '群聊名称'),
        const SizedBox(height: 20),
        const Caption('选择至少两位角色。提及名字时优先由该角色发言，也可以在聊天中指定下一位。'),
        for (final role in widget.app.roles.values)
          RowLink(
            FIcons.userRound,
            role.name,
            () => setState(() {
              if (!selected.add(role.id)) {
                selected.remove(role.id);
                muted.remove(role.id);
              }
            }),
            start: Face(widget.app, role),
            end: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.story != null && selected.contains(role.id))
                  Glyph(
                    muted.contains(role.id) ? FIcons.volumeX : FIcons.volume2,
                    muted.contains(role.id) ? '允许发言' : '暂停发言',
                    () => setState(() {
                      if (!muted.add(role.id)) muted.remove(role.id);
                    }),
                  ),
                Icon(
                  selected.contains(role.id)
                      ? FIcons.circleCheck
                      : FIcons.circle,
                ),
              ],
            ),
          ),
      ],
    ),
    footer: Primary(
      widget.story == null ? '开始群聊' : '保存成员',
      selected.length >= 2 && selected.difference(muted).isNotEmpty
          ? save
          : null,
    ),
  );
}
