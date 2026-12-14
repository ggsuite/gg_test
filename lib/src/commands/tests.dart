// @license
// Copyright (c) ggsuite
//
// Use of this source code is governed by terms that can be
// found in the LICENSE file in the root of this package.

import 'dart:convert';
import 'dart:io';

import 'package:gg_args/gg_args.dart';
import 'package:gg_console_colors/gg_console_colors.dart';
import 'package:gg_is_flutter/gg_is_flutter.dart';
import 'package:gg_lang/gg_lang.dart';
import 'package:gg_log/gg_log.dart';
import 'package:gg_process/gg_process.dart';
import 'package:gg_status_printer/gg_status_printer.dart';
import 'package:gg_test/gg_test.dart';
import 'package:path/path.dart';
import 'package:recase/recase.dart';
import 'package:mocktail/mocktail.dart';

typedef _Report = Map<String, Map<int, int>>;
typedef _MissingLines = Map<String, List<int>>;
typedef _TaskResult = (int, List<String>, List<String>);

// #############################################################################

/// Runs dart test on the source code
class Tests extends DirCommand<void> {
  /// Constructor
  Tests({
    required super.ggLog,
    this.processWrapper = const GgProcessWrapper(),
    TypeScriptTestRunner? typeScriptTestRunner,
    this.concurrency,
    this.timeoutFactor,
  }) : _typeScriptTestRunner =
           typeScriptTestRunner ?? const TypeScriptTestRunner(),
       super(name: 'tests', description: 'Runs the project test suite.');

  final TypeScriptTestRunner _typeScriptTestRunner;

  /// How many test files a run loads and runs at the same time, asked when
  /// a run starts. Without it, or when it answers null, the test runner
  /// decides: dart test takes half of the processors, vitest all but one.
  ///
  /// For a caller that tests several packages at the same time. Every run
  /// assumes the machine for itself; several of them together start a
  /// multiple of the test files it can serve, and tests that start
  /// processes then need so long that they run into their timeout. With a
  /// share per run, all runs together start what one run alone would.
  final int? Function()? concurrency;

  /// How many times its usual time a test of a Dart package may take, asked
  /// when a run starts. Without it, or when it answers null, the timeouts
  /// are those of the test runner: 30 seconds per test unless the package
  /// says otherwise.
  ///
  /// For a caller that tests several packages at the same time. A timeout
  /// is there to end a test that hangs, and it is set for a machine the
  /// test run has for itself. Next to other test runs every test takes
  /// longer — a test that needs ten seconds alone ran into its timeout —
  /// so the caller says how much longer is still no hang.
  final int? Function()? timeoutFactor;

  /// Pathes that will be excluded vom coverage
  static final foldersExcludedFromCoverage = ['l10n'];

  // ...........................................................................
  /// Executes the command
  ///
  /// Every call runs on an instance of its own, because a run keeps its
  /// state in the instance — its messages and the folders it works on. So
  /// several directories can be tested at the same time, and no run reports
  /// the messages of the one before.
  @override
  Future<void> get({required Directory directory, required GgLog ggLog}) =>
      Tests(
        ggLog: this.ggLog,
        processWrapper: processWrapper,
        typeScriptTestRunner: _typeScriptTestRunner,
        concurrency: concurrency,
        timeoutFactor: timeoutFactor,
      )._run(directory: directory, ggLog: ggLog);

  // ...........................................................................
  Future<void> _run({
    required Directory directory,
    required GgLog ggLog,
  }) async {
    await check(directory: directory);

    // Cross-language bridge repos (pubspec.yaml + package.json + tsconfig)
    // are tested as TypeScript, so their package.json `test` script runs.
    // `checkProjectType` encodes the bridge → TypeScript rule in one place.
    final projectType = checkProjectType(directory);
    if (projectType == ProjectType.none) {
      final statusPrinter = GgStatusPrinter<void>(
        message: 'Skipping tests (no project manifest)',
        ggLog: ggLog,
        dark: true,
      );
      statusPrinter.status = GgStatusPrinterStatus.success;
      return;
    }
    if (projectType == ProjectType.typescript) {
      await _typeScriptTestRunner.run(
        directory: directory,
        ggLog: ggLog,
        workers: concurrency?.call(),
      );
      return;
    }

    // Save directories
    _coverageDir = Directory(join(directory.path, 'coverage'));
    _srcDir = Directory(join(directory.path, 'lib', 'src'));
    // Init status printer
    final isFlutter = isFlutterDir(directory);
    final statusPrinter = GgStatusPrinter<void>(
      message: isFlutter
          ? 'Running "flutter test --coverage"'
          : 'Running "dart test"',
      ggLog: ggLog,
      dark: true,
    );

    statusPrinter.status = GgStatusPrinterStatus.running;

    // Announce the command
    final result = await _task(directory);
    final (code, messages, errors) = result;
    final success = code == 0;

    statusPrinter.status = success
        ? GgStatusPrinterStatus.success
        : GgStatusPrinterStatus.error;

    if (!success) {
      _logErrors(messages, errors, ggLog);
    }

    if (code != 0) {
      final command = blue('${isFlutter ? 'flutter' : 'dart'} test');
      throw Exception(
        ['Tests failed', cDetail('Run "$command" to see details.')].join('\n'),
      );
    }
  }

