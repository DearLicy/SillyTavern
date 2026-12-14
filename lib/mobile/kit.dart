import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import '../core/library.dart';
import '../core/tavern.dart';
import '../core/gateway.dart';
export 'package:forui/forui.dart' show FIcons, FSwitch;

extension Palette on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  Color get ink => colors.onSurface;
  Color get quiet => colors.onSurfaceVariant;
  Color get soft => colors.surfaceContainer;
  bool get night => colors.brightness == Brightness.dark;
  Color get raised => night ? const Color(0xff222225) : Colors.white;
  BoxDecoration panel({double radius = 22, bool shadow = false}) =>
      BoxDecoration(
        color: raised,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: ink.withValues(alpha: night ? .075 : .04),
          width: .7,
        ),
        boxShadow: shadow
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: night ? .2 : .065),
                  blurRadius: 22,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      );
  bool get reduced => MediaQuery.disableAnimationsOf(this);
}

Future<T?> open<T>(BuildContext context, Widget page) {
  FocusManager.instance.primaryFocus?.unfocus();
  return Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));
}

void toast(BuildContext context, String message) {
  showFToast(
    context: context,
    title: Text(message),
    alignment: FToastAlignment.topCenter,
    duration: const Duration(seconds: 2),
  );
}

String explain(Object error) => error is FormatException
    ? '请检查输入内容和文件格式'
    : error is ServiceError
    ? error.message
    : '保存失败，请检查设备剩余空间后重试';

class Touch extends StatelessWidget {
  const Touch({
    super.key,
    required this.child,
    this.tap,
    this.hold,
    this.label,
  });
  final Widget child;
  final VoidCallback? tap, hold;
  final String? label;

  @override
  Widget build(BuildContext context) => FButton.raw(
    style: (style) => style.copyWith(
      decoration: FWidgetStateMap.all(const BoxDecoration()),
      tappableStyle: (s) => s.copyWith(
        pressedEnterDuration: Duration.zero,
        motion: (_) => FTappableMotion.none,
      ),
    ),
    onPress: tap,
    onLongPress: hold == null
        ? null
        : () {
            HapticFeedback.selectionClick();
            hold!();
          },
    child: Builder(
      builder: (ctx) {
        final down = FButtonData.of(ctx).states.contains(WidgetState.pressed);
        return AnimatedOpacity(
          duration: Duration(milliseconds: context.reduced || down ? 0 : 120),
          opacity: down ? .55 : 1,
          child: label == null
              ? child
              : Semantics(label: label, excludeSemantics: true, child: child),
        );
      },
    ),
  );
}

class Glyph extends StatelessWidget {
  const Glyph(
    this.icon,
    this.label,
    this.tap, {
    super.key,
    this.solid = false,
    this.raised = false,
    this.size = 22,
  });
  final IconData icon;
  final String label;
  final VoidCallback? tap;
  final bool solid, raised;
  final double size;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    excludeFromSemantics: true,
    child: Touch(
      label: label,
      tap: tap,
      child: SizedBox.square(
        dimension: 44,
        child: Center(
          child: Container(
            width: 38,
            height: 38,
            decoration: raised
                ? context.panel(radius: 30)
                : BoxDecoration(
                    shape: BoxShape.circle,
                    color: solid
                        ? (tap == null ? context.soft : context.ink)
                        : null,
                  ),
            child: Icon(
              icon,
              size: size,
              color: tap == null
                  ? context.quiet.withValues(alpha: .45)
                  : solid
                  ? context.colors.surface
                  : context.ink,
            ),
          ),
        ),
      ),
    ),
  );
}

class Primary extends StatefulWidget {
  const Primary(
    this.label,
    this.action, {
    super.key,
    this.outline = false,
    this.danger = false,
    this.success,
    this.onDone,
    this.icon,
  });
  final String label;
  final FutureOr<void> Function()? action;
  final bool outline, danger;
  final String? success;
  final VoidCallback? onDone;
  final IconData? icon;
  @override
  State<Primary> createState() => _PrimaryState();
}

