import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'agents.dart' show findTool, executableDirs;
import 'brain.dart';
import 'engine.dart';
import 'practice.dart';
part 'changes.dart';

const _unavailable = 'Check Git permissions and the working tree.';
const _changed = 'The branch or index changed. Review the working tree.';
const _pending = 'Uncommitted · ';
final _hash = RegExp(r'^(?:[0-9a-f]{40}|[0-9a-f]{64})$');

String gitCaption(String id) {
  if (id.startsWith('Committed ')) {
    final sha = id.substring(10).split(' ').first;
    if (_hash.hasMatch(sha)) return id.replaceFirst(sha, sha.substring(0, 8));
  }
  return id.startsWith(_pending) ? id : '';
}

class _Git {
  final String tool, folder;
  _Git(this.tool, this.folder);

  Future<({int code, String out, String err})> run(
    List<String> args, {
    String? index,
  }) async {
    final process = await Process.start(
      tool,
      [
        '--no-optional-locks',
        '--literal-pathspecs',
        '-c',
        'core.fsmonitor=false',
        ...args,
      ],
      workingDirectory: folder,
      includeParentEnvironment: false,
      environment: {
        for (final e in Platform.environment.entries)
          if (!e.key.toUpperCase().startsWith('GIT_')) e.key: e.value,
        'PATH': executableDirs().join(Platform.isWindows ? ';' : ':'),
        'GIT_TERMINAL_PROMPT': '0',
        'LC_ALL': 'C',
        if (index != null) 'GIT_INDEX_FILE': index,
      },
    );
    final timer = Timer(const Duration(seconds: 60), () => process.kill());
    try {
      await process.stdin.close();
      final (code, out, err) = await (
        process.exitCode,
        process.stdout.transform(utf8.decoder).join(),
        process.stderr
            .transform(const Utf8Decoder(allowMalformed: true))
            .join(),
      ).wait.timeout(const Duration(seconds: 65));
      return (code: code, out: out, err: err);
    } finally {
      timer.cancel();
    }
  }

  Future<String> read(
    List<String> args, {
    String? index,
    String failure = _unavailable,
  }) async {
    final r = await run(args, index: index);
    demand(r.code == 0, failure);
    return r.out;
  }

  Future<String> head() async {
    final r = await run(['rev-parse', '--verify', '--quiet', 'HEAD']);
    if (r.code == 1) return '';
    demand(r.code == 0 && _hash.hasMatch(r.out.trim()), _unavailable);
    return r.out.trim();
  }

  Future<void> initialize() async {
    final probe = await run(['rev-parse', '--is-inside-work-tree']);
    if (probe.code == 0) {
      demand(probe.out.trim() == 'true', 'Select a Git working tree.');
      return;
    }
    demand(probe.err.contains('not a git repository'), _unavailable);
    final home =
        Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
    final dir = Directory(folder);
    demand(
      dir.parent.path != folder &&
          (home == null ||
              !p.equals(Directory(home).resolveSymbolicLinksSync(), folder)),
      'Choose a project folder below your home or drive root.',
    );
    for (var d = dir; ; d = d.parent) {
      demand(
        FileSystemEntity.typeSync(p.join(d.path, '.git'), followLinks: false) ==
            FileSystemEntityType.notFound,
        'Check the existing repository before initializing Git.',
      );
      if (d.path == d.parent.path) break;
    }
    final branch = await run(['config', '--get', 'init.defaultBranch']);
    await read([
      if (branch.code == 1) ...['-c', 'init.defaultBranch=main'],
      'init',
      '--quiet',
    ], failure: 'Cannot create a repository in this folder.');
  }

  Future<Map<String, String>> status(String prefix, String? file) async {
    final data = await read([
      'status',
      '--porcelain=v1',
      '-z',
      '--no-renames',
      '--untracked-files=all',
      '--',
      file ?? '.',
    ]);
    final result = <String, String>{};
    for (final row in data.split('\x00')) {
      if (row.isEmpty) continue;
      demand(
        row.length > 3 && row.substring(3).startsWith(prefix),
        _unavailable,
      );
      result[row.substring(3 + prefix.length)] = row.substring(0, 2);
    }
    return result;
  }

  Future<({String dir, String branch, String head})> position() async {
    final dir = (await read(['rev-parse', '--absolute-git-dir'])).trimRight();
    final branch = (await read([
      'symbolic-ref',
      '--quiet',
      'HEAD',
    ], failure: 'Switch to a branch before committing.')).trimRight();
    for (final marker in [
      'MERGE_HEAD',
      'CHERRY_PICK_HEAD',
      'REVERT_HEAD',
      'REBASE_HEAD',
      'rebase-apply',
      'rebase-merge',
      'sequencer',
      'BISECT_LOG',
      'index.lock',
    ]) {
      demand(
        FileSystemEntity.typeSync(p.join(dir, marker)) ==
            FileSystemEntityType.notFound,
        'Finish the current Git operation first.',
      );
    }
    demand(
      (await read(['ls-files', '--unmerged', '-z'])).isEmpty,
      'Resolve merge conflicts first.',
    );
    return (dir: dir, branch: branch, head: await head());
  }
}

