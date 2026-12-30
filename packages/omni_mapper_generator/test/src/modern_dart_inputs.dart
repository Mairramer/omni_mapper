import 'package:omni_mapper/omni_mapper.dart';
import 'package:source_gen_test/annotations.dart';

// --- Test 1: Target with Dart 3.12 Private Named Parameters ---

class PrivateNamedTarget {
  final int _id;
  final String _name;

  PrivateNamedTarget({required this._id, required this._name});

  int get id => _id;
  String get name => _name;
}

@ShouldGenerate(r'''
extension PrivateNamedSourceToEntity on PrivateNamedSource {
  PrivateNamedTarget toEntity() {
    return PrivateNamedTarget(id: id, name: name);
  }
}

extension PrivateNamedSourceToEntityList on Iterable<PrivateNamedSource> {
  List<PrivateNamedTarget> toEntityList() {
    return map((e) => e.toEntity()).toList();
  }
}
''')
@OmniMapper(target: PrivateNamedTarget)
class PrivateNamedSource {
  final int id;
  final String name;

  PrivateNamedSource({required this.id, required this.name});
}

// --- Test 2: Dart 3.13 Primary Constructors ---

class PrimaryTarget(final int id, final String name);

@ShouldGenerate(r'''
extension PrimarySourceToEntity on PrimarySource {
  PrimaryTarget toEntity() {
    return PrimaryTarget(id, name);
  }
}

extension PrimarySourceToEntityList on Iterable<PrimarySource> {
  List<PrimaryTarget> toEntityList() {
    return map((e) => e.toEntity()).toList();
  }
}
''')
@OmniMapper(target: PrimaryTarget)
class PrimarySource(final int id, final String name);
