/// Generates code for the `omni_mapper` package.
library;

import 'package:build/build.dart';
import 'package:dart_style/dart_style.dart';
import 'package:source_gen/source_gen.dart';

import 'src/omni_mapper_generator.dart';

/// Builds generators for `omni_mapper` annotations.
///
/// Configures a [PartBuilder] that applies [MapperGenerator] and
/// [MultiMapperGenerator] to generate `.omni_mapper.dart` part files.
Builder mapperBuilder(BuilderOptions options) => PartBuilder(
  [MapperGenerator(), MultiMapperGenerator()],
  '.omni_mapper.dart',
  header: '''
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
// coverage:ignore-file
''',
  formatOutput: (code, languageVersion) => DartFormatter(
    pageWidth: 80,
    trailingCommas: TrailingCommas.preserve,
    languageVersion: languageVersion,
  ).format(code),
);
