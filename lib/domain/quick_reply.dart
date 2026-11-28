enum QuickReplyMode { insert, replace, send, unsupported }

/// Parses the safe, declarative subset of SillyTavern Quick Reply messages.
///
/// Supported commands:
///   plain text / /insert text -> insert at the caret
///   /input text             -> replace the composer draft
///   /send text              -> send immediately
///
/// Every other slash command is retained for compatibility but is never
/// executed by the mobile client.
class QuickReplyCommand {
  const QuickReplyCommand({
    required this.mode,
    required this.text,
    this.command = '',
  });

  final QuickReplyMode mode;
  final String text;
  final String command;

  bool get supported => mode != QuickReplyMode.unsupported;

  static final RegExp _commandPattern = RegExp(
    r'^/([A-Za-z0-9_-]+)(?:\s+([\s\S]*))?$',
  );

  static QuickReplyCommand parse(String message) {
    final source = message.trim();
    if (!source.startsWith('/')) {
      return QuickReplyCommand(mode: QuickReplyMode.insert, text: message);
    }
    final match = _commandPattern.firstMatch(source);
    if (match == null) {
      return QuickReplyCommand(mode: QuickReplyMode.insert, text: message);
    }
    final command = (match.group(1) ?? '').toLowerCase();
    final payload = match.group(2) ?? '';
    final mode = switch (command) {
      'insert' => QuickReplyMode.insert,
      'input' || 'replace' => QuickReplyMode.replace,
      'send' => QuickReplyMode.send,
      _ => QuickReplyMode.unsupported,
    };
    return QuickReplyCommand(mode: mode, text: payload, command: command);
  }

  static String encode(QuickReplyMode mode, String text) {
    final payload = text.trim();
    return switch (mode) {
      QuickReplyMode.send => '/send $payload',
      QuickReplyMode.replace => '/input $payload',
      QuickReplyMode.insert =>
        payload.startsWith('/') ? '/insert $payload' : payload,
      QuickReplyMode.unsupported => payload,
    };
  }
}
