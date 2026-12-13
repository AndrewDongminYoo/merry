import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:merry/commands.dart';
import 'package:merry/error.dart';
import 'package:merry/version.dart';

class _MerryCommandRunner extends CommandRunner<int> {
  _MerryCommandRunner() : super('merry', 'A script runner/manager for dart.');

  @override
  String get usageFooter => '\nExamples:\n  merry ls --output=json\n  merry run test';
}

Future<void> main(List<String> arguments) async {
  final exitCode = await runMerry(arguments);
  exit(exitCode);
}

Future<int> runMerry(List<String> arguments) async {
  final runner = _MerryCommandRunner();

  runner
    ..addCommand(RunCommand())
    ..addCommand(InitCommand())
    ..addCommand(ListCommand())
    ..addCommand(UpgradeCommand())
    ..addCommand(SourceCommand())
    ..argParser.addFlag(
      'version',
      abbr: 'v',
      negatable: false,
      help: 'output the version number',
    );

  try {
    if (runner.parse(arguments)['version'] as bool) {
      stdout.writeln('merry version: $packageVersion');
      return 0;
    }

    return await runner.run(arguments) ?? 0;
    // ignore: avoid_catching_errors
  } on MerryError catch (error) {
    handleError(error);
    return 1;
  } catch (exception) {
    if (exception is UsageException && exception.message.startsWith('Could not find a command named')) {
      return await runMerry(['run', ...arguments]);
    } else {
      stderr.writeln(exception);
      return 1;
    }
  }
}
