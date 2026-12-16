// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:markdown/markdown.dart' as md;
import 'art.dart';
import 'trace.dart';
import 'icons.dart';

// Render a local Markdown tree without a browser, scripts or remote image requests.
class Prose extends StatefulWidget {
  final String text;
  final ValueChanged<String> copy;
  final ValueChanged<String>? review, copyCode;
  const Prose(
    this.text, {
    required this.copy,
    this.review,
    this.copyCode,
    super.key,
  });
  @override
  State<Prose> createState() => _ProseState();
}

class _ProseState extends State<Prose> {
  late List<md.Node> blocks = parse();
  List<md.Node> parse() => markdownNodes(widget.text);

  @override
  void didUpdateWidget(Prose old) {
    super.didUpdateWidget(old);
    if (widget.text != old.text) blocks = parse();
  }

  static const base = TextStyle(
    fontFamily: 'Allo',
    fontFeatures: sansFeatures,
    fontSize: 15.5,
    height: 1.55,
    color: ink,
  );
  InlineSpan span(md.Node node) {
    if (node is! md.Element) return TextSpan(text: node.textContent);
    final link = node.attributes['href'] ?? node.attributes['src'];
    if (link != null)
      return WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: Tooltip(
          message: 'Copy link · $link',
          child: InkWell(
            onTap: () => widget.copy(link),
            child: Text(
              node.textContent.isNotEmpty
                  ? node.textContent
                  : node.attributes['alt'] ?? link,
              style: base.copyWith(
                color: blue,
                decoration: TextDecoration.underline,
                decorationColor: blue,
              ),
            ),
          ),
        ),
      );
    if (node.tag == 'br') return const TextSpan(text: '\n');
    if (node.tag == 'input')
      return TextSpan(
        text: node.attributes.containsKey('checked') ? '✓  ' : '○  ',
      );
    return TextSpan(
      style: switch (node.tag) {
        'strong' => const TextStyle(fontWeight: FontWeight.w700),
        'em' => const TextStyle(fontStyle: FontStyle.italic),
        'del' => const TextStyle(decoration: TextDecoration.lineThrough),
        'code' => const TextStyle(
          fontFamily: 'Lilex',
          fontSize: 14,
          color: Color(0xffd0b7ff),
          backgroundColor: Color(0xff303036),
        ),
        _ => null,
      },
      children: node.children?.map(span).toList(),
    );
  }

  Widget flow(List<md.Node> nodes, {double gap = 10}) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: gap,
    children: nodes.map(block).toList(),
  );
  Widget block(md.Node n) {
    if (n is! md.Element) return Text(n.textContent, style: base);
    final nodes = n.children ?? [];
    final kind = n.tag;
    if (kind == 'hr') return const Divider();
    if (kind == 'pre') {
      final raw = blockText(n);
      final code = nodes.whereType<md.Element>().firstOrNull;
      final lang =
          code?.attributes['class']?.replaceFirst('language-', '') ?? 'Code';
      return Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: const Color(0xff17181b),
          border: Border.all(color: line),
          borderRadius: BorderRadius.circular(11),
        ),
        padding: const EdgeInsets.fromLTRB(15, 4, 10, 14),
        child: vertical([
          horizontal([
            Expanded(child: txt(lang, max: 1, size: 12, color: soft)),
            if (widget.review != null)
              iconButton(
                'Copy for review with watermark',
                K.fingerprint,
                () => widget.review!(raw),
              ),
            iconButton(
              'Copy code',
              K.copy_outlined,
              () => (widget.copyCode ?? widget.copy)(raw),
            ),
          ]),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Text(
              raw,
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.6,
                color: ink,
                fontFamily: 'Lilex',
              ),
            ),
          ),
        ], gap: 3),
      );
    }
    if (kind == 'blockquote')
      return Container(
        decoration: const BoxDecoration(
          border: Border(left: BorderSide(color: blue, width: 2)),
        ),
        padding: const EdgeInsets.only(left: 14),
        child: flow(nodes),
      );
    if (kind == 'ul' || kind == 'ol') {
      final start = int.tryParse(n.attributes['start'] ?? '') ?? 1;
      return Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 5,
        children: [
          for (final (i, item) in nodes.indexed)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  kind == 'ol' ? '${i + start}.  ' : ' •   ',
                  style: base.copyWith(color: soft),
                ),
                Expanded(child: block(item)),
              ],
            ),
        ],
      );
    }
    if (kind == 'table') {
      final rows = [
        for (final part in nodes.whereType<md.Element>())
          ...?part.children?.whereType<md.Element>(),
      ];
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: TableBorder.all(color: outline),
          children: [
            for (final row in rows)
              TableRow(
                children: [
                  for (final cell in row.children ?? <md.Node>[])
                    Container(
                      constraints: const BoxConstraints(maxWidth: 285),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      child: block(cell),
                    ),
                ],
              ),
          ],
        ),
      );
    }
    if (kind == 'li' &&
        nodes.whereType<md.Element>().any(
          (e) => {'p', 'ul', 'ol', 'pre'}.contains(e.tag),
        )) {
      final split = nodes.indexWhere(
        (x) => x is md.Element && {'p', 'ul', 'ol', 'pre'}.contains(x.tag),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 5,
        children: [
          if (split > 0)
            Text.rich(
              TextSpan(children: nodes.take(split).map(span).toList()),
              style: base,
            ),
          flow(nodes.sublist(split), gap: 5),
        ],
      );
    }
    final size = switch (kind) {
      'h1' => 24.0,
      'h2' => 20.0,
      'h3' || 'h4' || 'h5' || 'h6' => 17.0,
      _ => 15.5,
    };
    return Text.rich(
      TextSpan(children: nodes.map(span).toList()),
      style: base.copyWith(
        fontSize: size,
        height: size > 16 ? 1.32 : 1.55,
        fontWeight: size > 16 || kind == 'th'
            ? FontWeight.w600
            : FontWeight.w400,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SelectionArea(child: flow(blocks));
}
