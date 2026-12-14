import 'cards.dart';
import 'library.dart';

Json part(String role, String text) => {'role': role, 'content': text};

List<Json> compose(
  Preferences prefs,
  Story story,
  Map<String, Role> roles,
  Role actor, {
  bool regenerate = false,
  bool continuation = false,
}) {
  final user = prefs.persona(story.personaId);
  final history = story.turns
      .take(story.turns.length - (regenerate ? 1 : 0))
      .toList();
  final scan = history.reversed
      .take(6)
      .map((m) => m.current.text)
      .join('\n')
      .toLowerCase();
  final entries = [
    ...prefs.lore,
    ...Cards.world(actor.fields['character_book']),
  ];
  final matched = entries.where((entry) {
    if (entry['enabled'] == false || entry['disable'] == true) return false;
    if (entry['constant'] == true) return true;
    final keys = strings(entry['keys'] ?? entry['key']);
    if (!keys.any((k) => scan.contains(k.toLowerCase()))) return false;
    final extra = strings(entry['secondary_keys'] ?? entry['keysecondary']);
    return entry['selective'] != true ||
        extra.isEmpty ||
        extra.any((k) => scan.contains(k.toLowerCase()));
  }).toList();
  int order(Json row) =>
      int.tryParse('${row['insertion_order'] ?? row['order']}') ?? 100;
  matched.sort((a, b) => order(a).compareTo(order(b)));
  String render(String text) => actor.render(text, user.name);
  final system = [
    '扮演 ${actor.name}，与 ${user.name} 继续对话。只写你的角色，不代替用户发言。尊重用户的边界和停止要求。',
    if (story.group)
      '参与角色：${story.members.map((id) => roles[id]?.name).join('、')}。本轮只由 ${actor.name} 发言，不添加名字前缀。',
    prefs.prompt,
    for (final key in [
      'system_prompt',
      'description',
      'personality',
      'scenario',
      'mes_example',
    ])
      str(actor.fields[key]),
    if (user.description.isNotEmpty) '用户设定：${user.description}',
    for (final entry in matched.take(32)) str(entry['content']),
    if (story.facts.isNotEmpty) '固定记忆：\n${story.facts.join('\n')}',
    if (story.memo.isNotEmpty) '前文摘要：${story.memo}',
  ].where((s) => s.trim().isNotEmpty).map(render).join('\n\n');
  final recent = history
      .skip(story.summarized)
      .toList()
      .reversed
      .take(40)
      .toList()
      .reversed;
  return [
    part('system', system),
    for (final turn in recent)
      part(
        turn.user ? 'user' : 'assistant',
        story.group && !turn.user
            ? '${turn.current.name}：${turn.current.text}'
            : turn.current.text,
      ),
    if (story.note.isNotEmpty) part('system', '作者注记：${render(story.note)}'),
    if (str(actor.fields['post_history_instructions']).isNotEmpty)
      part('system', render(str(actor.fields['post_history_instructions']))),
    if (continuation) part('user', '请从上次停下的地方自然续写，不要重复已有内容。'),
  ];
}
