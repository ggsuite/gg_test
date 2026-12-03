// @license
// Copyright (c) ggsuite
//
// Use of this source code is governed by terms that can be
// found in the LICENSE file in the root of this package.

import 'dart:io';

import 'package:gg_console_colors/gg_console_colors.dart';
import 'package:gg_lang/gg_lang.dart';
import 'package:gg_log/gg_log.dart';
import 'package:gg_process/gg_process.dart';
import 'package:gg_status_printer/gg_status_printer.dart';
import 'package:mocktail/mocktail.dart' as mocktail;

// #############################################################################

/// Runs the test suite of a TypeScript project.
///
/// When the project's `package.json` declares a `test` script, that script is
/// run (`<pm> run test`) so a cross-language bridge repo can chain its Dart
/// and TypeScript suites. Otherwise it falls back to `vitest run --coverage`.
///
/// The coverage gate is delegated to the script / Vitest itself — projects
/// express their thresholds in `vitest.config.{ts,mts}` (`thresholds` +
/// `checkCoverage`), so this runner only needs to fail when the command fails.
///
/// Vitest reads `VITEST_MAX_WORKERS` after it has resolved the config, so the
/// runner caps the test files it runs at the same time through that variable,
/// whatever the script calls vitest with.
class TypeScriptTestRunner {
  /// Constructor.
  const TypeScriptTestRunner({this.processWrapper = const GgProcessWrapper()});

  /// Example instance for tests — uses the real default process wrapper.
  factory TypeScriptTestRunner.example() => const TypeScriptTestRunner();

  /// The process wrapper used to execute shell processes.
  final GgProcessWrapper processWrapper;

  /// Runs the project's `test` script (or `vitest run --coverage` as a
  /// fallback) via the detected package manager. Throws on failure.
  ///
  /// [workers] is how many test files vitest runs at the same time; without
  /// it, vitest decides. At least one test file runs, whatever the number.
  Future<void> run({
    required Directory directory,
    required GgLog ggLog,
    int? workers,
  }) async {
    final pm = detectTypeScriptPackageManager(directory);

    final ({String executable, List<String> args}) cmd;
    final String label;
    if (hasNpmScript(directory, 'test')) {
      // Prefer the project's own test script when one is defined.
      cmd = pm.runCommand('test');
      label = '${cmd.executable} ${cmd.args.join(' ')}';
    } else {
      cmd = pm.execCommand('vitest', ['run', '--coverage']);
      label = 'vitest run --coverage';
    }

    final statusPrinter = GgStatusPrinter<void>(
      message: 'Running "$label"',
      ggLog: ggLog,
      dark: true,
    );
    statusPrinter.status = GgStatusPrinterStatus.running;

    final result = await processWrapper.run(
      cmd.executable,
      cmd.args,
      workingDirectory: directory.path,
      environment: workers == null
          ? null
          : {'VITEST_MAX_WORKERS': '${workers < 1 ? 1 : workers}'},
      // Node tooling ships as `.cmd`/`.ps1` launchers on Windows, which
      // `dart:io` can only resolve via the shell.
      runInShell: true,
    );

    statusPrinter.status = result.exitCode == 0
        ? GgStatusPrinterStatus.success
        : GgStatusPrinterStatus.error;

    if (result.exitCode == 0) {
      return;
    }

    final stdout = result.stdout as String;
    final stderr = result.stderr as String;
    if (stdout.isNotEmpty) ggLog(stdout.trimRight());
    if (stderr.isNotEmpty) ggLog(stderr.trimRight());

    throw Exception(
      [
        'Tests failed',
        yellow('Run "${blue(label)}" to see details.'),
      ].join('\n'),
    );
  }
}

// .............................................................................
/// A mocktail mock.
class MockTypeScriptTestRunner extends mocktail.Mock
    implements TypeScriptTestRunner {}
