import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:source_gen/source_gen.dart';

import 'mapper_config.dart';
import 'nested_field_resolver.dart';

/// Information about a resolved field used during mapping generation.
class ResolvedFieldInfo {
  final DartType type;
  final String accessString;
  final ClassElement sourceClass;

  ResolvedFieldInfo(this.type, this.accessString, this.sourceClass);
}

/// Builds the method body for mapping a source object to a target object.
class MappingBodyBuilder {
  static String build({
    required List<ClassElement> sourceClasses,
    required ClassElement targetClass,
    required List<String> sourceVarNames,
    required ClassElement? mapperClass,
    required Element elementContext,
    String extensionMethodName = 'toEntity',
    List<String> ignoreFields = const [],
    Map<String, String> fieldMaps = const {},
    Map<String, DefaultValueConfig> defaultValues = const {},
    Map<String, String> customMappings = const {},
    List<DartType> converters = const [],
    List<DartType> uses = const [],
    bool strictMode = false,
    DartType? hookType,
  }) {
    if (targetClass.isAbstract) {
      return "throw UnsupportedError('Cannot instantiate abstract class "
          "${targetClass.name}. Did you forget to map all subclasses?');\n";
    }

    final fieldResolver = _SourceFieldResolver(
      sourceClasses: sourceClasses,
      sourceVarNames: sourceVarNames,
      fieldMaps: fieldMaps,
      elementContext: elementContext,
    );

    final typeResolver = _TypeMappingResolver(
      mapperClass: mapperClass,
      elementContext: elementContext,
      converters: converters,
      uses: uses,
      defaultValues: defaultValues,
    );

    final targetConstructor = _selectTargetConstructor(targetClass);
    final assignedParams = <String>[];
    final codeBuffer = StringBuffer();
    final hookName = hookType?.element?.name;
    final primarySourceVar = sourceVarNames.first == 'this'
        ? 'this'
        : sourceVarNames.first;

    if (hookName != null) {
      codeBuffer.writeln('const $hookName().before($primarySourceVar);');
    }

    codeBuffer.writeln('final target = ${targetClass.name}(');

    final targetParams = targetConstructor.formalParameters;
    _buildConstructorArgs(
      buffer: codeBuffer,
      targetClass: targetClass,
      targetParams: targetParams,
      assignedParams: assignedParams,
      fieldResolver: fieldResolver,
      typeResolver: typeResolver,
      extensionMethodName: extensionMethodName,
      ignoreFields: ignoreFields,
      defaultValues: defaultValues,
      customMappings: customMappings,
      elementContext: elementContext,
    );

    codeBuffer.write(')');

    _buildSetterAssignments(
      buffer: codeBuffer,
      targetClass: targetClass,
      assignedParams: assignedParams,
      fieldResolver: fieldResolver,
      ignoreFields: ignoreFields,
      defaultValues: defaultValues,
      customMappings: customMappings,
      elementContext: elementContext,
    );

    codeBuffer.writeln(';');

    if (hookName != null) {
      codeBuffer.writeln('const $hookName().after($primarySourceVar, target);');
    }

    if (strictMode) {
      _validateStrictMode(
        targetClass: targetClass,
        targetParams: targetParams,
        assignedParams: assignedParams,
        ignoreFields: ignoreFields,
        elementContext: elementContext,
      );
    }

    codeBuffer.writeln('return target;');
    var body = codeBuffer.toString();

    if (hookName == null) {
      final simpleRegex = RegExp(
        r'^final target = ([^;]+);\s*return target;\s*$',
      );
      final match = simpleRegex.firstMatch(body.trim());
      if (match != null) {
        body = 'return ${match.group(1)};\n';
      }
    }

    return body;
  }

  static ConstructorElement _selectTargetConstructor(ClassElement targetClass) {
    return targetClass.constructors
            .where((c) => (c.name == null || c.name!.isEmpty) && !c.isPrivate)
            .firstOrNull ??
        targetClass.constructors.where((c) => !c.isPrivate).firstOrNull ??
        targetClass.constructors.first;
  }

