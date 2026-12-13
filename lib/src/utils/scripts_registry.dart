import 'dart:io' show Platform, stdout;

import 'package:merry/bindings.dart' as bindings;
import 'package:merry/error.dart' show ErrorCode, MerryError;
import 'package:merry/src/utils/command_echo.dart' show formatCommandEcho;
import 'package:merry/src/utils/json_map.dart';
import 'package:merry/src/utils/positional_args.dart' show applyPositionalArgs;
import 'package:merry/src/utils/shell_quote.dart' show assertShellInert, shellChangeDirectory, shellQuote;
import 'package:merry/utils.dart'
    show
        Definition,
        JsonMap,
        JsonMapExtension,
        Reference,
        aliasesDefinitionKey,
        collectVariables,
        referencePrefix,
        runnableScripts,
        scriptsDefinitionKey,
        substituteVariables;
import 'package:tint/tint.dart';

final _metaKeyPattern = RegExp(r'^\(\w+\)$');
const _sigintExitCode = 130;

/// Join a list of [String] with Space as delimiter.
String _joinStrings(List<String> list) => list.map((s) => s.trim()).join(' ');

/// Quotes the extra arguments that no `$N` consumed, for appending to the
/// command.
///
/// The extra arguments are the arguments after `--` and the arguments that a
/// `$name` reference passes. They are merged before this point, the same way
/// a `$N` token reads both.
///
/// On Windows `cmd` honors no escape for `"` and expands `%` inside quotes, so
/// [shellQuote] cannot keep an arbitrary value inert there. Each argument must
/// pass [assertShellInert] first. On POSIX the single-quote form is sound, so
/// the arguments are quoted as before.
List<String> _quoteAppended(List<String> args) {
  if (Platform.isWindows) {
    for (var i = 0; i < args.length; i++) {
      assertShellInert(args[i], 'appended argument ${i + 1}');
    }
  }
  return args.map(shellQuote).toList();
}

/// Prints [echo] the way the command is announced before it runs: `$ `, the
/// dimmed text, then an empty line.
///
/// This runs outside the injectable `runCommand`, so a stubbed runner still
/// echoes. The flush keeps the echo ahead of the command's own output, which
/// the native runner writes to the same stdout directly.
Future<void> _echoCommand(String echo) async {
  stdout
    ..writeln('\$ ${echo.dim()}')
    ..writeln();
  await stdout.flush();
}

/// A class that holds scripts and provides utilities
/// to work with them.
class ScriptsRegistry {
  /// A map of scripts retrieved from `pubspec.yaml`.
  final JsonMap scripts;

  /// Runs a single command string, returning its exit code. Injectable so the
  /// hook/list control flow can be unit-tested without spawning a real shell.
  final Future<int> Function(String) _runCommand;
  final bool _echoCommands;

  /// Constructs a [ScriptsRegistry] from a [JsonMap].
  ScriptsRegistry(
    JsonMap scriptsMap, {
    bool echoCommands = true,
    Future<int> Function(String)? runCommand,
  }) : scripts = scriptsMap,
       _echoCommands = echoCommands,
       _runCommand = runCommand ?? bindings.runScript;

  /// A list of all possible paths,
  /// used as a mean of memoization.
  List<String>? _paths;

  /// Returns all valid paths to access values from the scripts map.
  List<String> getPaths() {
    return _paths ??= scripts.getPaths();
  }

  /// Previous search results,
  /// used as a mean of memoization.
  final Map<String, dynamic> _searchResults = {};

  /// Searches for a given path in the scripts map.
  dynamic lookup(String path) {
    return _searchResults[path] ??= scripts.lookup(path);
  }

  /// Previously serialized definitions,
  /// used as a mean of memoization.
  final Map<String, Definition> _serializedDefinitions = {};

  /// Get a serialized [Definition] for a script string if it exists.
  /// This function will throw errors if the script is not defined
  /// or if the script is not valid.
  Definition getDefinition(String scriptString) {
    if (!_serializedDefinitions.containsKey(scriptString)) {
      final scriptFound = lookup(scriptString);

      /// for when script is not defined at all
      if (scriptFound == null) {
        throw MerryError(
          type: ErrorCode.scriptNotDefined,
          body: {'script': scriptString, 'suggestions': getPaths()},
        );
      }

      // for when script is not a type we want
      if (scriptFound is! Map && scriptFound is! List && scriptFound is! String) {
        throw MerryError(
          type: ErrorCode.invalidScript,
          body: {'script': scriptString},
        );
      }

      // for when script is a map
      if (scriptFound is Map) {
        final scripts = runnableScripts(scriptFound);

        if (scripts == null) {
          throw MerryError(
            type: ErrorCode.invalidScript,
            body: {'script': scriptString, 'paths': getPaths()},
          );
        }

        // keep the surrounding (description)/(workdir) when the commands come
        // from a platform or (default) key instead of (scripts)
        _serializedDefinitions[scriptString] = Definition.from({
          ...scriptFound,
          scriptsDefinitionKey: scripts,
        });
      } else {
        _serializedDefinitions[scriptString] = Definition.from(scriptFound);
      }
    }

    return _serializedDefinitions[scriptString]!;
  }

  /// Previously constructed references,
  /// used as a mean of memoization.
  final Map<String, Reference> _references = {};

  /// Lazily-collected variable map from all `(variables)` sections.
  Map<String, String>? _variables;

  /// Returns the collected variable map, building it lazily on first call.
  Map<String, String> getVariables() {
    return _variables ??= collectVariables(scripts);
  }