class _PrimaryState extends State<Primary> {
  bool busy = false, done = false;
  Future<void> submit() async {
    if (busy || widget.action == null) return;
    setState(() => busy = true);
    try {
      await widget.action!();
      if (!mounted || widget.success == null) return;
      setState(() => done = true);
      await Future<void>.delayed(const Duration(milliseconds: 420));
      if (mounted && ModalRoute.isCurrentOf(context) == true) {
        widget.onDone?.call();
      }
    } catch (error) {
      if (mounted) toast(context, explain(error));
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          done = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final disabled = widget.action == null;
    final bg = disabled
        ? context.soft
        : widget.outline
        ? context.raised
        : widget.danger
        ? context.colors.error
        : context.ink;
    final fg = disabled
        ? context.quiet
        : widget.outline
        ? context.ink
        : widget.danger
        ? context.colors.onError
        : context.colors.surface;
    final label = done
        ? widget.success!
        : busy
        ? '处理中…'
        : widget.label;
    return Touch(
      tap: disabled || busy ? null : submit,
      label: label,
      child: AnimatedContainer(
        duration: Duration(milliseconds: context.reduced ? 0 : 140),
        height: 54,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(19),
          border: widget.outline
              ? Border.all(color: context.colors.outlineVariant)
              : null,
          boxShadow: disabled || widget.outline
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: .1),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
        ),
        child: AnimatedSwitcher(
          duration: Duration(milliseconds: context.reduced ? 0 : 140),
          child: Row(
            key: ValueKey(label),
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (done || widget.icon != null) ...[
                Icon(done ? FIcons.check : widget.icon, size: 20, color: fg),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: fg,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class Field extends StatelessWidget {
  const Field(
    this.control,
    this.hint, {
    super.key,
    this.title,
    this.secret = false,
    this.changed,
    this.lines = 1,
    this.compact = false,
    this.leading,
    this.trailing,
    this.focus = false,
    this.keyboard,
  });
  final TextEditingController control;
  final String hint;
  final String? title;
  final bool secret, focus, compact;
  final int lines;
  final ValueChanged<String>? changed;
  final Widget? leading, trailing;
  final TextInputType? keyboard;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (title != null) ...[
        Text(
          title!,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
      ],
      FTextField(
        controller: control,
        hint: hint,
        obscureText: secret,
        autofocus: focus,
        minLines: !compact && lines > 1 ? math.min(lines, 3) : 1,
        maxLines: lines,
        autocorrect: false,
        enableSuggestions: !secret,
        keyboardType:
            keyboard ??
            (lines == 1 ? TextInputType.text : TextInputType.multiline),
        onChange: changed,
        prefixBuilder: leading == null ? null : (_, __, ___) => leading!,
        suffixBuilder: trailing == null ? null : (_, __, ___) => trailing!,
        style: (s) => s.copyWith(
          filled: true,
          fillColor: compact ? Colors.transparent : context.raised,
          border: FWidgetStateMap.all(
            OutlineInputBorder(
              borderSide: BorderSide.none,
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          hintTextStyle: FWidgetStateMap.all(
            TextStyle(fontSize: 15.5, height: 1.4, color: context.quiet),
          ),

          cursorColor: context.ink,
          contentPadding: EdgeInsets.symmetric(
            horizontal: compact ? 6 : 14,
            vertical: 13,
          ),
          contentTextStyle: FWidgetStateMap.all(
            TextStyle(
              fontSize: 16,
              height: 1.4,
              fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
              color: context.ink,
            ),
          ),
        ),
      ),
    ],
  );
}

class RowLink extends StatelessWidget {
  const RowLink(
    this.icon,
    this.title,
    this.tap, {
    super.key,
    this.detail,
    this.end,
    this.danger = false,
    this.start,
    this.hold,
  });
  final IconData icon;
  final String title;
  final String? detail;
  final VoidCallback? tap, hold;
  final Widget? end, start;
  final bool danger;
  @override
  Widget build(BuildContext context) => Touch(
    tap: tap,
    hold: hold,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      child: Row(
        children: [
          start ??
              Icon(
                icon,
                size: 22,
                color: danger ? context.colors.error : context.ink,
              ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: danger ? context.colors.error : context.ink,
                  ),
                ),
                if (detail?.isNotEmpty == true) ...[
                  const SizedBox(height: 3),
                  Text(
                    detail!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.38,
                      color: context.quiet,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          end ??
              Icon(
                FIcons.chevronRight,
                color: context.quiet.withValues(alpha: .68),
                size: 20,
              ),
        ],
      ),
    ),
  );
}

class Face extends StatelessWidget {
  const Face(this.app, this.role, {super.key, this.size = 48});
  final Tavern app;
  final Role? role;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = role;
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(context.ink.withValues(alpha: .025), context.soft),
            Color.alphaBlend(context.ink.withValues(alpha: .1), context.soft),
          ],
        ),
      ),
      child: c == null
          ? Icon(FIcons.usersRound, size: size * .52)
          : Text(
              c.name.isEmpty ? '?' : c.name.characters.first,
              style: TextStyle(
                fontSize: size * .4,
                fontWeight: FontWeight.w600,
                color: context.ink,
              ),
            ),
    );
    return FAvatar.raw(
      size: size,
      child: c == null || !c.hasImage
          ? fallback
          : FutureBuilder<Uint8List?>(
              future: app.portrait(c.id),
              builder: (_, snapshot) {
                if (snapshot.data == null) return fallback;
                return Image.memory(
                  snapshot.data!,
                  width: size,
                  height: size,
                  cacheWidth: (size * 3).round(),
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => fallback,
                );
              },
            ),
    );
  }
}

class PageShell extends StatelessWidget {
  const PageShell(
    this.title,
    this.body, {
    super.key,
    this.footer,
    this.actions = const [],
  });
  final String title;
  final Widget body;
  final Widget? footer;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: false,
      leading: Center(
        child: Glyph(
          FIcons.chevronLeft,
          '返回',
          () => Navigator.maybePop(context),
          size: 20,
          raised: true,
        ),
      ),
      title: Text(
        title,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
      ),
      actions: [...actions, const SizedBox(width: 8)],
    ),
    body: SafeArea(
      top: false,
      child: Column(
        children: [
          Expanded(child: body),
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: footer,
            ),
        ],
      ),
    ),
  );
}

