# Merry

![Abstract command orchestration pipeline](.github/assets/readme-hero.png)

[![Verify](https://github.com/AndrewDongminYoo/merry/actions/workflows/verify.yml/badge.svg?branch=main)](https://github.com/AndrewDongminYoo/merry/actions/workflows/verify.yml)
[![pub.dev version](https://img.shields.io/pub/v/merry)](https://pub.dev/packages/merry)
[![pub points](https://img.shields.io/pub/points/merry)](https://pub.dev/packages/merry/score)
[![MIT license](https://img.shields.io/github/license/AndrewDongminYoo/merry)](LICENSE)
[![Dart CLI](https://img.shields.io/badge/Dart-CLI-0175C2?logo=dart&logoColor=white)](#installation)
[![Rust native library](https://img.shields.io/badge/native-Rust-000000?logo=rust&logoColor=white)](native/)

Merry is a script manager for Dart.

> **Merry** is a maintained fork of [derry](https://pub.dev/packages/derry) by [Frenco](https://github.com/frencojobs).
> All script definitions are compatible — only the CLI command changes from `derry` to `merry`.
> See [Migrating from derry](#migrating-from-derry) below.

## Overview

Merry helps you define shortcut scripts, and save you from having to type very long and forgettable long lines of scripts, again and again.

Instead of running this every time,

```bash
dart run build_runner build
```

Add this to `pubspec.yaml`,

```yaml
scripts:
  build: dart run build_runner build
```

and run

```bash
merry build
```

<br>

## Fork, License, and Credits

Merry is a maintained fork of [derry](https://pub.dev/packages/derry). This repository keeps the upstream MIT license and preserves the original `derry` copyright notice alongside Merry's own copyright notice in [LICENSE](LICENSE).

The script definition format stays compatible with `derry`, while ongoing development in this fork continues under the `merry` CLI name. Changes added in Merry include:

- command-group defaults with `(default)`
- positional argument placeholders such as `$1`, `$2`, and so on
- per-script working directories with `(workdir)`
- platform-specific keys such as `(linux)`, `(macos)`, and `(windows)`
- command aliases via `(aliases)`
- variable substitution with `${VAR}`
- JSON and VS Code task output for `merry ls`

## Acknowledgements

This project is based on `derry`, originally created by Frenco Jobs. Thanks to Frenco Jobs and the upstream `derry` contributors whose work continues in this fork. Contributors visible in the preserved project history include Phoe Lapyae, Britannio Jarrett, and lynnphayu.

<br>

## Installation

Install merry as a global dependency from [pub.dev](https://pub.dev) like this.

```bash
dart pub global activate merry
```

Then use merry to run a command from the current dart/flutter project.

```bash
merry [script]
```

<br>

## Usage

To set up a project, run `merry init` in its root.
It writes a `merry.yaml` with a starter set of scripts and links it from `pubspec.yaml`.

```bash
merry init
```

The generated scripts follow what the project actually declares — no `flutter build apk` without an `android/` directory, no `generate` without `build_runner`.

When called, merry will look for a `pubspec.yaml` file in the current directory, and will throw an error if it doesn't exist. The scripts can be declared within the `scripts` node of the `pubspec.yaml` file.

```yaml
scripts:
  build: dart run build_runner build
```

```bash
merry build
# or even with additional arguments
merry build -- --delete-conflicting-outputs
```

Use `merry run --quiet <script>` when a pipeline needs the script's stdout without merry's execution log.

<br>

## API Documentation

**Use definition file**

Scripts can be configured just inside the `pubspec.yaml` file or within a separate file. When using a separate file to configure scripts, pass the file name as the value of the `scripts` node in the `pubspec.yaml` file.

```yaml
# pubspec.yaml
scripts: merry.yaml
```

```yaml
# merry.yaml
build: dart run build_runner build
```

**Use scripts as List**

A script can either be a single string or a list of strings. If it is a list, the strings inside of the list will be executed synchronously in the given order of the list.

```yaml
build:
  - dart test
  - echo "test completed"
  - dart run build_runner build
```

**Nested scripts**

Scripts can be nested as the user needed. For example, you can use them to use different implementations of the build script based on operating system.

```yaml
build:
  windows:
    - echo 0 # do something
  mac:
    - echo 1 # do something else
```

And you can use them by calling `merry build windows` on windows and `merry build mac` on macOS.

**Pre and post scripts**

With pre & post scripts, you can easily define a script to run before and after a specific script without hassling with references. Merry automatically understands them from the names.

```yaml
prepublish:
  - cargo build && copy target blob
  - dart test
publish:
  - dart pub publish
postpublish:
  - rm -rf blob
```

**Configure script descriptions**

You can add a string to `(description)` option, which can be useful when viewing through a list of available via `merry ls -d` command. When you are using `(description)` field, you must use `(script)` field to define scripts.

```yaml
build:
  (description): script to be called after every update to x.dart file
  (scripts):
    - cat generated.txt
    - dart run build_runner build
```

**Configure multiline scripts**

Note that in the list of scripts, executions will happen in separate processes. You can use `&&` to execute multiple scripts in the same process.

```yaml
# > or | can be used to define multiline strings, this is a standard YAML syntax
build: >
  cat generated.txt &&
  dart run build_runner build

# the second line won't be called if generated.txt does not exist
```

**Use references**

When defining scripts, you can reference to other scripts via `$` syntax. These references to scripts won't be executed with a separate merry process. For example,

```yaml
test:
  - dart run test
  - echo "test completed"
build:
  - $test # instead of using merry test
  - $test --ignored # even with arguments
  - flutter build
generate:
  env:
    - echo env
release:
  - $generate:env # use nested references via :
  - $build
```

`merry test` will spawn a new merry process to execute, while references won't, reducing the time took to run dart code, and spawn that process.
But note that references will take a whole line of script. For example, you have to give a separate line for a subcommand, you can't use them together with other scripts or sandwiched in a string.

**Platform-specific scripts**

Use `(linux)`, `(macos)`, or `(windows)` keys to define platform-dependent scripts. The correct one is selected automatically at runtime; `(scripts)` is used as a fallback when no key matches the current OS.

```yaml
open:
  (linux): xdg-open .
  (macos): open .
  (windows): explorer .
```

**Default script for a command group**

When a command group is called without a sub-command, the `(default)` script is executed.

```yaml
build:
  (default): flutter build apk
  web: flutter build web
```

```bash
merry build      # runs flutter build apk
merry build web  # runs flutter build web
```

**Positional arguments**

Use `$1`, `$2`, etc. to inject individual arguments from the command line into a script. Remaining arguments not consumed by positional tokens are appended at the end.

```yaml
greet: echo Hello $1
run: dart run $1 $2
```

```bash
merry greet World   # → echo Hello World
merry run bin/main  # → dart run bin/main
```

**Working directory**

Use `(workdir)` to run a script inside a specific directory. The path is relative to the project root.

```yaml
native:
  (workdir): packages/native
  (scripts): cargo build --release
```

**Command aliases**

Use `(aliases)` to define short aliases for a command. Aliases can be a single string or a list of strings.

```yaml
install:
  (aliases): [i, in]
  (scripts): dart pub get
```

```bash
merry i   # → merry install
merry in  # → merry install
```

**Variable substitution**

Define reusable variables in a `(variables)` section at the top level or inside any command group. Reference them with `${VAR}` syntax in scripts. Environment variables are used as a fallback for undefined names.
merry splices a substituted value into the command as text, so a `(variables)` value or an environment fallback value may contain only letters, digits, spaces and `_@%+=:,./-`. merry refuses to run the script when a value contains any other character.
On Windows the allowed set drops `%`, because `cmd` expands `%VAR%` even inside quotes, and adds `\`, so a Windows path such as `C:\Users\me` passes.
On Windows the arguments that merry appends to the command are checked against the same set. They are the arguments after `--` and the arguments that a `$name` reference passes (for example `test\foo_test.dart` in `$test test\foo_test.dart`), when no `$N` consumes them. On macOS and Linux, appended arguments are single-quoted and can hold any character.
To use an environment variable that holds other characters (for example a URL with a query string) on macOS and Linux, let the shell expand it instead of merry: replace `${NAME}` with `"$NAME"`, or with `$NAME` when the placeholder is already inside double quotes (for example `tool "${NAME}"` becomes `tool "$NAME"`).
When a letter, digit or `_` follows the placeholder, end the name with a quote, or the shell reads a longer variable name: `${NAME}suffix` becomes `"$NAME"suffix`, and `"${NAME}_x"` becomes `"$NAME""_x"`.
When the placeholder is inside single quotes, close the single quotes around it, because the shell does not expand a variable inside single quotes: `'a${NAME}b'` becomes `'a'"$NAME"'b'`.

```yaml
(variables):
  OUTPUT: build/release
  MODE: release

bundle: flutter build apk --output ${OUTPUT} --${MODE}
```

**JSON output for tooling integration**

Use `--output=json` (or `-o json`) to emit a machine-readable JSON payload — useful for VS Code extensions, shell scripts, or any tool that needs to enumerate available scripts programmatically.

```bash
merry ls --output=json
```

```json
{
  "name": "my_app",
  "version": "1.0.0",
  "scripts": [
    {
      "name": "build",
      "commands": ["dart run build_runner build"],
      "description": "Regenerate all generated files"
    },
    {
      "name": "native build",
      "commands": ["cargo build --release"],
      "workdir": "packages/native"
    }
  ]
}
```

**VS Code task output**

Use `--output=tasks` to generate a VS Code `.vscode/tasks.json` file, so that every script becomes an entry in the Run Task quick pick.
Each task runs one script through the local `merry:merry` executable, so add `merry` as a dev dependency first.
A `pre`/`post` hook does not get its own task, because it already runs together with the script it belongs to.

```bash
dart pub add --dev merry
mkdir -p .vscode
dart run merry:merry ls --output=tasks > .vscode/tasks.json
```

```bash
merry ls --output=tree  # human-readable tree (default)
merry ls -o json        # machine-readable JSON
merry ls -o tasks       # VS Code tasks.json
```

**Create a starter config**

Use this command to set up merry in a project that does not have it yet.
It detects whether the project is a Flutter app, a Flutter plugin, or a plain Dart package, and generates only the scripts that project can actually run — the build targets come from the platform directories that exist, and `generate` is written only when `build_runner` is a dependency.

```bash
merry init
```

If `pubspec.yaml` points to a missing script file, `merry init` creates it at the configured path.
If it already defines scripts inline, nothing is changed at all.
Use `merry init --dry-run` to preview file changes.
In a terminal, replacing an existing script file requires confirmation.
Without a terminal, an existing linked file is kept, and an existing unlinked file stops initialization with an error.
Use `merry init --yes` to explicitly replace an existing script file without a prompt.

**List available scripts**

Use this command to see what scripts are available in the current configuration.

```bash
merry ls # --description or -d to output descriptions
```

**Check the location of the merry scripts**

Use this command to see the location (both absolute and relative) path of the merry script file. You can also use this to check if the scripts are correctly formatted or the location is correct.

```bash
merry source # --absolute or -a to show absolute path
```

**Upgrade merry**

```bash
dart pub global activate merry # or
merry upgrade # will run `dart pub global activate merry`
```

<br>

## Migrating from derry

1. Deactivate derry and install merry:
   ```bash
   dart pub global deactivate derry
   dart pub global activate merry
   ```
2. Replace all `derry` invocations with `merry`
3. Optionally rename `derry.yaml` → `merry.yaml` and update the `scripts:` value in `pubspec.yaml`
4. No changes to script definitions are required — the format is fully compatible

<br>

## Why & How

Honestly, I needed it. It was easy to make, though I had a hard time implementing the script execution. Since Dart's `Process` isn't good at executing system commands, I used Rust with the help of _Foreign Function Interfaces_. For execution, currently `cmd` is used for Windows and `bash` is used for Linux and Mac.

<br>

## Currently Supported Platforms

64bit Linux, Windows, and Mac are currently supported.
