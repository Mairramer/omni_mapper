import 'package:omni_mapper/omni_mapper.dart';

part 'field_converters.omni_mapper.dart';

class AdvancedEntity {
  final int id;
  final String title;
  final String status;
  final DateTime createdAt;

  AdvancedEntity({
    required this.id,
    required this.title,
    required this.status,
    required this.createdAt,
  });
}

class DateTimeStringConverter extends OmniConverter<String, DateTime> {
  const DateTimeStringConverter();

  @override
  DateTime convert(String source) => DateTime.parse(source);
}

class StringDateTimeConverter extends OmniConverter<DateTime, String> {
  const StringDateTimeConverter();

  @override
  String convert(DateTime source) => source.toIso8601String();
}

@OmniMappers([
  OmniMapper(
    target: AdvancedEntity,
    mappings: [
      MappingRule('id', source: 'userId'),
      MappingRule('status', defaultValue: '"active"'),
    ],
    converters: [DateTimeStringConverter],
  ),
  OmniMapper(
    from: AdvancedEntity,
    methodName: 'toModel',
    mappings: [
      MappingRule('userId', source: 'id'),
    ],
    converters: [StringDateTimeConverter],
  ),
])
class AdvancedModel {
  final int userId;
  final String title;
  final String createdAt;

  AdvancedModel({
    required this.userId,
    required this.title,
    required this.createdAt,
  });
}
