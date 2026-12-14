import 'dart:convert';
import 'dart:typed_data';
import 'library.dart';

/// Decode the text chunks of a PNG without rasterizing the portrait or
/// executing any card extension. Prefer ccv3 when both versions exist.
class Cards {
  static const signature = [137, 80, 78, 71, 13, 10, 26, 10];
  static Json readPng(Uint8List bytes) {
    if (bytes.length > 16 * 1024 * 1024 ||
        bytes.length < 20 ||
        !signature.asMap().entries.every((e) => bytes[e.key] == e.value)) {
      throw const FormatException('请选择原始 PNG 角色卡');
    }
    final data = ByteData.sublistView(bytes);
    Json? result;
    for (int i = 8; i + 12 <= bytes.length;) {
      final size = data.getUint32(i);
      final end = i + 8 + size;
      if (end + 4 > bytes.length) throw const FormatException('PNG 文件不完整');
      final type = ascii.decode(
        bytes.sublist(i + 4, i + 8),
        allowInvalid: true,
      );
      if (type == 'tEXt' && size <= 4 * 1024 * 1024) {
        final chunk = latin1.decode(bytes.sublist(i + 8, end));
        final split = chunk.indexOf('\x00');
        final key = split > 0 ? chunk.substring(0, split).toLowerCase() : '';
        if (key == 'chara' || key == 'ccv3') {
          try {
            final card = readText(
              utf8.decode(base64.decode(chunk.substring(split + 1).trim())),
            );
            if (key == 'ccv3') return card;
            result = card;
          } on FormatException {
            /* Another chunk may contain the compatible card. */
          }
        }
      }
      if (type == 'IEND') break;
      i = end + 4;
    }
    if (result == null) throw const FormatException('图片里没有角色卡数据，请使用原图或导入 JSON');
    return result;
  }

  static Json readText(String source) {
    if (source.length > 3 * 1024 * 1024) throw const FormatException('角色卡过大');
    final raw = object(jsonDecode(source));
    final fields = raw['data'] is Json ? object(raw['data']) : raw;
    if (str(fields['name']).isEmpty) throw const FormatException('角色卡缺少名字');
    return fields;
  }

  static String write(Role role) => const JsonEncoder.withIndent('  ').convert({
    'spec': 'chara_card_v2',
    'spec_version': '2.0',
    'data': {
      for (final key in [
        'name',
        'description',
        'personality',
        'scenario',
        'first_mes',
        'mes_example',
        'creator_notes',
        'system_prompt',
        'post_history_instructions',
        'creator',
        'character_version',
      ])
        key: '',
      'tags': [],
      'alternate_greetings': [],
      'extensions': {},
      ...role.fields,
    },
  });

  static final _crcTable = List<int>.generate(256, (i) {
    for (int b = 0; b < 8; b++) {
      i = (i >>> 1) ^ (i.isOdd ? 0xedb88320 : 0);
    }
    return i;
  });

  /// The portrait supplied here has just been re-encoded by the platform.
  /// Preserve only the image, never old card text or camera metadata.
  static Uint8List writePng(Role role, Uint8List png) {
    if (png.length < 33 ||
        !signature.asMap().entries.every((e) => png[e.key] == e.value)) {
      throw const FormatException('无效的头像');
    }
    final output = BytesBuilder(copy: false)..add(signature);
    final raw = ByteData.sublistView(png);
    Uint8List number(int value) =>
        (ByteData(4)..setUint32(0, value)).buffer.asUint8List();
    void addCard(String key, Json json) {
      final chunk = ascii.encode(
        'tEXt$key\x00${base64.encode(utf8.encode(jsonEncode(json)))}',
      );
      if (chunk.length - 4 > 4 * 1024 * 1024) {
        throw const FormatException('角色卡过大');
      }
      int crc = 0xffffffff;
      for (final byte in chunk) {
        crc = (crc >>> 8) ^ _crcTable[(crc ^ byte) & 255];
      }
      output
        ..add(number(chunk.length - 4))
        ..add(chunk)
        ..add(number(crc ^ 0xffffffff));
    }

    bool hasData = false;
    for (int i = 8; i + 12 <= png.length;) {
      final end = i + raw.getUint32(i) + 12;
      if (end > png.length) break;
      final tag = ascii.decode(png.sublist(i + 4, i + 8));
      if (tag == 'IEND' && hasData) {
        final v2 = object(jsonDecode(write(role)));
        addCard('chara', v2);
        addCard('ccv3', {
          ...v2,
          'spec': 'chara_card_v3',
          'spec_version': '3.0',
        });
        output.add(Uint8List.sublistView(png, i, end));
        if (output.length > 16 * 1024 * 1024) {
          throw const FormatException('角色卡过大');
        }
        return output.takeBytes();
      }
      if (tag == 'IDAT') hasData = true;
      if (!const ['tEXt', 'zTXt', 'iTXt', 'eXIf'].contains(tag)) {
        output.add(Uint8List.sublistView(png, i, end));
      }
      i = end;
    }
    throw const FormatException('头像不完整');
  }

  static List<Json> world(dynamic book) {
    final entries = object(book)['entries'];
    return records(entries is Map ? entries.values.toList() : entries);
  }

  static List<Turn> readChat(String source, Role role, Persona persona) {
    final result = <Turn>[];
    for (final line in const LineSplitter().convert(source)) {
      if (line.trim().isEmpty) continue;
      final row = object(jsonDecode(line));
      if (row['is_system'] == true || str(row['mes']).isEmpty) continue;
      final user = row['is_user'] == true;
      final raw = row['swipes'];
      final options = !user && raw is List ? raw.map(str).toList() : <String>[];
      final current = str(row['mes']);
      final index = row['swipe_id'];
      if (index is int && index >= 0 && index < options.length) {
        options[index] = current;
      }
      final variants = {
        ...options.where((v) => v.isNotEmpty),
        current,
      }.toList();
      final name = str(row['name']);
      result.add(
        Turn(
          [
            for (final text in variants)
              Choice(
                text,
                user ? persona.id : role.id,
                name.isNotEmpty
                    ? name
                    : user
                    ? persona.name
                    : role.name,
              ),
          ],
          user: user,
          selected: variants.indexOf(current),
          time: DateTime.tryParse(
            str(row['send_date']),
          )?.millisecondsSinceEpoch,
        ),
      );
    }
    if (result.isEmpty) throw const FormatException('没有找到可导入的聊天消息');
    return result;
  }

  static String chat(Story story, String character, String user) => [
    jsonEncode({
      'user_name': user,
      'character_name': character,
      'chat_metadata': {},
    }),
    for (final turn in story.turns)
      jsonEncode({
        'name': turn.current.name,
        'is_user': turn.user,
        'is_system': false,
        'send_date': DateTime.fromMillisecondsSinceEpoch(
          turn.time,
        ).toUtc().toIso8601String(),
        'mes': turn.current.text,
        if (!turn.user) ...{
          'swipes': turn.choices.map((c) => c.text).toList(),
          'swipe_id': turn.selected,
        },
      }),
  ].join('\n');
}
