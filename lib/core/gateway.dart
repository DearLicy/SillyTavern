import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'library.dart';

class ServiceError implements Exception {
  const ServiceError(this.message);
  final String message;
  @override
  String toString() => message;
}

class Gateway {
  Gateway({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  void close() => _client.close();

  Future<http.StreamedResponse> _send(
    Connection link,
    String key, {
    Json? body,
  }) async {
    if (key.trim().isEmpty) throw const ServiceError('请填写 API Key');
    final req =
        http.Request(
            body == null ? 'GET' : 'POST',
            link.endpoint(models: body == null),
          )
          ..followRedirects = false
          ..headers.addAll({
            if (link.protocol == Protocol.anthropic) ...{
              'x-api-key': key,
              'anthropic-version': '2023-06-01',
            } else
              'Authorization': 'Bearer $key',
            'content-type': 'application/json',
          });
    if (body != null) req.bodyBytes = utf8.encode(jsonEncode(body));
    final response = await _client
        .send(req)
        .timeout(const Duration(seconds: 60));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ServiceError(switch (response.statusCode) {
        401 || 403 => '密钥无效或没有模型权限，请检查连接设置',
        404 => '没有找到接口，请检查供应商地址和协议',
        429 => '请求频繁或额度不足，请稍后再试',
        _ => '供应商返回 HTTP ${response.statusCode}，请检查连接或重试',
      });
    }
    return response;
  }

  Future<List<String>> models(Connection link, String key) async {
    final response = await _send(link, key);
    final json = jsonDecode(
      await response.stream.bytesToString().timeout(
        const Duration(seconds: 25),
      ),
    );
    final items = json is List
        ? json
        : object(json)['data'] ?? object(json)['models'];
    final result = <String>{
      if (items is List)
        for (final item in items)
          item is String
              ? item.trim()
              : str(object(item)['id'] ?? object(item)['name']),
    }..remove('');
    if (result.isEmpty) throw const ServiceError('没有可用的模型，请检查所选接口');
    return result.toList()..sort();
  }

  Stream<String> generate(
    Preferences prefs,
    String key,
    List<Json> history, {
    bool stream = true,
  }) async* {
    final link = prefs.connection;
    final anthropic = link.protocol == Protocol.anthropic;
    final body = {
      'model': link.model,
      'stream': stream,
      if (prefs.temperature != null) 'temperature': prefs.temperature,
      if (anthropic || prefs.maxTokens != null)
        'max_tokens': prefs.maxTokens ?? 4096,
      if (anthropic)
        'system': history
            .where((m) => m['role'] == 'system')
            .map((m) => m['content'])
            .join('\n\n'),
      'messages': anthropic
          ? history.where((m) => m['role'] != 'system').toList()
          : history,
    };
    final response = await _send(link, key, body: body);
    final lines = response.stream
        .timeout(const Duration(seconds: 90))
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    final json = StringBuffer();
    var sawEvent = false;
    var text = '';
    var last = '';
    await for (final line in lines) {
      final trimmed = line.trimLeft();
      if (trimmed.isEmpty ||
          trimmed.startsWith(':') ||
          trimmed.startsWith('event:') ||
          trimmed.startsWith('id:')) {
        continue;
      }
      if (!trimmed.startsWith('data:')) {
        json.writeln(line);
        continue;
      }
      sawEvent = true;
      final payload = trimmed.substring(5).trim();
      if (payload == '[DONE]') break;
      if (payload.isEmpty) continue;
      final chunk = object(jsonDecode(payload));
      if (chunk['type'] == 'message_stop') break;
      final delta = _extract(chunk);
      if (delta.isEmpty) continue;
      if (records(chunk['choices']).firstOrNull?['message'] != null) {
        text = delta;
      } else {
        text += delta;
      }
      final visible = _visible(text);
      if (visible.isNotEmpty && visible != last) {
        yield visible;
        last = visible;
      }
    }
    if (!sawEvent && json.isNotEmpty) {
      final visible = _visible(_extract(object(jsonDecode(json.toString()))));
      if (visible.isNotEmpty) {
        yield visible;
        return;
      }
    }
    if (last.isNotEmpty) return;
    if (stream) {
      yield* generate(prefs, key, history, stream: false);
    } else {
      throw const ServiceError('模型没有返回正文，请重试或更换模型');
    }
  }

  String _visible(String raw) => raw
      .replaceAll(
        RegExp(r'<think>[\s\S]*?(?:</think>|$)', caseSensitive: false),
        '',
      )
      .replaceFirst(RegExp(r'<(?:t(?:h(?:i(?:n(?:k)?)?)?)?)?$'), '')
      .trim();

  String _extract(Json row) {
    if (row['error'] != null || row['type'] == 'error') {
      throw const ServiceError('供应商拒绝了本次请求，请检查模型和额度');
    }
    final choice = records(row['choices']).firstOrNull ?? {};
    final content =
        object(choice['delta'])['content'] ??
        object(choice['message'])['content'] ??
        choice['text'] ??
        object(row['delta'])['text'] ??
        row['content'] ??
        row['output_text'];
    if (content is String) return content;
    return records(content)
        .where((c) => ['text', 'output_text', null].contains(c['type']))
        .map((c) => c['text'] is String ? c['text'] as String : '')
        .join();
  }
}

String failure(Object error) => switch (error) {
  ServiceError() => error.message,
  TimeoutException() => '连接超时，请检查网络或重试',
  FormatException() => '地址或返回格式有误，请确认接口支持所选协议',
  _ => '无法连接，请检查网络与接口地址。',
};
