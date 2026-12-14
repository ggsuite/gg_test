<!--
@license
Copyright (c) ggsuite

Use of this source code is governed by terms that can be
found in the LICENSE file in the root of this package.
-->

# Split a long test file into parts that run side by side

## Motivation

- `Tests` demands full coverage for every `lib/src/a/b.dart`, and it takes
  that coverage from the matching test file `test/a/b_test.dart`.
- The test runner runs different test files side by side, but the tests
  within one file one after the other.
- A test file with many slow tests therefore sets the length of the whole
  run: all other files are done long before it.
- Splitting such a file was not possible so far. A second file like
  `test/a/b.resume_test.dart` was mapped to `lib/src/a/b.resume.dart`, a
  file that does not exist, so its coverage was lost for `lib/src/a/b.dart`.
- Goal: a long test file can be split into parts that run side by side,
  without losing a single covered line.

## Strategy

- Keep the naming rule simple: a part is named `<name>.<part>_test.dart`
  and sits next to `<name>_test.dart`.
- Map every part to the same implementation file as the main test file.
- Add up the hits of all parts, so a line counts as covered when any part
  covers it.
- Put the mapping into one small, public and testable function.
- Document the rule in the README and in `CLAUDE.md`.

## Mapping a test file to its implementation file

- The new static function `Tests.implementationFileOf` takes a test file
  and returns the file it counts for, relative like the test file.
- `test/a/b_test.dart` still maps to `lib/src/a/b.dart`.
- For a part it keeps the file name only up to its first dot:
  `test/a/b.resume_test.dart` and `test/b.part_2_test.dart` map to
  `lib/src/a/b.dart` and `lib/src/b.dart`.
- The coverage evaluation of a Dart package calls this function for every
  `coverage/**/*.dart.vm.json` file instead of replacing the path inline.
- Paths use the separator of the operating system, as before.

## Adding up the coverage of all parts

- The coverage report collects the hits per implementation file and line.
- Since all parts map to the same implementation file, their hits land in
  the same entry and are added up.
- A line that only one part covers is covered; a line that no part covers
  is reported as before, with its `file:line` link.

## Tests

- `implementationFileOf` is tested for a plain test file and for parts in
  a sub folder and in the test root.
- A sample project with two getters, one tested by `simple_base_test.dart`
  and one only by `simple_base.great_test.dart`, passes with full
  coverage.
- A part that tests nothing new leaves the uncovered line reported as
  `lib/src/simple_base.dart:3`.

## Documentation

- The README explains that the tests of one file run one after the
  other, different files side by side, and how to name the parts, e.g.
  `b.resume_test.dart`.
- `CLAUDE.md` names `Tests.implementationFileOf` in the description of
  the coverage parsing.
- The CHANGELOG lists the new way to split a test file.

## Open Points

- The rule only applies to Dart packages. Flutter reads `lcov.info`
  directly and TypeScript is not affected.
- An implementation file whose name contains a dot, like `b.g.dart`, can
  no longer get a test file of its own: `b.g_test.dart` now counts for
  `b.dart`.
- Which tests go into which part is left to the developer; `Tests` does
  not split files on its own.