  /// Compute [Reference] parts from a script string.
  Reference getReference(String scriptString) {
    return _references[scriptString] ??= Reference.from(scriptString);
  }

  /// Lazily-built map of alias → canonical script path.
  Map<String, String>? _aliasMap;

  /// Builds a flat alias → canonical path map by recursively scanning [map].
  Map<String, String> _collectAliases(JsonMap map, String prefix) {
    final result = <String, String>{};

    for (final key in map.keys) {
      if (_metaKeyPattern.hasMatch(key)) continue;

      final fullPath = prefix.isEmpty ? key : '$prefix $key';
      final value = map[key];

      if (value is Map) {
        final jsonValue = value.asJsonMap();
        final raw = jsonValue[aliasesDefinitionKey];
        if (raw != null) {
          final aliasList = raw is List ? raw.map((e) => e.toString()).toList() : [raw.toString()];
          for (final alias in aliasList) {
            final aliasPath = prefix.isEmpty ? alias : '$prefix $alias';
            result[aliasPath] = fullPath;
          }
        }
        result.addAll(_collectAliases(jsonValue, fullPath));
      }
    }
    return result;
  }

  /// Returns the alias map, building it lazily on first call.
  Map<String, String> getAliasMap() {
    return _aliasMap ??= _collectAliases(scripts, '');
  }

  /// Returns the canonical script path for [script], resolving aliases.
  String _resolveAlias(String script) {
    return getAliasMap()[script] ?? script;
  }

  /// Runs a script from the scripts map if it exists.
  Future<int> runScript(String script, {List<String> extra = const []}) {
    return _runScriptWithReferences(script, extra: extra, ancestors: const []);
  }

  /// Runs [script] while tracking the chain of `$reference` hops in
  /// [ancestors], so a reference loop is reported as an error instead of
  /// recursing until the stack is exhausted.
  Future<int> _runScriptWithReferences(
    String script, {
    required List<String> ancestors,
    List<String> extra = const [],
    bool stopOnFirstFailure = false,
  }) async {
    final canonical = _resolveAlias(script);

    final cycleStart = ancestors.indexOf(canonical);
    if (cycleStart != -1) {
      throw MerryError(
        type: ErrorCode.circularReference,
        body: {
          'cycle': [...ancestors.sublist(cycleStart), canonical],
        },
      );
    }
    final path = [...ancestors, canonical];

    final preScript = lookup('pre$canonical');
    if (preScript != null) {
      // A pre-hook gates the main script, so its list must fail fast: an early
      // failure cannot be masked by a later command's success (#18). Any
      // non-zero exit — including a SIGINT's 130 (#23) — aborts before main.
      final preExitCode = await _runScript(
        'pre$canonical',
        stopOnFirstFailure: true,
        ancestors: path,
      );
      if (preExitCode != 0) return preExitCode;
    }

    final exitCode = await _runScript(
      canonical,
      extra: extra,
      stopOnFirstFailure: stopOnFirstFailure,
      ancestors: path,
    );
    if (exitCode == _sigintExitCode) return exitCode;

    final postScript = lookup('post$canonical');
    if (postScript != null) {
      final postExitCode = await _runScript('post$canonical', ancestors: path);
      if (postExitCode == _sigintExitCode) return postExitCode;
      // A failing post-hook fails the script, but the main script's own
      // failure comes first and is the code reported (#51).
      if (exitCode == 0) return postExitCode;
    }

    return exitCode;
  }

  Future<int> _runScript(
    String scriptString, {
    required List<String> ancestors,
    List<String> extra = const [],
    bool stopOnFirstFailure = false,
  }) async {
    final definition = getDefinition(scriptString);
    var firstFailure = 0;

    for (final script in definition.scripts) {
      final int exitCode;
      if (script.startsWith(referencePrefix)) {
        final ref = getReference(script);
        exitCode = await _runScriptWithReferences(
          ref.script,
          extra: [...ref.extra, ...extra],
          ancestors: ancestors,
          stopOnFirstFailure: stopOnFirstFailure,
        );
      } else {
        // replace all \$ with $, they are not valid references
        var normalizedScript = script.replaceAll(
          '\\$referencePrefix',
          referencePrefix,
        );
        // prepend cd if a workdir is specified
        if (definition.workdir != null) {
          final cdCmd = shellChangeDirectory(definition.workdir!);
          normalizedScript = '$cdCmd $normalizedScript';
        }
        // the echo shows this template, so a substituted value (a CI token,
        // a command-line argument) does not land in the output
        final template = normalizedScript;
        // apply ${VAR} substitution using (variables) definitions and env
        normalizedScript = substituteVariables(
          normalizedScript,
          getVariables(),
        );
        final positional = applyPositionalArgs(normalizedScript, extra);
        final command = _joinStrings([positional.key, ..._quoteAppended(positional.value)]);
        if (_echoCommands) await _echoCommand(formatCommandEcho(template, positional.value));
        exitCode = await _runCommand(command);
      }

      // Stop the list on a SIGINT (130) so Ctrl+C ends the sequence even in
      // `multiple` mode (#23); otherwise stop on the first failure only when the
      // caller demands it (a pre-hook gate, whose later command's success must
      // not mask an earlier failure) or when `(execution): once` asks for
      // fail-fast. `multiple` still runs every command that merely fails, but
      // reports the first failure so a later success cannot mask it (#50).
      if (exitCode == _sigintExitCode) return exitCode;
      if (exitCode != 0) {
        if (firstFailure == 0) firstFailure = exitCode;
        if (stopOnFirstFailure || definition.execution == 'once') break;
      }
    }

    return firstFailure;
  }
}
