# Changelog

## Unreleased

### Added

- A long test file can be split into parts named `<name>.<part>_test.dart` that run side by side; the coverage of every part counts for `lib/src/<name>.dart`

### Changed

- Count split test files for their implementation file

A test file test/a/b.<part>_test.dart counts for lib/src/a/b.dart like test/a/b_test.dart, the coverage of all parts is added up

## 3.5.2 - 2026-12-03

### Changed

- Cap the test files vitest runs at the same time like those of dart test, so several TypeScript packages tested together do not exhaust the memory

## 3.5.1 - 2026-12-02

### Changed

- Upgrade the SDK, the dependencies and the DNA
- Upgrade the SDK and the DNA and run migrate_doc_structure.dart

## 3.5.0 - 2026-11-15

### Changed

- Name every failed test, also without a file location

## 3.4.0 - 2026-11-14

### Added

- Add the blog post, a README section and index.jsonc

### Changed

- Run the tests without DDS, with a given concurrency

## 3.3.5 - 2026-11-06

## 3.3.4 - 2026-10-16

## 3.3.3 - 2026-10-06

## 3.3.2 - 2026-09-22

### Changed

- "Quiet
- "Tighten

## 3.3.1 - 2026-09-11

## 3.3.0 - 2026-09-02

### Changed

- Install the dna_ggsuite DNA

## 3.2.2 - 2026-09-01

### Changed

- Use ggwsm in pipelines

## 3.2.1 - 2026-08-15

### Changed

- Flutter projecs fail on publish

## 3.2.0 - 2026-08-13

### Changed

- Rework copyright headers

### Fixed

- Coverage of flutter projects was not detected when the input directory was
passed as relative path
- Cleanup copy right headers. Update to dart 3.13. Auto fixes.
- Cleanup copy right headers. Update to dart 3.13. Auto fixes. Setup quick-check pipeline.

## 3.1.1 - 2026-08-11

### Changed

- Provide gg via npm
- Fix shell changes

## 3.1.0 - 2026-08-09

## 3.0.0 - 2026-08-08

## 2.4.1 - 2026-08-05

### Fixed

- Fix: Projects without implementation files fail

## 2.4.0 - 2026-08-04

### Changed

- Rename .master in .ocean

## 2.3.3 - 2026-08-04

### Changed

- Finetune command line output
- Update dependencies

## 2.3.2 - 2026-08-03

### Removed

- Remove ./ from test error paths to allow directly opening it in vscode

## 2.3.1 - 2026-08-03

### Changed

- Rework console colors
- Improve cli log and colors

## 2.3.0 - 2026-07-29

### Changed

- Support projects without manifest: ProjectType.none, checks skipped, version tracked as git tag only
- gg_multi: changed references to git

## 2.2.5 - 2026-07-22

### Changed

- gg_multi: changed references to git

## 2.2.4 - 2026-07-20

### Changed

- gg_multi: changed references to git

## 2.2.3 - 2026-07-05

### Changed

- Optimize performance: Cover only the package itself
- Coverage collection for Dart packages is scoped to the package under test via `dart test --coverage-package` (requires test_core >= 0.6.15, i.e. test >= 1.26.0). This speeds up test runs considerably because coverage of dependency libraries is no longer collected and parsed. Older test versions fall back to the previous unscoped behavior.

### Fixed

- Generated test boilerplate reads the package name from pubspec.yaml instead of deriving it from the folder name

## 2.2.2 - 2026-06-26

### Changed

- gg_multi: changed references to git

## 2.2.1 - 2026-06-25

### Fixed

- Revert org-prefixed repo folders (ticket org_prefix_folders); keep gg_cross_language_deps

## 2.2.0 - 2026-06-19

### Changed

- Treat dart-typescript bridge repos as TypeScript for can/do commit, running package.json scripts (test/lint/format:check)
- Treat dart-typescript bridge repos as TypeScript for can/do review (npm install, skip dart pub get); export isBridgeProject from gg_one
- Introduce checkProjectType() as single source of truth for bridge->TypeScript check rule; add .example() real-instance factories & P:\programs\flutter/bin/internal/exit_with_errorlevel.bat
- gg_multi: changed references to git

## 2.1.1 - 2026-06-11

## 2.1.0 - 2026-06-08

### Changed

- feat: source TypeScript test command from gg_lang catalog; use gg_lang project detection
- gg_multi: changed references to git
- gg_multi: changed references to git
- Gg Multi: changed references to pub.dev

## 2.0.1 - 2026-05-04

## 2.0.0 - 2026-04-20

### Added

- Add typescript support

### Changed

- kidney: changed references to path
- kidney: changed references to git

## 1.1.8 - 2026-03-08

### Added

- Add .gitattributes file

### Removed

- Remove copy right header from generated test files

## 1.1.7 - 2025-07-31

### Changed

- change is_flutter to isFlutterDir to support input directory that differs from Directory.current

## 1.1.6 - 2025-07-09

### Fixed

- Fix regex bug on windows

## 1.1.5 - 2025-06-07

### Fixed

- Fixed missing error details

## 1.1.4 - 2025-06-07

### Changed

- Output details about test errors
- Update to dart 2.8

## 1.1.3 - 2024-09-04

### Changed

- Exclude l10 from coverage

## 1.1.2 - 2024-09-04

### Changed

- Don't expect tests for l10n folders

## 1.1.1 - 2024-08-30

### Changed

- Run unit tests on MacOS

## 1.1.0 - 2024-08-30

### Changed

- Make unit tests work on Mac

## 1.0.20 - 2024-08-24

### Changed

- Show error details on github

## 1.0.19 - 2024-08-24

### Changed

- Disabled error details when running tests

## 1.0.18 - 2024-06-21

### Fixed

- Fix: Coverage for files containing no functions was estimated wrongly.

## 1.0.17 - 2024-06-21

### Changed

- Ignore generated files i.e. files ending with .g.dart

## 1.0.16 - 2024-04-30

### Changed

- Generated test file: Renamed test into example

## 1.0.15 - 2024-04-29

### Changed

- Update install script
- Slightly changed auto generated test file

## 1.0.14 - 2024-04-27

### Fixed

- Fix an error in auto generated test files

## 1.0.13 - 2024-04-13

### Changed

- Adjusted version

### Removed

- dependency to gg_install_gg, remove ./check script
- dependency pana

## 1.0.12 - 2024-04-11

### Changed

- Upgrade dependencies

## 1.0.11 - 2024-04-09

### Removed

- 'Pipline: Disable cache'

## 1.0.10 - 2024-04-09

### Added

- Added a pipeline step to log git issues
- Pipeline: Install flutter SDK when a sdk file is found containing flutter

### Changed

- Rework changelog
- Pipelines
- 'Github Actions Pipeline'
- Exclude sample_project from analyzer

### Fixed

- Fixed an error in previous change

### Removed

- pubspec.lock

## 1.0.9 - 2024-01-01

- Fix: Old coverage data could break tests

## 1.0.7 - 2024-01-01

- Fix flutter errors happening with relative pathes

## 1.0.6 - 2024-01-01

- Return errors when error lines occur

## 1.0.5 - 2024-01-01

- Improve formatting

## 1.0.4 - 2024-01-01

- Make ErrorInfoReader public

## 1.0.3 - 2024-01-01

- Add latest dependencies

## 1.0.2 - 2024-01-01

- Initial version.