_Git _cli(String root) {
  final exe = findTool('git');
  demand(exe != null, 'Install Git to enable local commits.');
  demand(
    Directory(root).resolveSymbolicLinksSync() == root,
    'Reopen the project folder.',
  );
  return _Git(exe!, root);
}

String _reason(Object e) => e is Notice ? e.text : _unavailable;

Future<String?> initializeGit(String root) async {
  try {
    await _cli(root).initialize();
    return null;
  } catch (e) {
    return _reason(e);
  }
}

Future<String> gitHead(String root) async {
  try {
    return await _cli(root).head();
  } catch (_) {
    return '';
  }
}

class GitTask {
  final _Git git;
  final ({String dir, String branch, String head}) base;
  final String prefix;
  final Map<String, String> before;
  final Map<String, String> untracked;
  final String? editorPath;
  static final _busy = <String>{};

  GitTask._(
    this.git,
    this.base,
    this.prefix,
    this.before,
    this.untracked,
    this.editorPath,
  );

  static Future<GitTask> start(String root, {String? file}) async {
    final git = _cli(root);
    await git.initialize();
    final base = await git.position();
    final prefix = (await git.read(['rev-parse', '--show-prefix'])).trimRight();
    final before = await git.status(prefix, file);
    final untracked = <String, String>{};
    if (base.head.isEmpty || file != null) {
      for (final e in before.entries.take(6000)) {
        if (e.value == '??' && allowed(root, e.key)) {
          untracked[e.key] = statKey(await File(p.join(root, e.key)).stat());
        }
      }
    }
    return GitTask._(git, base, prefix, before, untracked, file);
  }

  Future<String> finish({
    String? response,
    Doc? saved,
    String? event,
    required bool Function() active,
  }) async {
    if (!_busy.add(base.dir))
      return '${_pending}Another commit is in progress.';
    try {
      demand(active(), 'Automatic Git is off.');
      demand(await git.position() == base, _changed);
      final after = await git.status(prefix, editorPath);
      final changes = after.keys
          .where(
            (f) =>
                !before.containsKey(f) ||
                before[f] != after[f] ||
                untracked[f] != null &&
                    statKey(File(p.join(git.folder, f)).statSync()) !=
                        untracked[f],
          )
          .toSet();
      final report = ChangeReport.parse(response ?? '');
      if (saved == null && report == null) {
        if (changes.isEmpty) return base.head;
        throw const Notice(
          'Review the edits. The agent did not identify its files.',
        );
      }
      if (report != null) {
        demand(
          report.passed && report.checks.isNotEmpty,
          'The agent did not confirm successful checks.',
        );
      }
      final paths = saved != null ? [saved.path] : report!.files;
      demand(paths.join().length < 12000, 'Review this large change manually.');
      for (final f in paths) {
        if (saved != null && !after.containsKey(f)) {
          if (before.isEmpty &&
              (await git.read(['ls-files', '-z', '--', f])).isNotEmpty)
            return base.head;
          throw const Notice('Check ignored files in the working tree.');
        }
        demand(
          allowed(git.folder, f) &&
              !RegExp(r'[\x00-\x1f\x7f]').hasMatch(f) &&
              !RegExp(
                r'(^|/)(?:secrets?|credentials?|private|keys?)(/|$)',
                caseSensitive: false,
              ).hasMatch(f),
          'Review excluded or sensitive files manually.',
        );
        demand(
          !before.containsKey(f) || untracked.containsKey(f),
          'A file already had local changes.',
        );
        demand(
          changes.contains(f) && const [' M', ' D', '??'].contains(after[f]),
          'The reported files do not match the working tree.',
        );
        if (after[f] != ' D') {
          final current = readDoc(safeFile(git.folder, f), f);
          demand(
            !_sensitive.hasMatch(current.text),
            'Review possible credentials before committing.',
          );
          demand(
            saved == null || current.hash == saved.hash,
            'The file changed after signing.',
          );
        }
      }
      final title =
          report?.summary ??
          "${after[paths.single] == '??' ? 'Add' : 'Update'} ${paths.single}";
      demand(
        event == null || RegExp(r'^[a-f0-9]{64}$').hasMatch(event),
        'Invalid signature reference.',
      );
      return await _commit(paths, title, saved, event, active);
    } catch (e) {
      return '$_pending${_reason(e)}';
    } finally {
      _busy.remove(base.dir);
    }
  }