  static void _validateDefaultValue({
    required String name,
    required DartType targetType,
    required DefaultValueConfig? defaultValue,
    required ClassElement targetClass,
    required Element elementContext,
  }) {
    if (defaultValue == null ||
        defaultValue.type == null ||
        defaultValue.type!.isDartCoreString) {
      return;
    }

    final isEmptyCollection =
        (targetType.isDartCoreList && defaultValue.code == 'const []') ||
        (targetType.isDartCoreMap && defaultValue.code == 'const {}') ||
        (targetType.isDartCoreSet && defaultValue.code == 'const {}');

    if (!isEmptyCollection &&
        !targetClass.library.typeSystem.isAssignableTo(
          defaultValue.type!,
          targetType,
        )) {
      throw InvalidGenerationSourceError(
        'Type mismatch for default value of "$name": expected '
        '${targetType.getDisplayString()} but got '
        '${defaultValue.type!.getDisplayString()}.',
        element: elementContext,
      );
    }
  }

  static void _writeArg(
    StringBuffer buffer,
    FormalParameterElement param,
    String expr,
  ) {
    if (param.isNamed) {
      buffer.writeln('${param.name}: $expr,');
    } else {
      buffer.writeln('$expr,');
    }
  }

  static void _buildConstructorArgs({
    required StringBuffer buffer,
    required ClassElement targetClass,
    required List<FormalParameterElement> targetParams,
    required List<String> assignedParams,
    required _SourceFieldResolver fieldResolver,
    required _TypeMappingResolver typeResolver,
    required String extensionMethodName,
    required List<String> ignoreFields,
    required Map<String, DefaultValueConfig> defaultValues,
    required Map<String, String> customMappings,
    required Element elementContext,
  }) {
    for (final param in targetParams) {
      final paramName = param.name;
      if (paramName == null || ignoreFields.contains(paramName)) {
        continue;
      }

      _validateDefaultValue(
        name: paramName,
        targetType: param.type,
        defaultValue: defaultValues[paramName],
        targetClass: targetClass,
        elementContext: elementContext,
      );

      if (customMappings.containsKey(paramName)) {
        _writeArg(buffer, param, customMappings[paramName]!);
        assignedParams.add(paramName);
        continue;
      }

      final resolved = fieldResolver.resolve(paramName);
      if (resolved == null) {
        if (defaultValues.containsKey(paramName)) {
          buffer.writeln('$paramName: ${defaultValues[paramName]!},');
          assignedParams.add(paramName);
        } else if (param.isRequired) {
          throw InvalidGenerationSourceError(
            'Missing required field "$paramName" to construct '
            '${targetClass.name}. You can provide a `defaultValue` or '
            '`fieldMap`.',
            element: elementContext,
          );
        }
        continue;
      }

      final expr = typeResolver.resolveExpression(
        paramName: paramName,
        sourceFieldType: resolved.type,
        targetFieldType: param.type,
        accessString: resolved.accessString,
        extensionMethodName: extensionMethodName,
      );

      _writeArg(buffer, param, expr);
      assignedParams.add(paramName);
    }
  }

  static void _buildSetterAssignments({
    required StringBuffer buffer,
    required ClassElement targetClass,
    required List<String> assignedParams,
    required _SourceFieldResolver fieldResolver,
    required List<String> ignoreFields,
    required Map<String, DefaultValueConfig> defaultValues,
    required Map<String, String> customMappings,
    required Element elementContext,
  }) {
    for (final field in targetClass.fields) {
      final fieldName = field.name;
      if (fieldName == null ||
          field.isStatic ||
          field.isFinal ||
          field.setter == null ||
          assignedParams.contains(fieldName) ||
          ignoreFields.contains(fieldName)) {
        continue;
      }

      _validateDefaultValue(
        name: fieldName,
        targetType: field.type,
        defaultValue: defaultValues[fieldName],
        targetClass: targetClass,
        elementContext: elementContext,
      );

      if (customMappings.containsKey(fieldName)) {
        buffer.write('..$fieldName = ${customMappings[fieldName]}');
        assignedParams.add(fieldName);
        continue;
      }

      final resolved = fieldResolver.resolve(fieldName);
      if (resolved != null) {
        buffer.write('..$fieldName = ${resolved.accessString}');
        assignedParams.add(fieldName);
      }
    }
  }

