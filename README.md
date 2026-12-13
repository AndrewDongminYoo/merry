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

This repository preserves the original `derry` copyright notice alongside Merry's own copyright notice in [LICENSE](LICENSE).

Merry extends the original script definition format with:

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

Install Merry globally from [pub.dev](https://pub.dev/packages/merry).

```bash
dart pub global activate merry
```

Check the installation with `merry --help`.

This README describes the current source tree.
Use `merry init --help` and `merry run --help` to check which options your installed release supports.

<br>

## Usage

To set up a project, run `merry init` in its root.
For a project without a `scripts` entry, it generates `merry.yaml` and links it from `pubspec.yaml`.
See [Create a starter config](#create-a-starter-config) for existing configurations and non-interactive use.

```bash
merry init
```

You can also define scripts directly under `scripts` in `pubspec.yaml`.

```yaml
scripts:
  build: dart run build_runner build
  greet: echo Hello
```

```bash
merry build
merry run greet -- World
```

Use `merry run <script>` when a script name matches a built-in command such as `run` or `ls`.
Use `merry run --quiet <script>` to suppress Merry's execution banner and command echoes while keeping the script's streams and exit status.

<br>

## API Documentation

### Use a definition file

To keep scripts in a separate file, set `scripts` in `pubspec.yaml` to a path inside the project.

```yaml
# pubspec.yaml
scripts: merry.yaml
```

```yaml
# merry.yaml
build: dart run build_runner build
```

### Use a list of commands

A script can be a single command or a list of commands.
By default, Merry runs the list in order and returns the first failure code after the list finishes.
Set `(execution): once` on a script definition to stop the list on the first failure.

```yaml
build:
  - dart test
  - echo "test completed"
  - dart run build_runner build
```

### Nested scripts

Group related scripts under a shared name and pass the full script name to Merry.

```yaml
build:
  debug: echo Debug build
  release: echo Release build
```

Run `merry build debug` or `merry build release`.

### Pre and post scripts

Prefix a script's name with `pre` or `post` to run a hook before or after the main script.

```yaml
precheck: echo Starting checks
check: dart analyze
postcheck: echo Checks finished
```

### Configure script descriptions

Use `(description)` to label a script in `merry ls -d`.
In a standard script definition, put the commands under `(scripts)`.

```yaml
build:
  (description): script to be called after every update to x.dart file
  (scripts):
    - cat generated.txt
    - dart run build_runner build
```

### Configure multiline scripts

Each command in a list runs in a separate process.
Use `&&` within one command string to run shell commands in the same process.

```yaml
# > or | can be used to define multiline strings, this is a standard YAML syntax
build: >
  cat generated.txt &&
  dart run build_runner build

# the second line won't be called if generated.txt does not exist
```

### Use references

Use `$name` to call another configured script in the same Merry process.
Write the reference and its optional arguments as a separate list item.

```yaml
test: dart test
build:
  - $test --reporter expanded
  - flutter build web
generate:
  env:
    - echo env
release:
  - $generate:env # use nested references via :
  - $build
```

### Platform-specific scripts

Use `(linux)`, `(macos)`, or `(windows)` to select commands for the current OS.
When no platform-specific commands apply, Merry tries `(scripts)` and then `(default)`.

```yaml
open:
  (linux): xdg-open .
  (macos): open .
  (windows): explorer .
```

### Default script for a command group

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

### Positional arguments

Use `$1`, `$2`, and so on to substitute individual arguments after `--` into a script.
Merry appends arguments that no positional token consumes.
Positional values follow the character restrictions described under [Variable substitution](#variable-substitution).

```yaml
greet: echo Hello $1
run: dart run $1
```

```bash
merry run greet -- World              # runs echo Hello World
merry run run -- bin/main.dart        # runs dart run bin/main.dart
```

### Working directory

Use `(workdir)` to run a script inside a specific directory.
Relative paths start at the project root.

```yaml
native:
  (workdir): packages/native
  (scripts): cargo build --release
```

### Command aliases

Use `(aliases)` to define a short name or list of short names for a script.

```yaml
install:
  (aliases): [i, in]
  (scripts): dart pub get
```

```bash
merry i   # → merry install
merry in  # → merry install
```

### Variable substitution

Define reusable variables in `(variables)` and reference them with `${VAR}` in scripts.
Merry uses environment variables as a fallback for undefined names.
Substituted variables and positional values may contain only letters, digits, spaces, and `_@%+=:,./-` on macOS and Linux.
On Windows the allowed set drops `%`, because `cmd` expands `%VAR%` even inside quotes, and adds `\`, so a Windows path such as `C:\Users\me` passes.
The Windows restrictions also apply to appended arguments from `--` or a `$name` reference when no positional token consumes them.
On macOS and Linux, Merry quotes appended arguments when needed.
To use an environment variable that holds other characters (for example a URL with a query string) on macOS and Linux, let the shell expand it instead of merry: replace `${NAME}` with `"$NAME"`, or with `$NAME` when the placeholder is already inside double quotes (for example `tool "${NAME}"` becomes `tool "$NAME"`).
When a letter, digit or `_` follows the placeholder, end the name with a quote, or the shell reads a longer variable name: `${NAME}suffix` becomes `"$NAME"suffix`, and `"${NAME}_x"` becomes `"$NAME""_x"`.
When the placeholder is inside single quotes, close the single quotes around it, because the shell does not expand a variable inside single quotes: `'a${NAME}b'` becomes `'a'"$NAME"'b'`.

```yaml
(variables):
  OUTPUT: build/release
  MODE: release

bundle: flutter build apk --output ${OUTPUT} --${MODE}
```

### JSON output for tooling integration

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

### VS Code task output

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

### Create a starter config

`merry init` detects Flutter apps, Flutter plugins, and plain Dart packages.
It adds build targets for existing platform directories and a `generate` script when the project depends on `build_runner`.

```bash
merry init
```

- If `pubspec.yaml` points to a missing script file, Merry creates it at the configured path.
- If `pubspec.yaml` defines scripts inline, Merry preserves them.
- In a terminal, Merry asks before replacing an existing script file.
- Without a terminal, Merry keeps an existing linked file and reports an error if an unlinked `merry.yaml` already exists.
- Use `merry init --dry-run` to preview the result without writing files.
- Use `merry init --yes` to replace an existing script file without a prompt.

### List available scripts

Use this command to see what scripts are available in the current configuration.

```bash
merry ls # --description or -d to output descriptions
```

### Check the location of the merry scripts

`merry source` prints the path to the script config and checks that Merry can read it.
Use `--absolute` for an absolute path or `--no-check` to print the configured path without loading the script config.

```bash
merry source # --absolute or -a to show absolute path
```

### Upgrade merry

```bash
dart pub global activate merry # or
merry upgrade # will run `dart pub global activate merry`
```

<br>

## Migrating from derry

1. Deactivate derry and install Merry.
   ```bash
   dart pub global deactivate derry
   dart pub global activate merry
   ```
2. Replace `derry` invocations with `merry`.
3. Keep your existing script config path, or rename `derry.yaml` to `merry.yaml` and update `scripts` in `pubspec.yaml`.
4. Check positional arguments and variable values against Merry's character restrictions.

<br>

## Why & How

Merry started as a way to save frequently used commands.
The CLI uses Dart FFI to invoke a Rust library that runs the configured shell commands.

## Currently Supported Platforms

Merry ships native libraries for Linux x64, macOS x64 and ARM64, and Windows x64.
It runs scripts with Bash on Linux and macOS and with `cmd` on Windows.