Future<T?> sheet<T>(
  BuildContext context,
  String title,
  WidgetBuilder contents,
) {
  FocusManager.instance.primaryFocus?.unfocus();
  return showFSheet<T>(
    context: context,
    useSafeArea: true,
    side: FLayout.btt,
    mainAxisMaxRatio: .94,
    constraints: const BoxConstraints(maxWidth: 620),
    style: (s) => s.copyWith(
      motion: (_) => FModalSheetMotion(
        expandDuration: Duration(milliseconds: context.reduced ? 0 : 230),
        collapseDuration: Duration(milliseconds: context.reduced ? 0 : 200),
        curve: Curves.easeOutCubic,
      ),
    ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        child: Material(
          color: ctx.raised,
          borderRadius: BorderRadius.circular(26),
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: ctx.colors.outlineVariant,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 20,
                  ),
                ),
                const SizedBox(height: 12),
                contents(ctx),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String message,
) async =>
    await sheet<bool>(
      context,
      title,
      (ctx) => Column(
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              message,
              style: TextStyle(height: 1.5, color: context.quiet),
            ),
          ),
          const SizedBox(height: 22),
          Primary('确认删除', () => Navigator.pop(ctx, true), danger: true),
          const SizedBox(height: 10),
          Primary('取消', () => Navigator.pop(ctx, false), outline: true),
        ],
      ),
    ) ??
    false;

Future<String?> ask(
  BuildContext context,
  String title, {
  String value = '',
  String hint = '',
  int lines = 4,
  bool allowEmpty = false,
}) => sheet<String>(
  context,
  title,
  (_) => _Prompt(value, hint, lines, allowEmpty),
);

class _Prompt extends StatefulWidget {
  const _Prompt(this.value, this.hint, this.lines, this.allowEmpty);
  final String value, hint;
  final int lines;
  final bool allowEmpty;
  @override
  State<_Prompt> createState() => _PromptState();
}

class _PromptState extends State<_Prompt> {
  late final input = TextEditingController(text: widget.value);
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Field(
        input,
        widget.hint,
        focus: true,
        lines: widget.lines,
        changed: (_) => setState(() {}),
      ),
      const SizedBox(height: 18),
      Primary(
        '确定',
        !widget.allowEmpty && input.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, input.text.trim()),
      ),
    ],
  );
}

class Caption extends StatelessWidget {
  const Caption(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 8),
    child: Text(
      text,
      style: TextStyle(fontSize: 13.5, color: context.quiet, height: 1.55),
    ),
  );
}

String shortTime(int millis) {
  final d = DateTime.fromMillisecondsSinceEpoch(millis);
  final now = DateTime.now();
  if (DateUtils.isSameDay(d, now)) {
    return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }
  if (DateUtils.isSameDay(d, DateTime(now.year, now.month, now.day - 1))) {
    return '昨天';
  }
  return '${d.month}/${d.day}';
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: context.panel(),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Column(
        children: [
          for (final (i, widget) in children.indexed) ...[
            if (i > 0) const Divider(indent: 43, endIndent: 10),
            widget,
          ],
        ],
      ),
    ),
  );
}

class Segments extends StatelessWidget {
  const Segments(this.labels, this.index, this.select, {super.key});
  final List<String> labels;
  final int index;
  final ValueChanged<int> select;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.soft,
      borderRadius: BorderRadius.circular(17),
    ),
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              alignment: Alignment(-1 + 2 * index / (labels.length - 1), 0),
              duration: Duration(milliseconds: context.reduced ? 0 : 200),
              curve: Curves.easeOutCubic,
              child: FractionallySizedBox(
                widthFactor: 1 / labels.length,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: context.night
                        ? const Color(0xff454549)
                        : context.raised,
                    borderRadius: BorderRadius.circular(13),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: .07),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final (i, label) in labels.indexed)
                Expanded(
                  child: Semantics(
                    selected: i == index,
                    child: Touch(
                      tap: () => select(i),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 40),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(
                          vertical: 6,
                          horizontal: 2,
                        ),
                        child: Text(
                          label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: i == index ? context.ink : context.quiet,
                            fontWeight: i == index
                                ? FontWeight.w700
                                : FontWeight.w500,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}