  static void _validateStrictMode({
    required ClassElement targetClass,
    required List<FormalParameterElement> targetParams,
    required List<String> assignedParams,
    required List<String> ignoreFields,
    required Element elementContext,
  }) {
    final unmappedFields = <String>{};

    for (final param in targetParams) {
      if (param.name != null &&
          !assignedParams.contains(param.name) &&
          !ignoreFields.contains(param.name) &&
          !param.hasDefaultValue) {
        unmappedFields.add(param.name!);
      }
    }

    for (final field in targetClass.fields) {
      final fieldName = field.name;
      if (fieldName == null ||
          field.isStatic ||
          field.isFinal ||
          field.setter == null) {
        continue;
      }
      if (!assignedParams.contains(fieldName) &&
          !ignoreFields.contains(fieldName) &&
          !field.hasInitializer) {
        unmappedFields.add(fieldName);
      }
    }

    if (unmappedFields.isNotEmpty) {
      throw InvalidGenerationSourceError(
        'Strict mode is enabled, but the following target properties are '
        'unmapped: ${unmappedFields.join(', ')}.\n'
        'To fix this, map them from the source, provide a defaultValue, or '
        'ignore them using @OmniField or mappings.',
        element: elementContext,
      );
    }
  }
}

class _SourceFieldResolver {
  final List<ClassElement> sourceClasses;
  final List<String> sourceVarNames;
  final Map<String, String> fieldMaps;
  final Element elementContext;
  final Map<String, List<ResolvedFieldInfo>> _availableSourceFields = {};

  _SourceFieldResolver({
    required this.sourceClasses,
    required this.sourceVarNames,
    required this.fieldMaps,
    required this.elementContext,
  }) {
    _collectSourceFields();
  }

  void _collectSourceFields() {
    for (var i = 0; i < sourceClasses.length; i++) {
      final sClass = sourceClasses[i];
      final sVar = sourceVarNames[i];
      String getAccess(String name) => sVar == 'this' ? name : '$sVar.$name';

      final addedAccesses = <String>{};

      void tryAdd(String name, DartType type) {
        final access = getAccess(name);
        if (addedAccesses.add(access)) {
          _availableSourceFields
              .putIfAbsent(name, () => [])
              .add(ResolvedFieldInfo(type, access, sClass));
        }
      }

      final typesToCheck = <InterfaceElement>[
        sClass,
        ...sClass.allSupertypes
            .map((t) => t.element)
            .whereType<InterfaceElement>(),
      ];

      for (final element in typesToCheck) {
        if (element.name == 'Object') {
          continue;
        }
        for (final f in element.fields) {
          if (!f.isStatic && f.name != null) {
            tryAdd(f.name!, f.type);
          }
        }
        for (final g in element.getters) {
          if (!g.isStatic && g.name != null) {
            tryAdd(g.name!, g.returnType);
          }
        }
      }
    }
  }

  ResolvedFieldInfo? resolve(String targetFieldName) {
    var sourceFieldName = targetFieldName;
    for (final entry in fieldMaps.entries) {
      if (entry.value == targetFieldName) {
        sourceFieldName = entry.key;
        break;
      }
    }

    if (sourceFieldName.contains('.')) {
      final dotResolved = _resolveDotPath(sourceFieldName);
      if (dotResolved != null) {
        return dotResolved;
      }
    }

    final directMatches = _availableSourceFields[sourceFieldName];
    if (directMatches != null && directMatches.isNotEmpty) {
      if (directMatches.length > 1) {
        throw InvalidGenerationSourceError(
          'Ambiguous mapping for target field "$targetFieldName". It exists '
          'in multiple source classes. Please map it explicitly using '
          'fieldMaps.',
          element: elementContext,
        );
      }
      return directMatches.first;
    }

    final nestedMatches = <ResolvedFieldInfo>[];
    for (var i = 0; i < sourceClasses.length; i++) {
      final nestedField = resolveNestedField(
        sourceClasses[i],
        sourceFieldName,
        sourceVarNames[i] == 'this' ? '' : sourceVarNames[i],
      );
      if (nestedField != null) {
        nestedMatches.add(
          ResolvedFieldInfo(
            nestedField.type,
            nestedField.path,
            sourceClasses[i],
          ),
        );
      }
    }

    if (nestedMatches.isNotEmpty) {
      if (nestedMatches.length > 1) {
        throw InvalidGenerationSourceError(
          'Ambiguous nested mapping for target field "$targetFieldName". It '
          'exists in multiple source classes. Please map it explicitly using '
          'fieldMaps.',
          element: elementContext,
        );
      }
      return nestedMatches.first;
    }

    return null;
  }

