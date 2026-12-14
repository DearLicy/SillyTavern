import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show compute;
import '../core/cards.dart';
import '../core/library.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'kit.dart';

Future<Uint8List?> readDocument() async {
  final file = await openFile();
  if (file == null) return null;
  if (await file.length() > 16 * 1024 * 1024) {
    throw const FormatException('文件不能超过 16 MB');
  }
  return file.readAsBytes();
}

Future<String?> readTextFile(BuildContext context, String title) async {
  final file = await sheet<bool>(
    context,
    title,
    (ctx) => Column(
      children: [
        RowLink(FIcons.folderOpen, '从文件选择', () => Navigator.pop(ctx, true)),
        RowLink(FIcons.clipboard, '粘贴文本', () => Navigator.pop(ctx, false)),
      ],
    ),
  );
  if (file == null || !context.mounted) return null;
  if (!file) return ask(context, title, hint: '粘贴文件内容', lines: 7);
  final bytes = await readDocument();
  return bytes == null ? null : utf8.decode(bytes);
}

Future<void> exportFile(
  BuildContext context,
  String title,
  String data,
  String extension, {
  Future<Uint8List?> Function()? card,
}) async {
  final name = title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  final box = context.findRenderObject() as RenderBox;
  final bounds = box.localToGlobal(Offset.zero) & box.size;
  final copy = await sheet<int>(
    context,
    card == null ? '导出 $extension' : '导出角色卡',
    (ctx) => Column(
      children: [
        if (card != null)
          RowLink(
            FIcons.image,
            '带头像的 PNG 角色卡',
            () => Navigator.pop(ctx, 2),
            detail: '包含角色设定，分享时请选择原图',
          ),
        RowLink(
          FIcons.share,
          card == null ? '分享或保存文件' : '仅导出 JSON 设定',
          () => Navigator.pop(ctx, 0),
          detail: '$name.$extension',
        ),
        RowLink(FIcons.copy, '复制文本', () => Navigator.pop(ctx, 1)),
      ],
    ),
  );
  if (copy == null || !context.mounted) return;
  try {
    if (copy == 1) {
      await Clipboard.setData(ClipboardData(text: data));
      if (context.mounted) toast(context, '已复制');
    } else {
      final png = copy == 2 ? await card!() : null;
      if (copy == 2 && png == null) throw const FormatException();
      if (!context.mounted) return;
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              png ?? utf8.encode(data),
              mimeType: png != null
                  ? 'image/png'
                  : extension == 'json'
                  ? 'application/json'
                  : 'text/plain',
            ),
          ],
          fileNameOverrides: ['$name.${png == null ? extension : 'png'}'],
          sharePositionOrigin: bounds,
        ),
      );
    }
  } catch (_) {
    if (context.mounted) {
      toast(context, copy == 2 ? '无法导出头像，请尝试 JSON 格式' : '设备无法分享此文件，可以选择复制文本');
    }
  }
}

Uint8List _encodeCard((Role, Uint8List) args) =>
    Cards.writePng(args.$1, args.$2);

Future<Uint8List?> portraitCard(Role role, Uint8List? original) async {
  if (original == null) return null;
  final codec = await ui.instantiateImageCodec(
    original,
    targetWidth: 1200,
    allowUpscaling: false,
  );
  try {
    final frame = await codec.getNextFrame();
    try {
      final raster = await frame.image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      if (raster == null) return null;
      return compute(_encodeCard, (role, Uint8List.sublistView(raster)));
    } finally {
      frame.image.dispose();
    }
  } finally {
    codec.dispose();
  }
}
