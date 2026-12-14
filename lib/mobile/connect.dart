import 'package:flutter/material.dart';
import '../core/library.dart';
import '../core/tavern.dart';
import '../core/gateway.dart';
import 'kit.dart';

class Connect extends StatefulWidget {
  const Connect(this.app, {super.key});
  final Tavern app;
  @override
  State<Connect> createState() => _ConnectState();
}

class _ConnectState extends State<Connect> {
  late final saved = widget.app.prefs.connection;
  late final base = TextEditingController(text: saved.base);
  final key = TextEditingController();
  late int option = saved.protocol == Protocol.anthropic
      ? 2
      : saved.base == 'https://api.deepseek.com'
      ? 0
      : 1;
  late String model = widget.app.hasKey ? saved.model : '';
  List<String> choices = [];
  String? error;
  bool show = false;
  int revision = 0;
  Connection get link => Connection(
    base: base.text.trim(),
    model: model,
    protocol: option == 2 ? Protocol.anthropic : Protocol.openai,
  );

  @override
  void dispose() {
    base.dispose();
    key.dispose();
    super.dispose();
  }

  void clear() {
    setState(() {
      revision++;
      choices = [];
      model = '';
      error = null;
    });
  }

  Future<void> pick() async {
    final current = revision;
    try {
      FocusManager.instance.primaryFocus?.unfocus();
      if (choices.isEmpty) {
        final items = await widget.app.models(link, key.text);
        if (!mounted || current != revision) return;
        if (items.isEmpty) throw const ServiceError('未找到可用模型');
        setState(() {
          choices = items;
          error = null;
        });
      }
      final value = choices.length == 1
          ? choices.first
          : await sheet<String>(context, '选择聊天模型', (_) => _Models(choices));
      if (mounted && current == revision && value != null) {
        setState(() => model = value);
      }
    } catch (e) {
      if (mounted && current == revision) setState(() => error = failure(e));
    }
  }

  Future<void> save() async {
    await widget.app.connect(link, key.text);
  }

  @override
  Widget build(BuildContext context) => PageShell(
    '连接模型',
    ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        const Text(
          '选择服务商',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
        Segments(const ['DeepSeek', '兼容接口', 'Anthropic'], option, (i) {
          if (i == option) return;
          option = i;
          base.text = [
            'https://api.deepseek.com',
            '',
            'https://api.anthropic.com',
          ][i];
          key.clear();
          clear();
        }),
        if (option == 0)
          const Caption('使用 DeepSeek 官方接口。你可以在服务商控制台创建密钥。')
        else ...[
          const SizedBox(height: 20),
          Field(
            base,
            'https://…/v1',
            title: option == 1 ? 'OpenAI 兼容地址' : 'Anthropic 地址',
            keyboard: TextInputType.url,
            changed: (_) {
              key.clear();
              clear();
            },
          ),
        ],
        const SizedBox(height: 18),
        Field(
          key,
          widget.app.hasKey &&
                  base.text == saved.base &&
                  link.protocol == saved.protocol
              ? '留空沿用已保存的密钥'
              : '粘贴服务商提供的密钥',
          title: 'API Key',
          secret: !show,
          changed: (_) => clear(),
          trailing: Glyph(
            show ? FIcons.eyeOff : FIcons.eye,
            '显示或隐藏密钥',
            () => setState(() => show = !show),
          ),
        ),
        const Caption('密钥保存在系统安全存储中。聊天请求直接发给所选服务商。'),
        const SizedBox(height: 12),
        Primary(
          model.isEmpty ? '获取模型' : '更换模型',
          pick,
          outline: true,
          icon: FIcons.chevronsUpDown,
        ),
        if (model.isNotEmpty)
          RowLink(FIcons.circleCheck, model, pick, detail: '当前选择'),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(error!, style: TextStyle(color: context.colors.error)),
          ),
        if (widget.app.hasKey)
          RowLink(FIcons.unplug, '断开并清除密钥', () async {
            if (await confirm(context, '删除已保存的密钥？', '会话和角色卡保留。')) {
              await widget.app.disconnect();
              key.clear();
              clear();
            }
          }, danger: true),
      ],
    ),
    footer: Primary(
      '保存连接',
      model.isEmpty ? null : save,
      success: '已保存',
      onDone: () => Navigator.pop(context, true),
    ),
  );
}

class _Models extends StatefulWidget {
  const _Models(this.items);
  final List<String> items;
  @override
  State<_Models> createState() => _ModelsState();
}

class _ModelsState extends State<_Models> {
  final search = TextEditingController();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items
        .where(
          (m) => m.toLowerCase().contains(search.text.trim().toLowerCase()),
        )
        .toList();
    return Column(
      children: [
        if (widget.items.length > 6)
          Field(search, '搜索模型', changed: (_) => setState(() {})),
        if (items.isEmpty) const Caption('没有匹配的模型'),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .42,
          ),
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: items.length,
            itemBuilder: (_, i) => RowLink(
              FIcons.orbit,
              items[i],
              () => Navigator.pop(context, items[i]),
            ),
          ),
        ),
      ],
    );
  }
}