  ResolvedFieldInfo? _resolveDotPath(String sourceFieldName) {
    final parts = sourceFieldName.split('.');
    final prefix = parts.first;
    final rest = parts.skip(1).join('.');

    // 1. Check if prefix matches a parameter name (Multiple Sources)
    for (var i = 0; i < sourceVarNames.length; i++) {
      if (sourceVarNames[i] == prefix) {
        final sClass = sourceClasses[i];
        final nestedField = resolveNestedField(
          sClass,
          rest,
          sourceVarNames[i] == 'this' ? '' : sourceVarNames[i],
        );
        if (nestedField != null) {
          return ResolvedFieldInfo(nestedField.type, nestedField.path, sClass);
        }
      }
    }

    // 2. Check if the entire path resolves against ANY source
    for (var i = 0; i < sourceVarNames.length; i++) {
      final sClass = sourceClasses[i];
      final varName = sourceVarNames[i];
      final nestedField = resolveNestedField(
        sClass,
        sourceFieldName,
        varName == 'this' ? '' : varName,
      );
      if (nestedField != null) {
        return ResolvedFieldInfo(nestedField.type, nestedField.path, sClass);
      }
    }

    return null;
  }
}

class _TypeMappingResolver {
  final ClassElement? mapperClass;
  final Element elementContext;
  final List<DartType> converters;
  final List<DartType> uses;
  final Map<String, DefaultValueConfig> defaultValues;

  _TypeMappingResolver({
    required this.mapperClass,
    required this.elementContext,
    required this.converters,
    required this.uses,
    required this.defaultValues,
  });

  String resolveExpression({
    required String paramName,
    required DartType sourceFieldType,
    required DartType targetFieldType,
    required String accessString,
    required String extensionMethodName,
  }) {
    final matchingConverter = _findConverter(sourceFieldType, targetFieldType);
    if (matchingConverter != null) {
      return 'const ${matchingConverter.element?.name}().convert($accessString)';
    }

    final nestedMapper = _findNestedMapper(sourceFieldType, targetFieldType);
    if (nestedMapper != null) {
      return '$accessString != null ? ${nestedMapper.name}(($accessString)!) : null';
    }

    final usesInvocation = _findUsesInvocation(
      paramName: paramName,
      sourceFieldType: sourceFieldType,
      targetFieldType: targetFieldType,
      accessString: accessString,
    );
    if (usesInvocation != null) {
      return usesInvocation;
    }

    final isPathNullable =
        sourceFieldType.nullabilitySuffix == NullabilitySuffix.question ||
        accessString.contains('?.');
    final sourceTypeElement = sourceFieldType.element;
    final targetTypeElement = targetFieldType.element;

    if (sourceTypeElement != null &&
        targetTypeElement != null &&
        sourceTypeElement != targetTypeElement) {
      // Automatic Enum Mapping
      if (sourceTypeElement is EnumElement &&
          targetTypeElement is EnumElement) {
        final targetEnumName = targetTypeElement.name;
        if (isPathNullable) {
          return '$accessString != null ? '
              '$targetEnumName.values.byName(($accessString)!.name) : null';
        }
        return '$targetEnumName.values.byName($accessString.name)';
      }

      // Automatic Nested Mapping
      if (sourceFieldType.isDartCoreList && targetFieldType.isDartCoreList) {
        return '$accessString${isPathNullable ? '?' : ''}'
            '.map((e) => e.$extensionMethodName()).toList()';
      }
      return '$accessString${isPathNullable ? '?' : ''}.$extensionMethodName()';
    }

    final targetNullable =
        targetFieldType.nullabilitySuffix == NullabilitySuffix.question;
    if (isPathNullable && !targetNullable) {
      final defaultValue = defaultValues[paramName];
      if (defaultValue != null) {
        return '$accessString ?? $defaultValue';
      }
      throw InvalidGenerationSourceError(
        'Nullability mismatch for field "$paramName": source path is nullable '
        'but target is not, and no default value is provided.',
        element: elementContext,
      );
    }

    return accessString;
  }

  DartType? _findConverter(DartType sourceFieldType, DartType targetFieldType) {
    if (sourceFieldType.element == targetFieldType.element) {
      return null;
    }

    for (final converter in converters) {
      final classElement = converter.element;
      if (classElement is! ClassElement) {
        continue;
      }
      final omniConverter = classElement.allSupertypes
          .where((t) => t.element.name == 'OmniConverter')
          .firstOrNull;
      if (omniConverter != null && omniConverter.typeArguments.length == 2) {
        final sType = omniConverter.typeArguments[0];
        final tType = omniConverter.typeArguments[1];
        if (sType.element == sourceFieldType.element &&
            tType.element == targetFieldType.element) {
          return converter;
        }
      }
    }
    return null;
  }

