// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'icons.dart';
import 'dart:math' as math;

const ink = Color(0xfff2f3f5),
    soft = Color(0xff9ca3ae),
    line = Color(0x12ffffff),
    outline = Color(0x29ffffff),
    paper = Color(0xff2b2d31),
    canvas = Color(0xff1e1f22),
    raised = Color(0xff3a3c43),
    panel = Color(0xff313338),
    blue = Color(0xffb597f8),
    accent = Color(0xff8352f4),
    green = Color(0xff64cf93),
    tint = Color(0x268352f4);
const sansFeatures = [FontFeature('ss02')];

class Mark extends CustomPainter {
  final bool small;
  final String hash;
  const Mark(this.hash, {this.small = false});
  @override
  void paint(Canvas c, Size s) {
    c.translate(s.width / 2, s.height / 2);
    final pen = Paint()
      ..color = blue
      ..style = PaintingStyle.stroke;
    if (small) {
      c.scale(s.width / 48);
      pen.strokeWidth = 2.3;
      for (int i = 0; i < 8; i++) {
        c.rotate(math.pi / 8);
        c.drawOval(const Rect.fromLTWH(-12, -22, 24, 44), pen);
      }
      return;
    }
    c.scale(s.width / 240);
    const tau = math.pi * 2;
    int digit(int i, int n) =>
        hash.length > i ? int.tryParse(hash[i], radix: 16) ?? n : n;
    final a = digit(0, 6) % 6 + 8,
        b = digit(1, 2) % 7 + 14,
        angle = digit(2, 9) * .06;
    pen.shader = const LinearGradient(
      colors: [
        Color(0xffbb90fc),
        Color(0xff8e6afc),
        Color(0xffd1bcff),
        Color(0xff79baff),
      ],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ).createShader(const Rect.fromLTWH(-105, -105, 210, 210));
    pen.strokeWidth = .42;
    for (int j = 0; j < 98; j++) {
      final path = Path();
      final f = j < 44
          ? j / 43
          : j < 79
          ? (j - 44) / 34
          : (j - 79) / 18;
      for (int i = 0; i <= 350; i++) {
        final t = i * tau / 350;
        final r = j < 44
            ? 87 -
                  29 * f +
                  (16 - 4 * f) * math.cos(a * t + f * 5 + angle) +
                  3 * math.cos(2 * a * t + f * 8 + angle)
            : j < 79
            ? 58 -
                  26 * f +
                  (11 - 4 * f) * math.cos(b * t - 5 * f + angle) +
                  1.8 * math.cos(b * t * 2 + 3 * f)
            : 27 + 6 * math.sin((digit(3, 3) + 6) * t + 4 * f) + 7 * f;
        final u =
            t +
            (j < 44
                ? 0.026 * math.sin(a * t + f * 7 + angle)
                : .015 * math.sin(b * t - 2 * f));
        final x = r * math.cos(u), y = r * math.sin(u);
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      c.drawPath(path..close(), pen);
    }
    for (final r in [18.0, 19.0, 108.0, 114.0]) {
      c.drawCircle(Offset.zero, r, pen);
    }
    for (int j = 0; j < 144; j++) {
      c.rotate(tau / 144);
      c.drawLine(const Offset(0, 109), Offset(0, j % 6 == 0 ? 113 : 110), pen);
    }
    pen.strokeWidth = 1.05;
    for (int i = 0; i < 8; i++) {
      c.rotate(math.pi / 8);
      c.drawOval(const Rect.fromLTWH(-6.8, -12, 13.6, 24), pen);
    }
  }

  @override
  bool shouldRepaint(Mark old) => old.hash != hash || old.small != small;
}

Widget symbol([double width = 35]) =>
    CustomPaint(size: Size.square(width), painter: const Mark('', small: true));
Widget brand() => Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    symbol(),
    const SizedBox(width: 9),
    const Text(
      'Origon',
      style: TextStyle(
        fontWeight: FontWeight.w700,
        letterSpacing: -1,
        fontSize: 23,
      ),
    ),
  ],
);
Widget txt(
  String s, {
  double size = 14,
  Color color = ink,
  FontWeight weight = FontWeight.w400,
  int? max,
  bool mono = false,
}) => Text(
  s,
  maxLines: max,
  overflow: max == null ? null : TextOverflow.ellipsis,
  style: TextStyle(
    fontSize: size,
    fontFeatures: mono ? const [FontFeature('calt')] : sansFeatures,
    color: color,
    fontWeight: weight,
    height: 1.42,
    fontFamily: mono ? 'Lilex' : null,
  ),
);
Widget hint(String s) => txt(s, size: 12, color: soft);
Widget box(Widget child, {double pad = 18, Color bg = paper}) => Container(
  padding: EdgeInsets.all(pad),
  decoration: BoxDecoration(
    color: bg,
    border: Border.all(color: line),
    borderRadius: BorderRadius.circular(6),
  ),
  child: child,
);
Widget label(String s) => txt(s, weight: FontWeight.w600);
Widget vertical(List<Widget> children, {double gap = 14}) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  mainAxisSize: MainAxisSize.min,
  spacing: gap,
  children: children,
);
Widget horizontal(List<Widget> children, {double gap = 10}) =>
    Row(spacing: gap, children: children);
