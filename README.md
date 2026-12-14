# gg_test

## Overview

The `gg_test` package is a powerful testing solution designed to enhance the
Flutter and Dart development experience. This package focuses on improving the
efficiency and clarity of testing practices, offering a range of features
tailored to meet the needs of modern developers. `gg_test` is engineered to ensure
that your projects achieve 100% code coverage, providing comprehensive assurance
on the reliability and quality of your code.

## Key Features

### Short and Concise Error Messages

`gg_test` revolutionizes error reporting by providing short and concise error
messages. This feature is aimed at reducing the time developers spend
deciphering errors, enabling a quicker and more efficient debugging process. The
error messages are designed to be direct and to the point, providing just the
right amount of information needed to identify and resolve issues.

### 100% Code Coverage

Achieve unparalleled reliability in your code with `gg_test`'s 100% code
coverage guarantee. This feature ensures that every line of your code is tested,
leaving no stone unturned. With comprehensive code coverage, developers can have
complete confidence in the robustness and fault tolerance of their applications.

Each `lib/src/a/b.dart` is covered by its `test/a/b_test.dart`. The tests of one
file run one after the other, different files run side by side. A test file
that takes long can therefore be split into parts named
`test/a/b.<part>_test.dart`, e.g. `b.resume_test.dart`: every part counts for
`lib/src/a/b.dart`, and the coverage of all parts is added up.

### Links Optimized for VSCode

`gg_test` takes developer convenience to the next level with links optimized for
Visual Studio Code (VSCode). This feature allows developers to quickly navigate
to the relevant sections of their code directly from the error messages. By
integrating seamlessly with VSCode, `gg_test` streamlines the testing and
debugging process, saving valuable development time.

### Every Failed Test Is Named

A failure does not always name a file of the package: a test that runs
into its timeout, a test file that does not load or an error thrown inside
the SDK has no location to link. `gg_test` still names the test and shows
the first lines of its error. When the test run ends with an error code
without naming a failed test at all, it shows the exit code and the last
lines the run printed.

### Flutter and Dart Support

Designed with the Flutter and Dart ecosystems in mind, `gg_test` is a versatile
testing package that works seamlessly with both frameworks. Whether you are
developing mobile, web, or desktop applications with Flutter, or working on
server-side or console applications with Dart, gg_test provides the tools and
features needed to ensure your projects are of the highest quality.

## Getting Started

To start using gg_test in your Flutter or Dart projects, add the package to your
project's pubspec.yaml file:

```yaml
dev_dependencies:
  gg_test: ^latest_version
```

After adding gg_test to your project, you run your tests:

```bash
dart run gg_test tests
```

### Several test runs at the same time

A program that tests several packages at once creates `Tests` with
`concurrency:` — how many test files a run loads and runs at the same
time — and `timeoutFactor:` — how many times its usual time a test of a
Dart package may take. Both are asked at the start of every run. Dart
tests are started with `dart run --no-dds test:test`: the Dart Development
Service cut the connections of test runs that load their files side by
side.

## Conclusion

`gg_test` is the go-to testing package for Flutter and Dart developers seeking
to improve their testing practices. With features like short and concise error
messages, 100% code coverage, and links optimized for VSCode, `gg_test` not only
enhances the quality of your code but also the efficiency of your development
process. Embrace `gg_test` today and elevate your Flutter and Dart projects to
new heights of reliability and excellence.