  MethodElement? _findNestedMapper(
    DartType sourceFieldType,
    DartType targetFieldType,
  ) {
    final currentMapper = mapperClass;
    final sourceTypeElement = sourceFieldType.element;
    final targetTypeElement = targetFieldType.element;
    if (currentMapper == null ||
        sourceTypeElement == null ||
        targetTypeElement == null ||
        sourceTypeElement == targetTypeElement) {
      return null;
    }

    final tgtStr = targetFieldType.getDisplayString();
    final srcStr = sourceFieldType.getDisplayString();
    for (final m in currentMapper.methods) {
      if (m.isAbstract && m.formalParameters.length == 1) {
        final retStr = m.returnType.getDisplayString();
        final paramStr = m.formalParameters.first.type.getDisplayString();
        if (retStr == tgtStr && paramStr == srcStr) {
          return m;
        }
      }
    }
    return null;
  }

  String? _findUsesInvocation({
    required String paramName,
    required DartType sourceFieldType,
    required DartType targetFieldType,
    required String accessString,
  }) {
    if (sourceFieldType.getDisplayString() ==
        targetFieldType.getDisplayString()) {
      return null;
    }

    final isListMapping =
        sourceFieldType.isDartCoreList && targetFieldType.isDartCoreList;
    var expectedSource = sourceFieldType;
    var expectedTarget = targetFieldType;

    if (isListMapping &&
        sourceFieldType is ParameterizedType &&
        targetFieldType is ParameterizedType) {
      expectedSource = sourceFieldType.typeArguments.first;
      expectedTarget = targetFieldType.typeArguments.first;
    }

    final tgtStr = expectedTarget.getDisplayString().replaceAll('?', '');
    final srcStr = expectedSource.getDisplayString().replaceAll('?', '');

    for (final useType in uses) {
      final classElement = useType.element;
      if (classElement is! ClassElement) {
        continue;
      }

      MethodElement? matchingMethod;
      for (final m in classElement.methods) {
        if (!m.isStatic && m.formalParameters.length == 1) {
          final retStr = m.returnType.getDisplayString().replaceAll('?', '');
          final paramStr = m.formalParameters.first.type
              .getDisplayString()
              .replaceAll('?', '');
          if (retStr == tgtStr && paramStr == srcStr) {
            matchingMethod = m;
            break;
          }
        }
      }

      if (matchingMethod == null) {
        continue;
      }

      final caller = _resolveDependencyCaller(classElement);
      final isPathNullable =
          sourceFieldType.nullabilitySuffix == NullabilitySuffix.question ||
          accessString.contains('?.');
      final targetNonNullable =
          targetFieldType.nullabilitySuffix != NullabilitySuffix.question;
      final defaultValue = defaultValues[paramName];

      if (isListMapping) {
        final invocation =
            '$accessString${isPathNullable ? '?' : ''}'
            '.map((e) => $caller.${matchingMethod.name}(e)).toList()';
        return (isPathNullable && targetNonNullable)
            ? '$invocation ?? $defaultValue'
            : invocation;
      }

      if (isPathNullable) {
        final fallback = targetNonNullable ? '$defaultValue' : 'null';
        return '$accessString != null ? '
            '$caller.${matchingMethod.name}(($accessString)!) : $fallback';
      }

      return '$caller.${matchingMethod.name}($accessString)';
    }

    return null;
  }

  String _resolveDependencyCaller(ClassElement classElement) {
    final currentMapper = mapperClass;
    if (currentMapper != null) {
      for (final field in currentMapper.fields) {
        if (field.type.element == classElement && field.name != null) {
          return field.name!;
        }
      }
      for (final getter in currentMapper.getters) {
        if (getter.returnType.element == classElement && getter.name != null) {
          return getter.name!;
        }
      }
    }

    final hasZeroArgConstructor = classElement.constructors.any(
      (c) =>
          (c.name == null || c.name!.isEmpty || c.name == 'new') &&
          c.formalParameters.every((p) => p.isOptional),
    );
    if (!hasZeroArgConstructor) {
      throw InvalidGenerationSourceError(
        'The dependency ${classElement.name} requires arguments in its '
        'constructor. You must inject it via a field or getter.',
        element: elementContext,
      );
    }

    final callerName = classElement.isAbstract
        ? '${classElement.name}Impl'
        : classElement.name;
    return '$callerName()';
  }
}
