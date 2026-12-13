import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:test/test.dart';

void main() {
  late Directory project;
  late File manifest;
  late File config;

  List<String> cliArgs(List<String> args) => [path.absolute('bin/merry.dart'), ...args];

  Future<ProcessResult> merry(List<String> args) =>
      Process.run(Platform.resolvedExecutable, cliArgs(args), workingDirectory: project.path);

  setUp(() {
    project = Directory.systemTemp.createTempSync('merry_cli_test');
    manifest = File(path.join(project.path, 'pubspec.yaml'))..writeAsStringSync('name: demo\n');
    config = File(path.join(project.path, 'merry.yaml'));
  });
  tearDown(() => project.deleteSync(recursive: true));

  test('an unknown script in an empty config reports a normal error', () async {
    manifest.writeAsStringSync('name: demo\nscripts: {}\n');
    final result = await merry(['run', 'missing']);

    expect(result.exitCode, 1);
    expect(result.stderr, contains('Unable to find script named "missing".'));
    expect(result.stderr, contains('merry ls'));
    expect(result.stderr, isNot(contains('RangeError')));
  });

  test('init retries exit without waiting for open stdin', () async {
    expect((await merry(['init'])).exitCode, 0);
    final originalManifest = manifest.readAsStringSync();
    config.writeAsStringSync('custom: echo keep\n');
    final process = await Process.start(Platform.resolvedExecutable, cliArgs(['init']), workingDirectory: project.path);
    final output = process.stdout.transform(utf8.decoder).join();
    final errors = process.stderr.transform(utf8.decoder).join();
    try {
      expect(await process.exitCode.timeout(const Duration(seconds: 10)), 0);
      expect(await output, contains('Nothing changed.'));
      expect(await errors, isEmpty);
      expect(config.readAsStringSync(), 'custom: echo keep\n');
      expect(manifest.readAsStringSync(), originalManifest);
    } finally {
      process.kill();
      await process.stdin.close();
    }
  });

  test('init previews creation and requires an explicit overwrite for an unlinked file', () async {
    final creation = await merry(['init', '--dry-run']);
    expect(creation.exitCode, 0);
    expect(creation.stdout, contains('Would create merry.yaml.'));
    expect(creation.stdout, contains('Would link merry.yaml from pubspec.yaml.'));
    expect(config.existsSync(), isFalse);
    expect(manifest.readAsStringSync(), 'name: demo\n');

    config.writeAsStringSync('custom: echo keep\n');
    final blockedPreview = await merry(['init', '--dry-run']);
    expect(blockedPreview.exitCode, 0);
    expect(blockedPreview.stdout, contains('Would stop because merry.yaml already exists.'));
    expect(blockedPreview.stdout, isNot(contains('Would link')));

    final preview = await merry(['init', '--dry-run', '--yes']);
    expect(preview.exitCode, 0);
    expect(preview.stdout, contains('Would replace merry.yaml.'));
    expect(config.readAsStringSync(), 'custom: echo keep\n');
    expect(manifest.readAsStringSync(), 'name: demo\n');

    final refused = await merry(['init']);
    expect(refused.exitCode, 1);
    expect(refused.stderr, contains('merry init --yes'));
    expect(config.readAsStringSync(), 'custom: echo keep\n');
    expect(manifest.readAsStringSync(), 'name: demo\n');

    expect((await merry(['init', '--yes'])).exitCode, 0);
    expect(config.readAsStringSync(), contains('dart analyze'));
    expect(manifest.readAsStringSync(), contains('scripts: merry.yaml'));
  });

  test('init treats /dev/null as non-terminal stdin', skip: Platform.isWindows, () async {
    Future<ProcessResult> initWithNullInput() => Process.run('/bin/sh', [
      '-c',
      r'exec "$0" "$@" </dev/null',
      Platform.resolvedExecutable,
      ...cliArgs(['init']),
    ], workingDirectory: project.path);

    config.writeAsStringSync('custom: echo keep\n');
    final unlinked = await initWithNullInput();
    expect(unlinked.exitCode, 1);
    expect(unlinked.stdout, isEmpty);
    expect(unlinked.stderr, contains('merry init --yes'));

    manifest.writeAsStringSync('name: demo\nscripts: merry.yaml\n');
    final linked = await initWithNullInput();
    expect(linked.exitCode, 0);
    expect(linked.stdout, contains('Nothing changed.'));
    expect(linked.stdout, isNot(contains('Replace its contents?')));
    expect(linked.stderr, isEmpty);
    expect(config.readAsStringSync(), 'custom: echo keep\n');
    expect(manifest.readAsStringSync(), 'name: demo\nscripts: merry.yaml\n');
  });

  test('run requires a script name before the argument separator', () async {
    for (final args in [
      <String>[],
      ['--', 'unused'],
    ]) {
      final result = await merry(['run', ...args]);
      expect(result.exitCode, 1);
      expect(result.stdout, isEmpty);
      expect(result.stderr, contains('Missing script name.'));
      expect(result.stderr, contains('merry run test'));
    }
  });

  test('top-level and command help show examples', () async {
    final examples = {
      '': 'merry ls --output=json',
      'init': 'merry init --dry-run',
      'ls': 'merry ls --output=json',
      'run': 'merry run build -- --delete-conflicting-outputs',
      'source': 'merry source --absolute',
      'upgrade': 'merry upgrade',
    };
    for (final entry in examples.entries) {
      final result = await merry([if (entry.key.isNotEmpty) entry.key, '--help']);
      final output = (result.stdout as String).replaceAll('\r\n', '\n');
      expect(result.exitCode, 0);
      expect(output, contains('Examples:\n  merry '));
      expect(output, contains('  ${entry.value}'));
      expect(result.stderr, isEmpty);
      if (entry.key == 'run') {
        expect(output, contains('Usage: merry run [options] <script> [-- <script-args>...]'));
      }
    }
  });

  test('quiet run passes piped stdin through to the script', () async {
    final copyInput = Platform.isWindows ? 'findstr .' : 'cat';
    final payload = Platform.isWindows ? 'first line\r\nsecond line\r\n' : 'first line\nsecond line\n';
    manifest.writeAsStringSync('name: demo\nscripts:\n  copy-input: $copyInput\n');
    final process = await Process.start(
      Platform.resolvedExecutable,
      cliArgs(['run', '--quiet', 'copy-input']),
      workingDirectory: project.path,
    );
    final output = process.stdout.transform(utf8.decoder).join();
    final errors = process.stderr.transform(utf8.decoder).join();
    try {
      process.stdin.write(payload);
      await process.stdin.close();
      expect(await process.exitCode.timeout(const Duration(seconds: 10)), 0);
      expect(await output, payload);
      expect(await errors, isEmpty);
    } finally {
      process.kill();
    }
  });

  test('quiet run preserves child output, argument forwarding, hooks, and exit codes', () async {
    final exit = Platform.isWindows ? 'exit /b 7' : 'exit 7';
    manifest.writeAsStringSync('''
name: demo
scripts:
  prejob: echo before
  job: \$target
  target: echo
  postjob:
    - echo after 1>&2
    - $exit
''');

    final quiet = await merry(['run', '--quiet', 'job', '--', '--help']);
    expect(quiet.exitCode, 7);
    expect(const LineSplitter().convert(quiet.stdout as String).map((line) => line.trimRight()), ['before', '--help']);
    expect((quiet.stderr as String).trim(), 'after');

    final normal = await merry(['job', '--', '--help']);
    expect(normal.exitCode, quiet.exitCode);
    expect(normal.stdout, contains(r'$ echo before'));
    expect(normal.stderr, quiet.stderr);
  });
}
