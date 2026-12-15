// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'icons.dart';
import 'package:re_editor/re_editor.dart';
import 'package:re_highlight/languages/typescript.dart';
import 'package:re_highlight/languages/javascript.dart';
import 'package:re_highlight/languages/dart.dart';
import 'package:re_highlight/languages/python.dart';
import 'package:re_highlight/languages/swift.dart';
import 'package:re_highlight/languages/go.dart';
import 'package:re_highlight/languages/markdown.dart';
import 'package:re_highlight/languages/rust.dart';
import 'package:re_highlight/languages/json.dart';
import 'package:re_highlight/languages/cpp.dart';
import 'package:re_highlight/languages/css.dart';
import 'package:re_highlight/languages/xml.dart';
import 'package:re_highlight/languages/yaml.dart';
import 'package:re_highlight/languages/bash.dart';
import 'package:re_highlight/languages/sql.dart';
import 'package:re_highlight/styles/atom-one-dark.dart';
import 'art.dart';
import 'brain.dart';

class Draft {
  Doc doc;
  final CodeLineEditingController editor;
  final CodeFindController find;
  final CodeHighlightTheme? theme;
  Draft._(this.doc, this.editor, this.find, this.theme);
  factory Draft(Doc d) {
    final controller = CodeLineEditingController.fromText(d.text);
    final mode = switch (d.ext) {
      'js' || 'jsx' || 'mjs' || 'cjs' => langJavascript,
      'ts' || 'tsx' => langTypescript,
      'py' => langPython,
      'swift' => langSwift,
      'rs' => langRust,
      'go' => langGo,
      'dart' => langDart,
      'json' => langJson,
      'md' || 'mdx' || 'markdown' => langMarkdown,
      'cpp' || 'cc' || 'c' || 'h' || 'hpp' => langCpp,
      'css' => langCss,
      'xml' || 'html' => langXml,
      'yaml' || 'yml' => langYaml,
      'sh' => langBash,
      'sql' => langSql,
      _ => null,
    };
    return Draft._(
      d,
      controller,
      CodeFindController(controller),
      mode == null
          ? null
          : CodeHighlightTheme(
              languages: {d.ext: CodeHighlightThemeMode(mode: mode)},
              theme: {
                ...atomOneDarkTheme,
                'root': TextStyle(color: ink, backgroundColor: canvas),
                'comment': TextStyle(color: soft),
              },
            ),
    );
  }
  String get text => editor.text
      .replaceAll('\r\n', '\n')
      .replaceAll('\n', doc.text.contains('\r\n') ? '\r\n' : '\n');
  bool dirty = false, preview = false;
  void release() {
    find.dispose();
    editor.dispose();
  }

  void jump(int i) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (i < 0 || i >= editor.codeLines.length) return;
      editor.selection = CodeLineSelection.collapsed(index: i, offset: 0);
      editor.makeCursorCenterIfInvisible();
    });
  }

  Widget view(VoidCallback changed, {double scale = 1}) {
    return CodeEditor(
      key: ObjectKey(this),
      controller: editor,
      findController: find,
      wordWrap: doc.markdown || doc.ext == 'txt',
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 26),
      onChanged: (v) {
        if (!dirty) {
          dirty = true;
          changed();
        }
      },
      style: CodeEditorStyle(
        fontSize: 13 * scale,
        backgroundColor: canvas,
        textColor: ink,
        cursorLineColor: paper,
        cursorColor: blue,
        chunkIndicatorColor: soft,
        fontHeight: 1.55,
        fontFamily: 'Lilex',
        codeTheme: theme,
      ),
      indicatorBuilder: (_, controller, chunk, notifier) => Row(
        children: [
          DefaultCodeLineNumber(controller: controller, notifier: notifier),
          DefaultCodeChunkIndicator(
            width: 19,
            controller: chunk,
            notifier: notifier,
          ),
        ],
      ),
      findBuilder: (_, f, readOnly) => f.value == null
          ? const PreferredSize(
              preferredSize: Size.zero,
              child: SizedBox.shrink(),
            )
          : PreferredSize(
              preferredSize: const Size(390, 104),
              child: Material(
                elevation: 3,
                color: paper,
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 390,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: vertical([
                      horizontal([
                        Expanded(
                          child: TextField(
                            controller: f.findInputController,
                            focusNode: f.findInputFocusNode,
                            onSubmitted: (_) => f.nextMatch(),
                            decoration: const InputDecoration(
                              isDense: true,
                              hintText: 'Find',
                            ),
                          ),
                        ),
                        iconButton('Previous', K.expand_less, f.previousMatch),
                        iconButton('Next', K.expand_more, f.nextMatch),
                        iconButton('Close', K.close, f.close),
                      ], gap: 2),
                      horizontal([
                        Expanded(
                          child: TextField(
                            controller: f.replaceInputController,
                            focusNode: f.replaceInputFocusNode,
                            decoration: const InputDecoration(
                              isDense: true,
                              hintText: 'Replace',
                            ),
                          ),
                        ),
                        iconButton('Replace', K.find_replace, f.replaceMatch),
                        TextButton(
                          onPressed: f.replaceAllMatches,
                          child: const Text('Replace all'),
                        ),
                      ], gap: 3),
                    ], gap: 4),
                  ),
                ),
              ),
            ),
    );
  }
}

class Lines extends CustomPainter {
  final int count;
  final bool left;
  Lines(this.count, this.left);
  @override
  void paint(Canvas c, Size s) {
    final pen = Paint()
      ..color = const Color(0xff786993)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (int i = 0; i < count; i++) {
      final a = s.height / 2,
          b = 60.0 + i * 120,
          x = left ? s.width : 0.0,
          y = s.width - x;
      c.drawPath(
        Path()
          ..moveTo(x, a)
          ..cubicTo(s.width / 2, a, s.width / 2, b, y, b),
        pen,
      );
    }
  }

  @override
  bool shouldRepaint(Lines old) => count != old.count || left != old.left;
}
