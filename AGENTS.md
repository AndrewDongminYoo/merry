# Repository Guidelines

## Codebase

- Start with `bin/merry.dart` for CLI dispatch and `lib/src/commands/` for individual commands.
  The runner forwards unknown command names to `run`.
  When generating an invocation for a configured script, use `merry run <script>` so built-in command names do not take precedence.
- Follow `lib/src/utils/pubspec.dart` for config loading, `lib/src/utils/definition.dart` for metadata keys, and `lib/src/utils/scripts_registry.dart` for script resolution and execution.
  Create a fresh `ScriptsRegistry` for each configuration or test case because its caches are instance-local.
- Keep argument parsing, config checks, and user-facing diagnostics in Dart.
  `lib/src/error/` defines typed CLI errors, and `lib/src/bindings/run_script.dart` calls the Rust shell runner in `native/src/lib.rs` through the checked-in blobs.
- Keep user-facing usage and configuration examples in the [README](README.md#api-documentation).

## Develop and verify

- Run `dart pub get`, `dart analyze`, and `dart test` from the repository root.
  Run a focused test with `dart test test/cli_test.dart` and format edited Dart files with `dart format <files>`.
- Use `dart run bin/merry.dart ls -d` to inspect the repository scripts and `example/` for a sample project.
- Regenerate the Mockito fixtures with `dart run build_runner build` after changing `@GenerateMocks`.
  Keep generated mocks next to their test files.
- Inject `runCommand` in `ScriptsRegistry` unit tests for execution order and failure handling.
  Use a separate CLI process to verify the real native runner's stdout, stderr, stdin, and exit status.
  Use a pseudoterminal for interactive prompts, Ctrl+C, and terminal job control.
- Follow the repository's Dart analysis rules and naming conventions.
  Keep tests in `test/` and name them `*_test.dart`.
- Keep dependency lower bounds resolvable on the minimum SDK declared in `pubspec.yaml`.
  The [Verify workflow](.github/workflows/verify.yml) checks Linux, Windows, and the minimum SDK.

## Native builds

- Build the Rust crate locally with `cargo build --manifest-path native/Cargo.toml --release` when testing native changes.
  To exercise the local build through the CLI, use the matching `build` script in `merry.yaml` and keep the resulting host-only blob out of commits.
- Rebuild the full blob set through the manual [Compile blobs workflow](.github/workflows/build.yml) before merging changes to the native build inputs.
  Dispatch from the change branch and merge the resulting blob update into that branch before merging the parent PR.
  Releases load the checked-in blobs from `lib/src/blobs/`.
- Run `.github/scripts/check-blobs.sh` to compare the Git index's native build inputs with the recorded blob stamp.
  The Verify and [Publish workflows](.github/workflows/publish.yml) run the same check.

## GitHub changes

- Pass `--repo AndrewDongminYoo/merry` to `gh` commands that accept it.
- Use short, imperative Conventional Commit subjects.
- Explain user-visible CLI changes in the PR, link the relevant issue, list affected platforms for native changes, and include sample output for changes to rendered CLI output or JSON.
