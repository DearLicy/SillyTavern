import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:uuid/uuid.dart';

import '../../application/app_controller.dart';
import '../../domain/models.dart';
import '../../domain/quick_reply.dart';
import '../components/dt_controls.dart';
import '../components/dt_detail_page.dart';
import '../components/dt_edit_sheet.dart';
import '../components/dt_input.dart';
import '../theme/dt_theme.dart';

enum _QuickReplyAction { moveUp, moveDown, delete }

class QuickRepliesPage extends ConsumerStatefulWidget {
  const QuickRepliesPage({super.key});

  @override
  ConsumerState<QuickRepliesPage> createState() => _QuickRepliesPageState();
}

class _QuickRepliesPageState extends ConsumerState<QuickRepliesPage> {
  String? _selectedSetId;
  bool _saving = false;

  QuickReplySet? _selected(QuickReplyConfig config) {
    final explicit = config.sets
        .where((set) => set.id == _selectedSetId)
        .firstOrNull;
    return explicit ?? config.activeSet;
  }

  List<QuickReplyItem> _ordered(QuickReplySet set) =>
      [...set.items]..sort((a, b) => a.order.compareTo(b.order));

  Future<void> _persist(QuickReplySet set) async {
    if (_saving) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(appControllerProvider.notifier).saveQuickReplySet(set);
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            error is ArgumentError ? '${error.message}' : '快速回复保存失败：$error',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _createSet() async {
    var name = '';
    final confirmed = await showDtEditSheet(
      context: context,
      title: '新建快速回复集合',
      description: '集合用于把同一场景或角色常用的回复分组。不会创建任何演示内容。',
      actionLabel: '创建集合',
      initialText: '',
      onSubmit: (value) async => name = value,
    );
    if (confirmed != true || !mounted) return;
    try {
      final set = await ref
          .read(appControllerProvider.notifier)
          .createQuickReplySet(name);
      if (mounted) setState(() => _selectedSetId = set.id);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('创建失败：$error')));
      }
    }
  }

  Future<void> _renameSet(QuickReplySet set) async {
    var name = set.name;
    final confirmed = await showDtEditSheet(
      context: context,
      title: '重命名集合',
      description: '名称只用于本机整理，不会修改快捷回复内容。',
      actionLabel: '保存名称',
      initialText: set.name,
      onSubmit: (value) async => name = value,
    );
    if (confirmed != true || !mounted) return;
    await _persist(set.copyWith(name: name));
  }

  Future<void> _deleteSet(QuickReplySet set) async {
    final confirmed = await showDtEditSheet(
      context: context,
      title: '删除“${set.name}”？',
      description: '只删除这个快速回复集合，不影响角色卡、世界书或聊天记录。',
      actionLabel: '删除集合',
      danger: true,
      onSubmit: (_) async {},
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(appControllerProvider.notifier)
          .deleteQuickReplySet(set.id);
      if (mounted) setState(() => _selectedSetId = null);
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('删除失败：$error')));
    }
  }

  Future<void> _import() async {
    final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
    final initial = clipboard?.text?.trim() ?? '';
    if (!mounted) return;
    List<QuickReplySet> imported = const [];
    final confirmed = await showDtEditSheet(
      context: context,
      title: '导入 SillyTavern 快速回复',
      description: '粘贴 Quick Reply Set v2 JSON。导入会新增集合并保留未知命令文本，但这些命令不会被执行。',
      actionLabel: '导入集合',
      initialText: initial,
      onSubmit: (value) async {
        imported = await ref
            .read(appControllerProvider.notifier)
            .importQuickReplySets(value);
      },
    );
    if (confirmed == true && mounted && imported.isNotEmpty) {
      setState(() => _selectedSetId = imported.first.id);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('已导入 ${imported.length} 个快速回复集合')));
    }
  }

  Future<void> _export(QuickReplySet set) async {
    try {
      final json = ref
          .read(appControllerProvider.notifier)
          .exportQuickReplySet(set.id);
      await Clipboard.setData(ClipboardData(text: json));
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('快速回复 JSON 已复制')));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('导出失败：$error')));
      }
    }
  }

  Future<void> _editItem(QuickReplySet set, [QuickReplyItem? item]) async {
    final result = await Navigator.of(context).push<QuickReplyItem>(
      MaterialPageRoute<QuickReplyItem>(
        builder: (_) => QuickReplyItemEditorPage(
          existing: item,
          nextOrder: set.items.length,
        ),
      ),
    );
    if (result == null || !mounted) return;
    final items = [...set.items];
    final index = items.indexWhere((entry) => entry.id == result.id);
    if (index < 0) {
      items.add(result);
    } else {
      items[index] = result;
    }
    await _persist(set.copyWith(items: items));
  }

  Future<void> _toggleItem(QuickReplySet set, QuickReplyItem item, bool value) {
    return _persist(
      set.copyWith(
        items: [
          for (final entry in set.items)
            entry.id == item.id ? entry.copyWith(enabled: value) : entry,
        ],
      ),
    );
  }

  Future<void> _moveItem(QuickReplySet set, QuickReplyItem item, int delta) {
    final items = _ordered(set);
    final index = items.indexWhere((entry) => entry.id == item.id);
    final target = index + delta;
    if (index < 0 || target < 0 || target >= items.length) {
      return Future<void>.value();
    }
    final moved = items.removeAt(index);
    items.insert(target, moved);
    return _persist(
      set.copyWith(
        items: [
          for (var position = 0; position < items.length; position++)
            items[position].copyWith(order: position),
        ],
      ),
    );
  }

  Future<void> _deleteItem(QuickReplySet set, QuickReplyItem item) async {
    final confirmed = await showDtEditSheet(
      context: context,
      title: '删除“${item.label}”？',
      description: '只删除这一条快捷回复，不会删除聊天消息。',
      actionLabel: '删除快捷回复',
      danger: true,
      onSubmit: (_) async {},
    );
    if (confirmed != true || !mounted) return;
    await _persist(
      set.copyWith(
        items: set.items.where((entry) => entry.id != item.id).toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(appControllerProvider).data.settings.quickReplies;
    final set = _selected(config);
    return DtDetailPage(
      title: '快速回复',
      subtitle: 'SillyTavern Quick Replies · 声明式安全命令',
      actions: [
        DtIconButton(
          icon: Icons.download_outlined,
          tooltip: '导入快速回复 JSON',
          onTap: _saving ? null : _import,
        ),
        DtIconButton(
          icon: Icons.add_rounded,
          tooltip: '新建快速回复集合',
          onTap: _saving ? null : _createSet,
        ),
      ],
      child: set == null
          ? DtEmptyState(
              icon: Icons.quickreply_outlined,
              title: '还没有快速回复',
              body:
                  '创建自己的回复集合，或从 SillyTavern 导入 Quick Reply Set v2 JSON。应用不会内置示例。',
              action: DtButton(
                label: '创建第一个集合',
                fullWidth: false,
                onPressed: _createSet,
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
              children: [
                DtSurface(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      DtSettingRow(
                        icon: Icons.layers_outlined,
                        title: '当前集合',
                        subtitle: '${config.sets.length} 个集合 · 聊天输入栏显示当前集合',
                        trailing: SizedBox(
                          width: 155,
                          child: FSelect<String>(
                            key: ValueKey('quick-reply-set-${set.id}'),
                            items: {
                              for (final entry in config.sets)
                                entry.name: entry.id,
                            },
                            initialValue: set.id,
                            onChange: (value) {
                              if (value == null) return;
                              setState(() => _selectedSetId = value);
                              ref
                                  .read(appControllerProvider.notifier)
                                  .selectQuickReplySet(value);
                            },
                          ),
                        ),
                      ),
                      const Divider(indent: 62),
                      Row(
                        children: [
                          Expanded(
                            child: DtActionButton.icon(
                              onPressed: _saving ? null : () => _renameSet(set),
                              icon: const Icon(Icons.edit_outlined, size: 17),
                              label: const Text('重命名'),
                            ),
                          ),
                          Expanded(
                            child: DtActionButton.icon(
                              onPressed: _saving ? null : () => _export(set),
                              icon: const Icon(
                                Icons.ios_share_outlined,
                                size: 17,
                              ),
                              label: const Text('导出'),
                            ),
                          ),
                          Expanded(
                            child: DtActionButton.icon(
                              onPressed: _saving ? null : () => _deleteSet(set),
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 17,
                              ),
                              label: const Text('删除'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                DtSurface(
                  level: DtSurfaceLevel.tinted,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.shield_outlined, size: 18),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          '支持纯文本、/insert、/input 与 /send。其他 Slash Command 会保留但不执行，也不会运行 JavaScript。',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.55,
                            color:
                                Theme.of(context).brightness == Brightness.dark
                                ? const Color(0xFFB4ADA2)
                                : DtColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '回复条目',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      '${set.items.length} 条',
                      style: const TextStyle(
                        fontSize: 12,
                        color: DtColors.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    DtActionButton.icon(
                      onPressed: _saving ? null : () => _editItem(set),
                      primary: true,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('新增'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (set.items.isEmpty)
                  DtEmptyState(
                    icon: Icons.quickreply_outlined,
                    title: '这个集合还是空的',
                    body: '添加常用语句，聊天时会在输入栏上方显示为快捷按钮。',
                    action: DtButton(
                      label: '新增快捷回复',
                      fullWidth: false,
                      onPressed: () => _editItem(set),
                    ),
                  )
                else
                  for (final item in _ordered(set)) ...[
                    _QuickReplyItemCard(
                      item: item,
                      enabled: !_saving,
                      onEdit: () => _editItem(set, item),
                      onToggle: (value) => _toggleItem(set, item, value),
                      onAction: (action) {
                        switch (action) {
                          case _QuickReplyAction.moveUp:
                            _moveItem(set, item, -1);
                          case _QuickReplyAction.moveDown:
                            _moveItem(set, item, 1);
                          case _QuickReplyAction.delete:
                            _deleteItem(set, item);
                        }
                      },
                    ),
                    const SizedBox(height: 8),
                  ],
              ],
            ),
    );
  }
}

class _QuickReplyItemCard extends StatelessWidget {
  const _QuickReplyItemCard({
    required this.item,
    required this.enabled,
    required this.onEdit,
    required this.onToggle,
    required this.onAction,
  });

  final QuickReplyItem item;
  final bool enabled;
  final VoidCallback onEdit;
  final ValueChanged<bool> onToggle;
  final ValueChanged<_QuickReplyAction> onAction;

  @override
  Widget build(BuildContext context) {
    final command = QuickReplyCommand.parse(item.message);
    final mode = switch (command.mode) {
      QuickReplyMode.insert => '插入输入框',
      QuickReplyMode.replace => '替换草稿',
      QuickReplyMode.send => '立即发送',
      QuickReplyMode.unsupported => '命令未执行',
    };
    final preview = command.supported ? command.text : item.message;
    return DtSurface(
      onTap: onEdit,
      padding: const EdgeInsets.fromLTRB(13, 11, 7, 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: DtColors.brand.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              command.mode == QuickReplyMode.unsupported
                  ? Icons.code_off_rounded
                  : Icons.bolt_rounded,
              color: command.mode == QuickReplyMode.unsupported
                  ? DtColors.coral
                  : DtColors.brand,
              size: 19,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$mode · ${preview.replaceAll(RegExp(r'\s+'), ' ')}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.4,
                    color: Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFF9B9388)
                        : DtColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: FSwitch(
              value: item.enabled,
              onChange: enabled ? onToggle : null,
            ),
          ),
          PopupMenuButton<_QuickReplyAction>(
            enabled: enabled,
            tooltip: '快捷回复操作',
            onSelected: onAction,
            itemBuilder: (_) => const [
              PopupMenuItem(value: _QuickReplyAction.moveUp, child: Text('上移')),
              PopupMenuItem(
                value: _QuickReplyAction.moveDown,
                child: Text('下移'),
              ),
              PopupMenuDivider(),
              PopupMenuItem(value: _QuickReplyAction.delete, child: Text('删除')),
            ],
            icon: const Icon(Icons.more_horiz_rounded, size: 20),
          ),
        ],
      ),
    );
  }
}

class QuickReplyItemEditorPage extends StatefulWidget {
  const QuickReplyItemEditorPage({
    super.key,
    this.existing,
    required this.nextOrder,
  });

  final QuickReplyItem? existing;
  final int nextOrder;

  @override
  State<QuickReplyItemEditorPage> createState() =>
      _QuickReplyItemEditorPageState();
}

class _QuickReplyItemEditorPageState extends State<QuickReplyItemEditorPage> {
  late final TextEditingController _label;
  late final TextEditingController _content;
  late final TextEditingController _title;
  late QuickReplyMode _mode;
  late bool _enabled;
  late final bool _unsupported;

  @override
  void initState() {
    super.initState();
    final raw = widget.existing?.message ?? '';
    final parsed = QuickReplyCommand.parse(raw);
    _unsupported = parsed.mode == QuickReplyMode.unsupported;
    _mode = _unsupported ? QuickReplyMode.insert : parsed.mode;
    _label = TextEditingController(text: widget.existing?.label ?? '');
    _content = TextEditingController(text: parsed.text);
    _title = TextEditingController(text: widget.existing?.title ?? '');
    _enabled = widget.existing?.enabled ?? true;
  }

  @override
  void dispose() {
    _label.dispose();
    _content.dispose();
    _title.dispose();
    super.dispose();
  }

  void _save() {
    if (_label.text.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('请填写按钮名称')));
      return;
    }
    if (_label.text.trim().length > 120) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('按钮名称不能超过 120 个字符')));
      return;
    }
    if (_content.text.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('请填写回复内容')));
      return;
    }
    if (_content.text.trim().length > 20000) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('回复内容不能超过 20000 个字符')));
      return;
    }
    if (_title.text.trim().length > 240) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('说明不能超过 240 个字符')));
      return;
    }
    Navigator.of(context).pop(
      QuickReplyItem(
        id: widget.existing?.id ?? 'qri_${const Uuid().v4()}',
        label: _label.text.trim(),
        message: QuickReplyCommand.encode(_mode, _content.text),
        title: _title.text.trim(),
        enabled: _enabled,
        order: widget.existing?.order ?? widget.nextOrder,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DtDetailPage(
      title: widget.existing == null ? '新增快捷回复' : '编辑快捷回复',
      subtitle: '输入栏操作，不执行任意脚本',
      bottom: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: DtButton(
            label: '保存快捷回复',
            successText: '已保存',
            onPressed: _save,
          ),
        ),
      ),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_unsupported) ...[
            DtSurface(
              level: DtSurfaceLevel.tinted,
              child: const Text(
                '这条导入内容包含未支持的 Slash Command。保存后会作为普通插入文本处理，绝不执行原命令。',
                style: TextStyle(fontSize: 12.5, height: 1.55),
              ),
            ),
            const SizedBox(height: 12),
          ],
          DtSurface(
            child: Column(
              children: [
                DtTextField(
                  controller: _label,
                  decoration: const InputDecoration(
                    labelText: '按钮名称',
                    hintText: '例如：继续、环境描写、发送照片',
                  ),
                ),
                const SizedBox(height: 12),
                DtTextField(
                  controller: _content,
                  minLines: 5,
                  maxLines: 12,
                  decoration: const InputDecoration(
                    labelText: '回复内容',
                    hintText: '支持 {{char}}、{{user}} 与聊天变量宏',
                  ),
                ),
                const SizedBox(height: 12),
                DtTextField(
                  controller: _title,
                  decoration: const InputDecoration(
                    labelText: '说明（可选）',
                    hintText: '长按或悬停时显示，不发送给模型',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          DtSurface(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                DtSettingRow(
                  icon: Icons.touch_app_outlined,
                  title: '点击行为',
                  subtitle: switch (_mode) {
                    QuickReplyMode.send => '立即作为用户消息发送',
                    QuickReplyMode.replace => '替换当前输入草稿',
                    _ => '插入到当前光标位置',
                  },
                  trailing: SizedBox(
                    width: 142,
                    child: FSelect<QuickReplyMode>(
                      items: const {
                        '插入输入框': QuickReplyMode.insert,
                        '替换草稿': QuickReplyMode.replace,
                        '立即发送': QuickReplyMode.send,
                      },
                      initialValue: _mode,
                      onChange: (value) {
                        if (value != null) setState(() => _mode = value);
                      },
                    ),
                  ),
                ),
                const Divider(indent: 62),
                DtSettingRow(
                  icon: Icons.toggle_on_outlined,
                  title: '在聊天输入栏显示',
                  trailing: FSwitch(
                    value: _enabled,
                    onChange: (value) => setState(() => _enabled = value),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