  Future<String> _commit(
    List<String> paths,
    String title,
    Doc? saved,
    String? event,
    bool Function() active,
  ) async {
    final index = p.join(base.dir, 'origon-${uuid()}.index');
    final staged = ['ls-files', '--stage', '-z', '--', ...paths];
    final original = await git.read(staged);
    String? committed;
    try {
      await git.read([
        'read-tree',
        base.head.isEmpty ? '--empty' : base.head,
      ], index: index);
      await git.read(['add', '-A', '--', ...paths], index: index);
      final names = (await git.read([
        'diff',
        '--cached',
        '--name-only',
        '--no-renames',
        '-z',
      ], index: index)).split('\x00').where((f) => f.isNotEmpty).toSet();
      if (names.isEmpty) return base.head;
      demand(
        names.length == paths.length &&
            paths.every((f) => names.contains('$prefix$f')),
        _changed,
      );
      await git.read(
        ['diff', '--cached', '--check', '--no-ext-diff', '--no-textconv'],
        index: index,
        failure: 'Fix whitespace or conflict markers before committing.',
      );
      final diff = await git.read([
        'diff',
        '--cached',
        '--no-ext-diff',
        '--no-textconv',
        '--no-color',
        '-U0',
      ], index: index);
      _validate(diff, title);
      if (saved != null) {
        final blob = (await git.read([
          'hash-object',
          '--path',
          saved.path,
          '--',
          saved.path,
        ])).trim();
        final added = await git.read(staged, index: index);
        demand(
          added.contains(' $blob 0\t') &&
              readDoc(safeFile(git.folder, saved.path), saved.path).hash ==
                  saved.hash,
          'The signed file changed before commit.',
        );
      }
      final identity = <String>[];
      if ((await git.run(['var', 'GIT_AUTHOR_IDENT'])).code != 0) {
        final explicit = await git.run([
          'config',
          '--bool',
          '--get',
          'user.useConfigOnly',
        ]);
        demand(
          explicit.out.trim() != 'true',
          'Configure your Git name and email.',
        );
        identity.addAll([
          '-c',
          'user.name=Origon',
          '-c',
          'user.email=origon@localhost',
        ]);
      }
      demand(
        await git.position() == base && await git.read(staged) == original,
        _changed,
      );
      await git.read([
        'diff',
        '--cached',
        '--quiet',
        '--no-ext-diff',
        '--',
        ...paths,
      ], failure: _changed);
      await git.read(
        ['diff', '--quiet', '--no-ext-diff', '--', ...paths],
        index: index,
        failure: _changed,
      );
      demand(active(), 'Automatic Git stopped.');
      await git.read(
        [
          ...identity,
          'commit',
          '--quiet',
          '-m',
          title,
          if (event != null) ...['-m', 'Origon-Event: $event'],
        ],
        index: index,
        failure: 'Git rejected the commit. Check hooks, identity and signing.',
      );
      committed = await git.head();
      demand(committed.isNotEmpty && committed != base.head, _changed);
      final position = await git.position();
      if (position.branch != base.branch ||
          position.dir != base.dir ||
          position.head != committed ||
          await git.read(staged) != original)
        throw const Notice(_changed);
      await git.read([
        'restore',
        '--staged',
        '--source=$committed',
        '--',
        ...paths,
      ]);
      return 'Committed $committed';
    } catch (_) {
      if (committed != null && committed.isNotEmpty && committed != base.head) {
        return 'Committed $committed · Check the staging area.';
      }
      rethrow;
    } finally {
      for (final name in [index, '$index.lock']) {
        try {
          final f = File(name);
          if (f.existsSync()) await f.delete();
        } on FileSystemException {
          // Index cleanup must not change the recorded commit outcome.
        }
      }
    }
  }
}

void _validate(String diff, String title) {
  final debt = RegExp(
    r'^\+(?:\s*|[^\r\n]*?\s)(?://+|#+|/\*+|\*|--|<!--)\s*(?:TODO|FIXME|HACK|XXX|quick[ -]?fix|(?:temporary\s+)?workaround|temporary\s+(?:hack|patch|fix))\b',
    caseSensitive: false,
    multiLine: true,
  );
  demand(
    !debt.hasMatch(diff),
    'Resolve temporary fixes and unfinished comments.',
  );
  demand(
    !_sensitive.hasMatch(title) &&
        !const LineSplitter()
            .convert(diff)
            .any((line) => line.startsWith('+') && _sensitive.hasMatch(line)),
    'Review possible credentials before committing.',
  );
}

final _sensitive = RegExp(
  r'-----BEGIN (?:[A-Z0-9]+ )?PRIVATE KEY-----|(?:sk-(?:proj-|ant-)?|gh[pousr]_|github_pat_)[A-Za-z0-9_-]{20,}|AKIA[A-Z0-9]{16}|\b(?:password|api[_-]?key|access[_-]?token|client[_-]?secret)["\x27]?\s*[:=]\s*["\x27][^"\x27\s]{8,}["\x27]',
  caseSensitive: false,
);
