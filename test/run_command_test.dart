import 'package:args/command_runner.dart';
import 'package:merry/commands.dart';
import 'package:test/test.dart';

class _ScriptsCommand extends Command<int> {
  @override
  String get name => 'scripts';

  @override
  String get description => 'Manage scripts.';
}

void main() {
  test('deprecated RunCommmand alias remains constructible', () {
    expect(RunCommmand(), isA<RunCommand>());
  });

  test('run help keeps the path of a nested command', () {
    final run = RunCommand();
    CommandRunner<int>('custom', 'A custom runner.').addCommand(_ScriptsCommand()..addSubcommand(run));

    expect(run.usage, contains('Usage: custom scripts run [options] <script> [-- <script-args>...]'));
    expect(run.usage, contains('  custom scripts run --quiet test'));
  });
}
