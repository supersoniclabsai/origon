import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:origon/brain.dart';
import 'package:origon/engine.dart';
import 'package:origon/practice.dart';
import 'package:origon/versioning.dart';

void main() {
  late String root;
  late Directory temp;
  void put(String file, String text) =>
      File('$root/$file').writeAsStringSync('$text\n');
  String git(List<String> args) {
    final r = Process.runSync('git', args, workingDirectory: root);
    expect(r.exitCode, 0, reason: r.stderr);
    return r.stdout;
  }

  bool active() => true;
  Future<String> end(
    GitTask task,
    List<String> files, {
    bool passed = true,
  }) => task.finish(
    active: active,
    response:
        'Updated.\n$reportPrefix${jsonEncode({'files': files, 'checks': 'Ran targeted tests', 'summary': 'Repair file loading', 'passed': passed})}',
  );

  setUp(() async {
    temp = Directory.systemTemp.createTempSync('origon-git');
    root = temp.resolveSymbolicLinksSync();
    expect(await initializeGit(root), isNull);
    git(['config', 'user.name', 'Test Runner']);
    git(['config', 'user.email', 'test@example.invalid']);
  });
  tearDown(() => temp.deleteSync(recursive: true));

  test(
    'Create a repository without sweeping existing files into the first commit',
    () async {
      put('README.md', 'existing');
      put('.env', 'local');
      final task = await GitTask.start(root, file: 'README.md');
      final draft = readDoc(File('$root/README.md'), 'README.md');
      final saved = writeDoc(root, draft.path, 'changed\n', before: draft);
      final result = await task.finish(saved: saved, active: active);
      expect(result, startsWith('Committed '));
      expect(git(['show', 'HEAD:README.md']), 'changed\n');
      expect(git(['status', '--short']), '?? .env\n');
      expect(
        await (await GitTask.start(
          root,
          file: draft.path,
        )).finish(saved: saved, active: active),
        git(['rev-parse', 'HEAD']).trim(),
      );
      expect(git(['rev-list', '--count', 'HEAD']).trim(), '1');
    },
  );

  test(
    'Use parent repo, leave staging and parallel edits alone, support deletes and spaces',
    () async {
      Directory('$root/sub folder').createSync();
      final sub = '$root/sub folder';
      put('local.md', 'base');
      put('sub folder/old.md', 'old');
      put('sub folder/untouched.md', 'a');
      git(['add', '--', 'sub folder', 'local.md']);
      git(['commit', '-qm', 'Initial']);
      put('local.md', 'staged');
      git(['add', '--', 'local.md']);
      put('local.md', 'newer');
      put('sub folder/untouched.md', 'dirty');
      final task = await GitTask.start(sub);
      expect(Directory('$sub/.git').existsSync(), isFalse);
      File('$sub/old.md').deleteSync();
      put('sub folder/-my [test].md', 'changed');
      put('sub folder/parallel.md', 'outside');
      final result = await end(task, ['old.md', '-my [test].md']);
      expect(result, startsWith('Committed '));
      expect(git(['show', ':local.md']), 'staged\n');
      expect(git(['show', 'HEAD:local.md']), 'base\n');
      expect(git(['show', 'HEAD:sub folder/untouched.md']), 'a\n');
      expect(
        git(['show', '--format=', '--name-only', 'HEAD']).trim().split('\n'),
        ['sub folder/-my [test].md', 'sub folder/old.md'],
      );
      expect(git(['diff', '--cached', '--name-only']), 'local.md\n');
      expect(git(['status', '--short']), contains('parallel.md'));
      final review = await ChangeSet.read(sub, commitId(result));
      expect(review.files.map((f) => f.path), ['-my [test].md', 'old.md']);
      expect(review.added, 1);
      expect(review.removed, 1);
      expect((await review.lines(review.files.last)).single.removed, isTrue);
      expect((await review.lines(review.files.first)).single.text, 'changed');
      final pending = await ChangeSet.read(sub, null);
      expect(pending.files.map((f) => f.path), ['untouched.md', 'parallel.md']);
      expect((await gitVersions(sub)).first.id, commitId(result));
    },
  );

  test('No partial commits when a reported file was already edited', () async {
    put('a.dart', 'base');
    git(['add', 'a.dart']);
    git(['commit', '-qm', 'Initialize']);
    put('a.dart', 'dirty');
    final task = await GitTask.start(root);
    put('a.dart', 'other');
    put('b.dart', 'b');
    expect(await end(task, ['a.dart', 'b.dart']), contains('already had'));
    expect(git(['rev-list', '--count', 'HEAD']).trim(), '1');
    expect(git(['diff', '--cached']), '');
  });

  test(
    'Fail closed on missing reports, failed checks, excluded files, secrets, debt and cancellation',
    () async {
      final task = await GitTask.start(root);
      put('a.dart', 'code');
      put('.env', 'hidden');
      put('config.dart', 'const api_key = "example-secret";');
      put('todo.dart', '// quick fix until later');
      put('conflict.txt', '<<<<<<< HEAD');
      expect(await end(task, ['a.dart'], passed: false), contains('checks'));
      expect(
        await task.finish(response: 'Done', active: active),
        contains('identify'),
      );
      expect(await end(task, ['.env']), contains('excluded'));
      expect(await end(task, ['config.dart']), contains('credentials'));
      expect(await end(task, ['todo.dart']), contains('temporary'));
      expect(await end(task, ['conflict.txt']), contains('conflict'));
      expect(await end(task, ['../bad.dart']), contains('excluded'));
      expect(
        await task.finish(response: '', active: () => false),
        startsWith('Uncommitted'),
      );
      expect(git(['diff', '--cached']), '');
      expect(git(['branch', '--list']), '');
    },
  );

  test('A rejected hook leaves the real index untouched', () async {
    final dir = '$root/.git/hooks';
    git(['config', 'core.hooksPath', dir]);
    put('.git/hooks/pre-commit', '#!/bin/sh\nexit 1');
    Process.runSync('chmod', ['700', '$dir/pre-commit']);
    final task = await GitTask.start(root);
    put('new.md', 'sample');
    expect(await end(task, ['new.md']), contains('rejected'));
    expect(git(['status', '--short']), '?? new.md\n');
    expect(
      Directory(
        '$root/.git',
      ).listSync().where((f) => f.path.endsWith('.index')),
      isEmpty,
    );
  }, skip: Platform.isWindows);

  test(
    'Respect an active merge, branch changes and a concurrent stage',
    () async {
      final task = await GitTask.start(root);
      put('a.md', 'sample');
      git(['add', '--', 'a.md']);
      expect(await end(task, ['a.md']), startsWith('Uncommitted'));
      git(['commit', '-qm', 'Initial']);
      expect(await end(task, ['a.md']), contains('branch'));
      put('.git/MERGE_HEAD', git(['rev-parse', 'HEAD']).trim());
      await expectLater(GitTask.start(root), throwsA(isA<Notice>()));
    },
  );

  test('Align replacements, additions, gaps and missing final newlines', () {
    final rows = parsePatch(r'''diff --git a/test b/test
--- a/test
+++ b/test
@@ -2,2 +2,3 @@
 context
-old
+new
+extra
@@ -20 +21 @@
-last
+end
\ No newline at end of file
''');
    expect(rows.first.oldLine, 2);
    expect(rows.last.newLine, 21);
    final pairs = splitChanges(rows);
    expect(pairs, hasLength(5));
    expect(pairs[1].$1?.text, 'old');
    expect(pairs[1].$2?.text, 'new');
    expect(pairs[2].$1, isNull);
    expect(pairs[3].$1!.gap, isTrue);
  });

  test(
    'Reject ignored files and links, retain a clean index on cancel',
    () async {
      put('.gitignore', 'ignore.md');
      final task = await GitTask.start(root);
      put('ignore.md', 'a');
      expect(await end(task, ['ignore.md']), startsWith('Uncommitted'));
      if (!Platform.isWindows) {
        Link('$root/link.md').createSync('$root/ignore.md');
        expect(await end(task, ['link.md']), startsWith('Uncommitted'));
      }
      put('safe.md', 'user');
      final doc = readDoc(File('$root/safe.md'), 'safe.md');
      bool first = true;
      expect(
        await task.finish(
          saved: doc,
          active: () {
            final b = first;
            first = false;
            return b;
          },
        ),
        startsWith('Uncommitted'),
      );
      expect(git(['diff', '--cached']), '');
      expect(git(['branch', '--list']), '');
    },
  );

  test('Instructions follow the requested mode and explicit overrides', () {
    for (final s in [
      'do not commit',
      'without committing',
      'não faça um commit',
      'sem git',
      'don’t commit changes',
    ]) {
      expect(asksToSkipGit(s), isTrue, reason: s);
    }
    expect(asksToSkipGit('Create a commit'), isFalse);
    final review = withPractice(
      'check',
      local: true,
      editing: false,
      commit: false,
    );
    expect(review, contains('Review only'));
    expect(review, isNot(contains(reportPrefix)));
    expect(
      withPractice('edit', local: true, editing: true, commit: true),
      contains(reportPrefix),
    );
  });
}
