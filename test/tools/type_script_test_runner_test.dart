// @license
// Copyright (c) ggsuite
//
// Use of this source code is governed by terms that can be
// found in the LICENSE file in the root of this package.

import 'dart:io';

import 'package:gg_process/gg_process.dart';
import 'package:gg_test/src/tools/type_script_test_runner.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart';
import 'package:test/test.dart';
import 'package:gg_status_printer/gg_status_printer.dart';

void main() {
  final messages = <String>[];
  late Directory tmp;
  late MockGgProcessWrapper processWrapper;

  setUp(() {
    messages.clear();
    tmp = Directory.systemTemp.createTempSync('gg_test_ts_runner_');
    File(join(tmp.path, 'package.json')).writeAsStringSync('{"name":"foo"}');
    File(join(tmp.path, 'tsconfig.json')).writeAsStringSync('{}');
    processWrapper = MockGgProcessWrapper();
  });

  tearDown(() {
    tmp.deleteSync(recursive: true);
  });

  void stubRun(ProcessResult result) {
    when(
      () => processWrapper.run(
        any(),
        any(),
        workingDirectory: any(named: 'workingDirectory'),
        environment: any(named: 'environment'),
        runInShell: any(named: 'runInShell'),
      ),
    ).thenAnswer((_) async => result);
  }

  List<dynamic> captureRun() => verify(
    () => processWrapper.run(
      captureAny(),
      captureAny(),
      workingDirectory: captureAny(named: 'workingDirectory'),
      environment: captureAny(named: 'environment'),
      runInShell: any(named: 'runInShell'),
    ),
  ).captured;

  group('TypeScriptTestRunner', () {
    test('runs "pnpm exec vitest run --coverage" on a pnpm project', () async {
      File(join(tmp.path, 'pnpm-lock.yaml')).writeAsStringSync('');
      stubRun(ProcessResult(1, 0, '', ''));

      final runner = TypeScriptTestRunner(processWrapper: processWrapper);
      await runner.run(
        directory: tmp,
        ggLog: (msg) => messages.add(rmControls(msg)),
      );

      final captured = captureRun();
      expect(captured[0], 'pnpm');
      expect(captured[1], ['exec', 'vitest', 'run', '--coverage']);
      expect(captured[2], tmp.path);
      expect(messages[0], contains('⌛️ Running "vitest run --coverage"'));
      expect(messages[1], contains('✓ Running "vitest run --coverage"'));
    });

    test('runs "yarn vitest run --coverage" on a yarn project', () async {
      File(join(tmp.path, 'yarn.lock')).writeAsStringSync('');
      stubRun(ProcessResult(1, 0, '', ''));

      final runner = TypeScriptTestRunner(processWrapper: processWrapper);
      await runner.run(directory: tmp, ggLog: messages.add);

      final captured = captureRun();
      expect(captured[0], 'yarn');
      expect(captured[1], ['vitest', 'run', '--coverage']);
    });

    test(
      'falls back to "npx vitest run --coverage" without a lockfile',
      () async {
        stubRun(ProcessResult(1, 0, '', ''));

        final runner = TypeScriptTestRunner(processWrapper: processWrapper);
        await runner.run(directory: tmp, ggLog: messages.add);

        final captured = captureRun();
        expect(captured[0], 'npx');
        expect(captured[1], ['vitest', 'run', '--coverage']);
      },
    );

    group('caps the test files vitest runs at the same time', () {
      Future<Object?> environmentFor(int? workers) async {
        File(join(tmp.path, 'pnpm-lock.yaml')).writeAsStringSync('');
        stubRun(ProcessResult(1, 0, '', ''));

        final runner = TypeScriptTestRunner(processWrapper: processWrapper);
        await runner.run(directory: tmp, ggLog: messages.add, workers: workers);
        return captureRun()[3];
      }

      test('not at all without a number', () async {
        expect(await environmentFor(null), isNull);
      });

      test('at the number given', () async {
        expect(await environmentFor(3), {'VITEST_MAX_WORKERS': '3'});
      });

      test('at one test file at least', () async {
        expect(await environmentFor(0), {'VITEST_MAX_WORKERS': '1'});
      });
    });

    test('runs the package.json "test" script when one is defined', () async {
      File(join(tmp.path, 'pnpm-lock.yaml')).writeAsStringSync('');
      File(join(tmp.path, 'package.json'))
          .writeAsStringSync('{"scripts":{"test":"vitest run && dart test"}}');
      stubRun(ProcessResult(1, 0, '', ''));

      final runner = TypeScriptTestRunner(processWrapper: processWrapper);
      await runner.run(
        directory: tmp,
        ggLog: (msg) => messages.add(rmControls(msg)),
      );

      final captured = captureRun();
      expect(captured[0], 'pnpm');
      expect(captured[1], ['run', 'test']);
      expect(captured[2], tmp.path);
      expect(messages[0], contains('⌛️ Running "pnpm run test"'));
      expect(messages[1], contains('✓ Running "pnpm run test"'));
    });

    test('throws and echoes tool output when vitest exits non-zero', () async {
      File(join(tmp.path, 'pnpm-lock.yaml')).writeAsStringSync('');
      stubRun(ProcessResult(1, 1, 'FAIL  src/foo.spec.ts > bar', ''));

      final runner = TypeScriptTestRunner(processWrapper: processWrapper);
      await expectLater(
        () => runner.run(directory: tmp, ggLog: messages.add),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Tests failed'),
          ),
        ),
      );
      expect(messages, contains('FAIL  src/foo.spec.ts > bar'));
    });

    test('defaults processWrapper when not provided', () {
      const runner = TypeScriptTestRunner();
      expect(runner.processWrapper, isA<GgProcessWrapper>());
    });

    test('example provides a real, usable instance', () {
      expect(TypeScriptTestRunner.example(), isA<TypeScriptTestRunner>());
    });
  });
}