  /// The process wrapper used to execute shell processes
  final GgProcessWrapper processWrapper;

  final _errors = <String>[];
  final _messages = <String>[];
  late Directory _coverageDir;
  late Directory _srcDir;

  // ...........................................................................
  /// Logs what went wrong to [ggLog], the log of the run: next to the
  /// status line of that run, also when several runs log at the same time.
  void _logErrors(List<String> messages, List<String> errors, GgLog ggLog) {
    final errorMsg = errors.where((e) => e.isNotEmpty).join('\n');
    final stdoutMsg = messages.where((e) => e.isNotEmpty).join('\n');

    if (errorMsg.isNotEmpty) {
      ggLog(errorMsg); // coverage:ignore-line
    }
    if (stdoutMsg.isNotEmpty) {
      ggLog(stdoutMsg);
    }
  }

  // ..........................................................................
  _Report _generateReport(Directory dir) {
    return isFlutterDir(dir)
        ? _generateFlutterReport(dir)
        : _generateDartReport(dir);
  }

  // ...........................................................................
  _Report _generateDartReport(Directory dir) {
    // Iterate all 'dart.vm.json' files within coverage directory
    final coverageFiles = _coverageDir
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) {
          return file.path.endsWith('dart.vm.json');
        })
        .toList();

    final relativeCoverageFiles = coverageFiles.map((file) {
      return relative(file.path, from: dir.path);
    }).toList();

    // Prepare result
    final result = _Report();

    // Identify the current package so we don't pick up coverage entries from
    // dependencies that happen to share a relative file path with us.
    final packageName = _readPackageName(dir);

    // Collect coverage data
    for (final coverageFile in relativeCoverageFiles) {
      final testFile = coverageFile
          .replaceAll('.vm.json', '')
          .replaceAll('coverage/'.os, '');
      var implementationFile = implementationFileOf(testFile);

      final implementationFileExists = File(join(dir.path, implementationFile))
          .existsSync();

      // Workaround: In some cases dart tests adds old coverage files
      if (!implementationFileExists) {
        continue;
      }

      final implementationFileWithoutLib = implementationFile.replaceAll(
        'lib/'.os,
        '',
      );

      final fileContent = File(join(dir.path, coverageFile)).readAsStringSync();
      final coverageData = jsonDecode(fileContent);

      // Iterate coverage data
      final entries = coverageData['coverage'] as List<dynamic>;
      final entriesForImplementationFile = <dynamic>[];
      for (final entry in entries) {
        final source = entry['source'] as String;
        if (isCoverageSourceForOwnFile(
          source: source,
          packageName: packageName,
          implementationFileWithoutLib: implementationFileWithoutLib,
        )) {
          entriesForImplementationFile.add(entry);
        }
      }

      // Write data for implementation file
      implementationFile = join(dir.path, implementationFile);

      // Write missing lines into the file
      for (final entry in entriesForImplementationFile) {
        // Read script

        // Create an entry for the file
        result[implementationFile] ??= {};
        late Map<int, int> summaryForScript = result[implementationFile]!;
        final ignoredLines = _ignoredLines(implementationFile);

        // Collect hits for all lines
        var hits = entry['hits'] as List<dynamic>;
        for (var i = 0; i < hits.length; i += 2) {
          final line = hits[i] as int;
          final isIgnored = ignoredLines[line];
          if (isIgnored) continue;
          final hitCount = hits[i + 1] as int;
          // Find or create summary for line
          final existingHits = summaryForScript[line] ?? 0;
          summaryForScript[line] = existingHits + hitCount;
        }
      }
    }

    return result;
  }

  // ...........................................................................
  /// Reads the `name:` field from the package's pubspec.yaml. Returns `null`
  /// if the manifest is missing or malformed — callers fall back to the
  /// legacy permissive matching in that case.
  static String? _readPackageName(Directory dir) {
    final pubspec = File(join(dir.path, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return null;
    final lines = pubspec.readAsLinesSync();
    final nameLine = RegExp(r'^name:\s*([A-Za-z0-9_]+)\s*$');
    for (final line in lines) {
      final match = nameLine.firstMatch(line);
      if (match != null) return match.group(1);
    }
    return null;
  }

  // ...........................................................................
  /// How the test runner of a Dart package is started: `dart run test:test`
  /// with `--no-dds`, the runner `dart test` starts as well.
  ///
  /// Only `dart run` takes `--no-dds`, and the run has to do without the
  /// Dart Development Service: to gather coverage the runner connects to the
  /// VM service of its own process for every test file it loads. `dart test`
  /// starts DDS next to it, and DDS takes the VM service over as soon as it
  /// is up, which cuts the connections that are being opened at that
  /// moment. On an idle machine DDS is up before the first test file loads.
  /// On a busy one — several test runs at the same time — it comes up while
  /// test files are loading: the run then fails with `Failed to load "…":
  /// Connection closed before full header was received`, and now and then
  /// never ends. Nothing a test run does here needs DDS.
  static const dartTestRunnerArgs = ['run', '--no-dds', 'test:test'];

  // ...........................................................................
  /// The test runner argument for [concurrency]; nothing when the runner is
  /// to decide. At least one test file runs, whatever the answer.
  List<String> get _concurrencyArgs {
    final files = concurrency?.call();
    return files == null
        ? const []
        : ['--concurrency=${files < 1 ? 1 : files}'];
  }

  // ...........................................................................
  /// The test runner argument for [timeoutFactor]; nothing when the timeouts
  /// stay as they are, also for a factor of one or less.
  List<String> get _timeoutArgs {
    final factor = timeoutFactor?.call();
    return factor == null || factor <= 1 ? const [] : ['--timeout=${factor}x'];
  }

  // ...........................................................................
  /// The first `test_core` version supporting `dart test --coverage-package`.
  static const minTestCoreVersionForScopedCoverage = '0.6.15';

  // ...........................................................................
  /// Returns the `dart test` args restricting coverage collection to the
  /// package located in [dir].
  ///
  /// `dart test --coverage` collects coverage for every library loaded by a
  /// test suite — including all dependencies — which makes collection slow
  /// and the resulting `*.vm.json` files huge. gg_test only evaluates the
  /// package's own coverage, so collection is scoped to the package via
  /// `--coverage-package` when the resolved `test_core` supports it
  /// (>= [minTestCoreVersionForScopedCoverage]). Returns an empty list when
  /// the package name or a sufficiently new `test_core` version cannot be
  /// detected — the run then falls back to unscoped collection.
  static List<String> coveragePackageArgs(Directory dir) {
    final packageName = _readPackageName(dir);
    if (packageName == null) {
      return const [];
    }

    final testCoreVersion = resolvedTestCoreVersion(dir);
    final isSupported =
        testCoreVersion != null &&
        versionIsAtLeast(testCoreVersion, minTestCoreVersionForScopedCoverage);
    if (!isSupported) {
      return const [];
    }

    return ['--coverage-package', '^$packageName\$'];
  }

  // ...........................................................................
  /// Reads the resolved `test_core` version from `pubspec.lock`.
  ///
  /// Looks into [dir] first and then into its ancestors, because in a pub
  /// workspace the lock file lives at the workspace root. The walk ends at
  /// the filesystem root or at [stopAt] (lets tests stay inside a sandbox).
  /// Returns `null` when no lock file or no `test_core` entry is found.
  static String? resolvedTestCoreVersion(Directory dir, {Directory? stopAt}) {
    final stopPath = stopAt == null ? null : canonicalize(stopAt.path);
    var current = Directory(canonicalize(dir.path));
    while (true) {
      final lockFile = File(join(current.path, 'pubspec.lock'));
      if (lockFile.existsSync()) {
        final content = lockFile.readAsStringSync();
        final match = RegExp(
          r'^  test_core:\r?\n(?:    .*\r?\n)*?    version:\s*"([^"]+)"',
          multiLine: true,
        ).firstMatch(content);
        return match?.group(1);
      }

      final parent = current.parent;
      if (parent.path == current.path || current.path == stopPath) {
        return null;
      }
      current = parent;
    }
  }

  // ...........................................................................
  /// Whether [version] is greater than or equal to [minimum].
  ///
  /// Both are `major.minor.patch` strings. Pre-release and build suffixes
  /// are ignored. Returns `false` when either version cannot be parsed.
  static bool versionIsAtLeast(String version, String minimum) {
    List<int>? parse(String version) {
      final match = RegExp(r'^(\d+)\.(\d+)\.(\d+)').firstMatch(version.trim());
      if (match == null) {
        return null;
      }
      return [
        int.parse(match.group(1)!),
        int.parse(match.group(2)!),
        int.parse(match.group(3)!),
      ];
    }

    final parsedVersion = parse(version);
    final parsedMinimum = parse(minimum);
    if (parsedVersion == null || parsedMinimum == null) {
      return false;
    }

    for (var i = 0; i < 3; i++) {
      if (parsedVersion[i] != parsedMinimum[i]) {
        return parsedVersion[i] > parsedMinimum[i];
      }
    }
    return true;
  }

  // ...........................................................................
  /// The implementation file the Dart [testFile] counts for, relative like
  /// [testFile]: `test/a/b_test.dart` counts for `lib/src/a/b.dart`.
  ///
  /// A test file that takes long can be split into parts named
  /// `test/a/b.<part>_test.dart`. Every part counts for `lib/src/a/b.dart` as
  /// well, and the hits of all parts are added up. The parts run side by
  /// side: the test files of a run do, the tests within a file do not.
  static String implementationFileOf(String testFile) {
    final implementation = testFile
        .replaceAll('test/'.os, 'lib/src/'.os)
        .replaceAll('_test.dart', '.dart');
    final name = basename(implementation);
    final base = name.substring(0, name.indexOf('.'));
    return join(dirname(implementation), '$base.dart');
  }

  // ...........................................................................
  /// Whether a coverage [source] entry refers to the implementation file
  /// of the current package.
  ///
  /// When [packageName] is known, sources must end with the
  /// `package:<packageName>/<implementationFileWithoutLib>` URI — this
  /// avoids accidentally attributing coverage entries from dependencies
  /// that happen to ship a file with the same relative path. When
  /// [packageName] is `null` (e.g. a missing or malformed pubspec) the
  /// match falls back to a permissive substring check.
  static bool isCoverageSourceForOwnFile({
    required String source,
    required String? packageName,
    required String implementationFileWithoutLib,
  }) {
    final normalizedSource = source.os;
    final normalizedFile = implementationFileWithoutLib.os;
    if (packageName == null) {
      return normalizedSource.contains(normalizedFile);
    }
    final expected = 'package:$packageName/$normalizedFile'.os;
    return normalizedSource.endsWith(expected);
  }

  // ...........................................................................
  bool _isExcludedFromCoverage(String path) {
    for (final excludedFolder in foldersExcludedFromCoverage) {
      if (path.contains('/$excludedFolder/'.os)) {
        return true;
      }
    }
    return false;
  }

  // ...........................................................................
  _Report _generateFlutterReport(Directory dir) {
    // Iterate all 'lcov' files within coverage directory
    final coverageFile = File(join(dir.path, 'coverage', 'lcov.info'));

    // Prepare resultsh
    final result = _Report();

    // Prepare report for file
    late Map<int, int> summaryForScript;
    var isExcluded = false;

    final fileContent = coverageFile.readAsStringSync();
    final lines = fileContent.split('\n');

    for (final line in lines) {
      // Read script
      if (line.startsWith('SF:')) {
        final script = './${line.replaceFirst('SF:', '')}'.os;
        isExcluded = _isExcludedFromCoverage(script);

        summaryForScript = {};

        // Use the same key format as _implementationAndTestFiles(), i.e.
        // join(dir.path, 'lib/src/...'). Otherwise the files would be
        // reported as untested when dir is a relative path.
        final key = join(dir.path, line.replaceFirst('SF:', '').os);
        result[key] = summaryForScript;
      }
      // Read coverage
      else if (line.startsWith('DA:')) {
        final parts = line.replaceFirst('DA:', '').split(',');
        final lineNumber = int.parse(parts[0]);
        final hits = isExcluded ? 1 : int.parse(parts[1]);
        summaryForScript[lineNumber] = hits;
      }
    }

    return result;
  }

  // ...........................................................................
  double _calculateCoverage(_Report report) {
    // Calculate coverage
    var totalLines = 0;
    var coveredLines = 0;
    for (final script in report.keys) {
      for (final line in report[script]!.keys) {
        totalLines++;
        if (report[script]![line]! > 0) {
          coveredLines++;
        }
      }
    }

    // Nothing to cover, e.g. a project without implementation files
    if (totalLines == 0) {
      return 100.0;
    }

    // Calculate percentage
    var percentage = (coveredLines / totalLines) * 100;
    return percentage;
  }

  // ...........................................................................
  final Map<String, List<bool>> _ignoredLinesCache = {};

  // ...........................................................................
  List<bool> _ignoredLines(String scriptPath) {
    final cachedResult = _ignoredLinesCache[scriptPath];
    if (cachedResult != null) {
      return cachedResult;
    }

    final lines = File(scriptPath).readAsLinesSync();
    final ignoredLines = List<bool>.filled(lines.length + 1, false);

    final isThisScript = scriptPath.contains(
      'lib/src/commands/check/tests.dart'.os,
    );

    final isExcludedFromCoverage = _isExcludedFromCoverage(scriptPath);

    // Evaluate ignore start/end
    var ignoreStart = false;
    for (var i = 0; i < lines.length; i++) {
      var line = lines[i];
      var lineNumber = i + 1;

      // Whole file ignored?
      if (!isThisScript &&
          (line.contains('coverage:ignore-file') || isExcludedFromCoverage)) {
        ignoredLines.fillRange(0, lines.length + 1, true);
        break;
      }

      // Range ignored?
      if (line.contains('coverage:ignore-start')) {
        ignoreStart = true;
      }

      if (line.contains('coverage:ignore-end')) {
        ignoreStart = false;
      }

      // Line ignored?
      var ignoreLine = line.contains('coverage:ignore-line');
      ignoredLines[lineNumber] = ignoreStart || ignoreLine;
    }

    _ignoredLinesCache[scriptPath] = ignoredLines;
    return ignoredLines;
  }

  // ...........................................................................
  _MissingLines _estimateMissingLines(_Report report) {
    final _MissingLines result = {};
    for (final script in report.keys) {
      final lines = report[script]!;
      final linesSorted = lines.keys.toList()..sort();

      for (final line in linesSorted) {
        final hits = lines[line]!;
        if (hits == 0) {
          result[script] ??= [];
          result[script]!.add(line);
        }
      }
    }

    return result;
  }

  // ...........................................................................
  void _printMissingLines(_MissingLines missingLines, Directory dir) {
    for (final script in missingLines.keys) {
      final testFile = script
          .replaceFirst('lib/src'.os, 'test')
          .replaceAll('.dart', '_test.dart');

      final relativeTestFile = relative(testFile, from: dir.path);
      final relativeScript = relative(script, from: dir.path);

      const bool printFirstOnly = true;
      final lineNumbers = missingLines[script]!;
      for (final lineNumber in lineNumbers) {
        // Don't print too many lines
        var implementationRed = cError('$relativeScript:$lineNumber');
        var testFileBlue = blue(relativeTestFile);

        _messages.add('- $implementationRed');
        _messages.add('  $testFileBlue');
        if (printFirstOnly) break;
      }
    }
  }

  // ...........................................................................
  void _writeLcovReport(_Report report) {
    final buffer = StringBuffer();
    for (final script in report.keys) {
      buffer.writeln('SF:$script');
      for (final line in report[script]!.keys) {
        final hits = report[script]![line]!;
        buffer.writeln('DA:$line,$hits');
      }
      buffer.writeln('end_of_record');
    }

    final lcovReport = buffer.toString();
    _coverageDir.createSync(recursive: true);
    final lcovFile = File(join(_coverageDir.path, 'lcov.info'));
    lcovFile.writeAsStringSync(lcovReport);
  }

  // ...........................................................................
  Iterable<(File, File)> _implementationAndTestFiles() {
    // Projects without a lib/src folder have no implementation files
    if (!_srcDir.existsSync()) {
      return const <(File, File)>[];
    }

    // Get all implementation files
    final implementationFiles = _srcDir
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) {
          return file.path.endsWith('.dart') &&
              !file.path.endsWith('.g.dart') &&
              !file.path.contains('l10n');
        })
        .toList();

    final result = implementationFiles.map((implementationFile) {
      final testFile = implementationFile.path
          .replaceAll('lib/src/'.os, 'test/'.os)
          .replaceAll('.dart', '_test.dart');

      return (implementationFile, File(testFile));
    });

    return result;
  }

  // ..........................................................................
  Iterable<(File, File)> _collectMissingTestFiles(
    Iterable<(File, File)> files,
  ) => files.where((e) => !e.$2.existsSync());

  // ...........................................................................
  static const _testBoilerplate = '''
import 'package:test/test.dart';

void main() {
  group('CLASSNAME', () {
    group('method', () {
      test('should work', (){        
        expect(true, isNotNull);
      });
    });
  });
}
''';

  // ...........................................................................
  void _createMissingTestFiles(
    Iterable<(File, File)> missingFiles,
    Directory dir,
  ) {
    // Create missing test files and ask user to edit it
    _messages.add(yellow('Tests were created. Please revise:'));
    final packageName = basename(canonicalize(dir.path));

    // A Flutter package cannot import package:test — flutter_test pins its
    // own test_api and re-exports the matcher API, so the generated file
    // would not even compile. Generate the import the project can use.
    final testImport = isFlutterDir(dir)
        ? 'package:flutter_test/flutter_test.dart'
        : 'package:test/test.dart';

    for (final (implementationFile, testFile) in missingFiles) {
      // Create test file with intermediate directories
      final testFileDir = dirname(testFile.path);
      Directory(testFileDir).createSync(recursive: true);

      // Write boilerplate
      final className = basenameWithoutExtension(implementationFile.path)
          .pascalCase;

      final classNameCamelCase = className.camelCase;

      final boilerplate = _testBoilerplate
          .replaceAll('CLASSNAME', className)
          .replaceAll(
            '// INSTANTIATE CLASS HERE',
            'final $classNameCamelCase = $className.example;',
          )
          .replaceAll(
            'import \'package:test/test.dart\';',
            'import \'package:$packageName/$packageName.dart\';\n'
                'import \'$testImport\';\n',
          )
          .replaceAll('expect(true', 'expect($classNameCamelCase');

      // Create boilerplate file
      testFile.writeAsStringSync(boilerplate);
      final relativeTestFile = cError(relative(testFile.path, from: dir.path));
      final relativeSrcFile = brightBlack(
        relative(implementationFile.path, from: dir.path),
      );

      // Print message
      _messages.add('- $relativeTestFile\n  $relativeSrcFile');
    }
  }

  // ...........................................................................
  Iterable<(File, File)> _findUntestedFiles(
    _Report report,
    Iterable<(File, File)> files,
  ) {
    final result = files.where((e) {
      for (final reportItem in report.keys) {
        var key = e.$1.path;

        if (reportItem.toLowerCase() == key.toLowerCase()) {
          return false;
        }
      }

      final fileContent = File(e.$1.path).readAsStringSync();

      // Ignore coverage file
      bool ignoreMissingCoverage =
          // - if ignore file comment is found
          fileContent.contains('coverage:ignore-file') ||
          // - if the file contains no functions
          !hasFunctions(fileContent);

      return !ignoreMissingCoverage;
    }).toList();

    return result;
  }

  // ...........................................................................
  void _printUntestedFiles(Iterable<(File, File)> files, Directory dir) {
    for (final tuple in files) {
      final (implementation, test) = tuple;
      final srcFileRelative = blue(
        relative(implementation.path, from: dir.path),
      );
      final testFileRelative = cError(relative(test.path, from: dir.path));

      _messages.add('- $testFileRelative');
      _messages.add('  $srcFileRelative');
    }

    // The test files above exist — _collectMissingTestFiles ran first and
    // created the ones that did not. So »add tests« means »the test file runs
    // but never reaches its implementation file«, which reads nothing like
    // »the file is missing«. Naming the difference saves the reader from
    // looking for a file that is already there.
    _messages.add(
      cDetail(
        'The test files exist but produced no coverage for their '
        'implementation file.',
      ),
    );
  }

  // ...........................................................................
  /// Describes the coverage artifact a finished test run must have left in
  /// [dir], or `null` when it is there and carries data.
  ///
  /// Flutter writes one `coverage/lcov.info`; the Dart runner writes one
  /// `*.dart.vm.json` per test file below `coverage`.
  String? _missingCoverageArtifact(Directory dir) {
    if (isFlutterDir(dir)) {
      final lcov = File(join(dir.path, 'coverage', 'lcov.info'));
      final isMissing = !lcov.existsSync() || lcov.lengthSync() == 0;
      return isMissing ? join('coverage', 'lcov.info') : null;
    }

    if (!_coverageDir.existsSync()) {
      return join('coverage', '*.dart.vm.json');
    }

    final hasVmJson = _coverageDir
        .listSync(recursive: true)
        .whereType<File>()
        .any((file) => file.path.endsWith('dart.vm.json'));

    return hasVmJson ? null : join('coverage', '*.dart.vm.json');
  }

  // ...........................................................................
  Future<int> _test(Directory dir) =>
      isFlutterDir(dir) ? _testFlutter(dir) : _testDart(dir);

  // ...........................................................................
  Future<int> _testDart(Directory dir) async {
    // Remove the coverage directory
    if (_coverageDir.existsSync()) {
      _coverageDir.deleteSync(recursive: true);
    }

    // Run the Dart coverage command

    var process = await processWrapper.start('dart', [
      ...dartTestRunnerArgs,
      ..._concurrencyArgs,
      ..._timeoutArgs,
      '-r',
      'expanded',
      '--coverage',
      'coverage',
      ...coveragePackageArgs(dir),
      '--chain-stack-traces',
      '--no-color',
    ], workingDirectory: dir.path);

    return _evaluateTestRun(process);
  }

  // ...........................................................................
  /// How many lines of an error are shown below a failed test that names
  /// no file location, and how many lines of a run that ended without
  /// naming a failed test.
  static const _maxDetailLines = 6;

  // ...........................................................................
  /// Reads what the test [process] prints, notes in [_messages] what
  /// failed, and returns 0 for a run without failures, 1 otherwise.
  Future<int> _evaluateTestRun(Process process) async {
    // Both streams are read from the start: a process stops once the pipe
    // of a stream nobody reads is full.
    const decoder = Utf8Decoder(allowMalformed: true);
    final stderrOutput = process.stderr.transform(decoder).join();
    final stdout = await process.stdout.transform(decoder).join();
    final stderr = await stderrOutput;
    final exitCode = await process.exitCode;

    final messageCount = _messages.length;
    final errorLines = _noteFailedTests(stdout);

    // The run failed and nothing above says why, e.g. because the runner
    // itself ended early. Show the end of what it printed.
    if (exitCode != 0 && _messages.length == messageCount) {
      _noteUnexplainedExit(exitCode, stdout: stdout, stderr: stderr);
    }

    return exitCode != 0 || errorLines.isNotEmpty ? 1 : 0;
  }

  // ...........................................................................
  /// Notes the failed tests of a run in [_messages] and returns the file
  /// locations [output] names.
  ///
  /// A failure that names a location in the package is reported by that
  /// location, which the editor turns into a link. Every other failure — a
  /// timeout, a test file that does not load, an error whose stack trace
  /// only names the SDK — is reported by the name of the test, followed by
  /// the first lines of the error. So a failed run always says what failed.
  Set<String> _noteFailedTests(String output) {
    final reader = ErrorInfoReader();
    final errorLines = <String>{};

    for (final failedTest in reader.failedTests(output)) {
      // Line by line: a location never spans two lines, but a path at the
      // end of one line and a time at the start of the next look like one.
      final lines = failedTest.lines.map(reader.makeVscodeCompatible).toList();
      final locations = lines.expand(reader.extractErrorLines).toList();

      if (locations.isEmpty) {
        _messages.add(' - ${cError(failedTest.name)}');
        final details = failedTest.details;
        for (final line in details.take(_maxDetailLines)) {
          _messages.add(brightBlack(line));
        }
        if (details.length > _maxDetailLines) {
          _messages.add(brightBlack('  …'));
        }
        continue;
      }

      // A location is reported once, however many tests fail there.
      if (!errorLines.contains(locations.first)) {
        _messages.add(' - ${cError(locations.join(',\n   ').os)}');
        for (final line in reader.cleanupTestErrors(lines)) {
          _messages.add(brightBlack(line));
        }
      }
      errorLines.addAll(locations);
    }

    // A location named outside of a failed test, e.g. by an error the
    // runner prints before it starts the tests.
    final rest = reader.linesOutsideFailedTests(output);
    for (final location in rest.expand(reader.extractErrorLines)) {
      if (errorLines.add(location)) {
        _messages.add(' - ${cError(location.os)}');
      }
    }

    return errorLines;
  }

  // ...........................................................................
  /// Notes in [_messages] that the test run ended with [exitCode] without
  /// naming a failed test, followed by the last lines it printed.
  void _noteUnexplainedExit(
    int exitCode, {
    required String stdout,
    required String stderr,
  }) {
    _messages.add(
      ' - ${cError('The test run ended with exit code $exitCode and '
      'named no failed test.')}',
    );

    for (final output in [stdout, stderr]) {
      final lines = const LineSplitter()
          .convert(output)
          .where((line) => line.trim().isNotEmpty)
          .toList();
      final first = lines.length > _maxDetailLines
          ? lines.length - _maxDetailLines
          : 0;
      for (final line in lines.skip(first)) {
        _messages.add(brightBlack('  $line'));
      }
    }
  }

  // ...........................................................................
  Future<int> _testFlutter(Directory dir) async {
    // Remove the coverage directory, exactly as _testDart does. »flutter test
    // --coverage« writes an »SF:« record only for the libraries a run actually
    // loads, and it does not truncate what an earlier run left behind. Reading
    // a leftover lcov.info reports the coverage of a tree that is no longer
    // there — a partial one makes every implementation file look untested.
    if (_coverageDir.existsSync()) {
      _coverageDir.deleteSync(recursive: true);
    }

    // Execute flutter tests
    var process = await processWrapper.start(
      ggPlatform.isWindows ? 'flutter.bat' : 'flutter',
      ['test', ..._concurrencyArgs, '--coverage', '-r', 'expanded'],
      workingDirectory: dir.path,
    );

    return _evaluateTestRun(process);
  }

  // ...........................................................................
  bool _hasTestFiles(Directory dir) {
    final testDir = Directory(join(dir.path, 'test'));
    if (!testDir.existsSync()) {
      return false;
    }

    return testDir
        .listSync(recursive: true)
        .whereType<File>()
        .any((file) => file.path.endsWith('_test.dart'));
  }

  // ...........................................................................
  Future<_TaskResult> _task(Directory dir) async {
    // Get implementation files
    final files = _implementationAndTestFiles();

    // Check if test files are missing for implementation files
    final missingTestFiles = _collectMissingTestFiles(files);
    if (missingTestFiles.isNotEmpty) {
      _createMissingTestFiles(missingTestFiles, dir);
      return (1, _messages, _errors);
    }

    // Projects without any test files have nothing to run and nothing to
    // cover. "dart test" would exit with 79 ("No tests were found") here.
    if (!_hasTestFiles(dir)) {
      _messages.add(cDetail('✓ No tests found. Nothing to do.'));
      _messages.add('\n');
      return (0, _messages, _errors);
    }

    // Run Tests
    final error = await _test(dir);

    if (error != 0) {
      return (error, _messages, _errors);
    }

    // The tests passed, so the run must have left a coverage artifact behind.
    // A missing or empty one is an infrastructure failure — the artifact was
    // never written, or was written for a tree that is no longer there.
    //
    // The distinction matters because the check below cannot make it: an
    // empty report is also what a package with a single, genuinely untested
    // implementation file produces. Deciding on the artifact rather than on
    // the report keeps that case reported as the missing test it is, and
    // stops a broken run from blaming every implementation file for missing
    // tests that sit right next to them.
    final missingArtifact = _missingCoverageArtifact(dir);
    if (missingArtifact != null && files.isNotEmpty) {
      _messages.add(yellow('No coverage data was produced.'));
      _messages.add(
        cDetail(
          'Expected $missingArtifact. The tests passed, so this is not a '
          'missing test — the coverage report was not written.',
        ),
      );
      return (1, _messages, _errors);
    }

    // Generate coverage reports
    final report = _generateReport(dir);

    // Estimate untested files
    final untestedFiles = _findUntestedFiles(report, files);
    if (untestedFiles.isNotEmpty) {
      _messages.add(yellow('Please add valid tests to the following files:'));
      _printUntestedFiles(untestedFiles, dir);
      return (1, _messages, _errors);
    }

    var percentage = _calculateCoverage(report);
    if (!isFlutterDir(dir)) {
      _writeLcovReport(report);
    }

    // Check coverage percentage
    if (percentage != 100.0) {
      // Print percentage
      _messages.add(yellow('Please fix missing coverage:'));

      // Print missing lines
      final missingLines = percentage < 100.0
          ? _estimateMissingLines(report)
          : _MissingLines();

      _printMissingLines(missingLines, dir);

      return (1, _messages, _errors);
    } else {
      _messages.add(cDetail('✓ Coverage is 100%!'));
      _messages.add('\n');
      return (error, _messages, _errors);
    }
  }
}

// .............................................................................
/// Mocktail mock
class MockTests extends Mock implements Tests {}
