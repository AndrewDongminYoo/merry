import 'dart:io' show stdout;

import 'package:args/command_runner.dart';
import 'package:merry/src/utils/display_safe.dart';
import 'package:merry/src/utils/pubspec.dart';
import 'package:merry/src/utils/scripts_registry.dart';
import 'package:tint/tint.dart';

@Deprecated('Use RunCommand instead.')
typedef RunCommmand = RunCommand;

/// Runs a configured script and prints its execution log unless quiet mode is enabled.
class RunCommand extends Command<int> {
  RunCommand() {
    argParser.addFlag('quiet', help: 'suppress the banner and command echoes', negatable: false);
  }

  @override
  String get name => 'run';

  @override
  String get description => 'find the script definition and execute it';

  String get _commandPath => super.invocation.replaceFirst(RegExp(r' \[arguments\]$'), '');

  @override
  String get invocation => '$_commandPath [options] <script> [-- <script-args>...]';

  @override
  String get usageFooter =>
      '\nExamples:\n  $_commandPath --quiet test\n  $_commandPath build -- --delete-conflicting-outputs';

  @override
  Future<int> run() async {
    final args = argResults!;
    final separator = args.arguments.indexOf('--');
    final extra = separator < 0 ? const <String>[] : args.arguments.sublist(separator + 1);
    // ArgParser includes the arguments after `--` in `rest`.
    final script = args.rest.take(args.rest.length - extra.length).join(' ').trim();
    if (script.isEmpty) usageException('Missing script name. Try `$_commandPath test`.');

    final quiet = args.flag('quiet');
    final pubspec = Pubspec();
    final info = await pubspec.getInfo();
    final scripts = await pubspec.getScripts();
    final registry = ScriptsRegistry(scripts, echoCommands: !quiet);

    if (!quiet) {
      stdout.writeln('> ${displaySafe('$info')} ${displaySafe(script)}'.bold());
    }
    return registry.runScript(script, extra: extra);
  }
}