Widget action(
  String s,
  IconData icon,
  VoidCallback? onTap, {
  bool primary = false,
}) => primary
    ? FilledButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 18),
        label: Text(s),
      )
    : OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 16),
        label: Text(s),
      );
Widget iconButton(String info, IconData icon, VoidCallback? tap) => IconButton(
  onPressed: tap,
  tooltip: info,
  icon: Icon(icon, size: 18, color: soft),
);
Widget pill<T>(
  List<T> options,
  T value,
  ValueChanged<T> change, {
  String Function(T)? name,
}) {
  return DecoratedBox(
    decoration: BoxDecoration(
      color: canvas,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final option in options)
            Semantics(
              selected: value == option,
              button: true,
              child: Material(
                color: value == option ? raised : Colors.transparent,
                elevation: value == option ? 1 : 0,
                shadowColor: line,
                borderRadius: BorderRadius.circular(6),
                child: InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => change(option),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: txt(
                      name?.call(option) ?? option.toString(),
                      size: 13,
                      color: value == option ? ink : soft,
                      weight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

Widget select(
  String current,
  List<String> items,
  ValueChanged<String> onChange, {
  IconData? icon,
  String? title,
}) {
  return PopupMenuButton<String>(
    tooltip: title ?? 'Choose',
    position: PopupMenuPosition.under,
    initialValue: current,
    onSelected: onChange,
    itemBuilder: (_) => [
      for (final s in items) PopupMenuItem(value: s, child: Text(s)),
    ],
    child: Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(
        color: raised,
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          if (icon != null) Icon(icon, size: 16, color: soft),
          Flexible(
            child: txt(current, size: 13, max: 1, weight: FontWeight.w500),
          ),
          const Icon(K.expand_more, size: 16, color: soft),
        ],
      ),
    ),
  );
}

Widget field(
  TextEditingController t,
  String caption, {
  bool secret = false,
  int lines = 1,
  String? placeholder,
  bool autofocus = false,
}) => TextField(
  controller: t,
  autofocus: autofocus,
  obscureText: secret,
  minLines: lines,
  maxLines: lines,
  enableSuggestions: false,
  autocorrect: false,
  decoration: InputDecoration(
    labelText: caption,
    hintText: placeholder,
    alignLabelWithHint: true,
  ),
);

ThemeData desktopTheme() {
  const scheme = ColorScheme.dark(
    primary: accent,
    onPrimary: Colors.white,
    secondary: blue,
    onSecondary: canvas,
    surface: canvas,
    onSurface: ink,
    onSurfaceVariant: soft,
    surfaceContainerHighest: raised,
    surfaceContainerHigh: panel,
    surfaceContainer: paper,
    outline: outline,
    outlineVariant: line,
    primaryContainer: tint,
    onPrimaryContainer: ink,
    error: Color(0xfffc797d),
  );
  final base = ThemeData(
    brightness: Brightness.dark,
    colorScheme: scheme,
    fontFamily: 'Allo',
    splashFactory: NoSplash.splashFactory,
    scaffoldBackgroundColor: canvas,
    canvasColor: canvas,
    hoverColor: const Color(0x14ffffff),
    focusColor: tint,
    dividerColor: line,
  );
  final tx = base.textTheme;
  TextStyle? normal(TextStyle? x) => x?.copyWith(
    fontFamily: 'Allo',
    fontFeatures: sansFeatures,
    letterSpacing: 0,
  );
  final type = tx.copyWith(
    bodyLarge: normal(tx.bodyLarge)?.copyWith(fontSize: 14),
    bodyMedium: normal(tx.bodyMedium),
    bodySmall: normal(tx.bodySmall),
    titleLarge: normal(tx.titleLarge),
    titleMedium: normal(tx.titleMedium),
    titleSmall: normal(tx.titleSmall),
    labelLarge: normal(tx.labelLarge),
    labelMedium: normal(tx.labelMedium),
    labelSmall: normal(tx.labelSmall),
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(6));
  final style = ButtonStyle(
    shape: WidgetStatePropertyAll(shape),
    minimumSize: const WidgetStatePropertyAll(Size(36, 34)),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    iconSize: const WidgetStatePropertyAll(16),
    textStyle: const WidgetStatePropertyAll(
      TextStyle(
        fontSize: 13,
        fontFamily: 'Allo',
        fontFeatures: sansFeatures,
        fontWeight: FontWeight.w600,
      ),
    ),
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
  );
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(6),
    borderSide: BorderSide.none,
  );
  return base.copyWith(
    textTheme: type,
    iconTheme: const IconThemeData(color: soft, size: 18),
    dividerTheme: const DividerThemeData(thickness: 1, color: line, space: 1),
    textButtonTheme: TextButtonThemeData(
      style: style.copyWith(foregroundColor: const WidgetStatePropertyAll(ink)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: style.copyWith(
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled)
              ? raised
              : s.contains(WidgetState.hovered)
              ? const Color(0xff794be0)
              : accent,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: style.copyWith(
        foregroundColor: const WidgetStatePropertyAll(ink),
        side: const WidgetStatePropertyAll(BorderSide(color: outline)),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: style.copyWith(
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        minimumSize: const WidgetStatePropertyAll(Size.square(34)),
        foregroundColor: const WidgetStatePropertyAll(soft),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: shape,
      side: BorderSide.none,
      selectedColor: tint,
      backgroundColor: raised,
      labelStyle: const TextStyle(
        fontSize: 12,
        color: ink,
        fontFamily: 'Allo',
        fontFeatures: sansFeatures,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 3),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 420),
      textStyle: const TextStyle(color: ink, fontSize: 12, fontFamily: 'Allo'),
      decoration: BoxDecoration(
        color: raised,
        borderRadius: BorderRadius.circular(6),
        boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 9)],
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: raised,
      contentTextStyle: TextStyle(color: ink, fontFamily: 'Allo', fontSize: 13),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: panel,
      shape: shape,
      textStyle: const TextStyle(fontFamily: 'Allo', fontSize: 13, color: ink),
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: blue,
      selectionColor: Color(0x598352f4),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: canvas,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      prefixIconConstraints: const BoxConstraints(minWidth: 34),
      labelStyle: const TextStyle(color: soft, fontSize: 13),
      hintStyle: const TextStyle(color: soft, fontSize: 14),
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: accent, width: 1.5),
      ),
      border: border,
    ),
    dialogTheme: DialogThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      backgroundColor: panel,
    ),
  );
}

Widget sectionTitle(String s) => txt(
  s.toUpperCase(),
  size: 11,
  color: soft,
  weight: FontWeight.w700,
  max: 1,
);
