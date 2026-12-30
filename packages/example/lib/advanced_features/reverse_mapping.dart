import 'package:omni_mapper/omni_mapper.dart';

part 'reverse_mapping.omni_mapper.dart';

class DtoModel {
  final String id;
  final String name;
  final int age;
  final String status;

  const DtoModel({
    required this.id,
    required this.name,
    required this.age,
    required this.status,
  });
}

@OmniMapper(
  target: DtoModel,
  methodName: 'toDto',
  generateReverse: true,
  reverseMethodName: 'toEntity',
  mappings: [
    MappingRule('id', source: 'userId'),
    MappingRule('name', source: 'fullName'),
    MappingRule(
      'status',
      defaultValue: 'active',
    ), // default values are ignored in reverse
  ],
)
class EntityModel {
  final String userId;
  final String fullName;
  final int age;

  const EntityModel({
    required this.userId,
    required this.fullName,
    required this.age,
  });
}
