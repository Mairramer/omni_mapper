// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
// coverage:ignore-file

part of 'enum_mapping.dart';

// **************************************************************************
// MapperGenerator
// **************************************************************************

extension UserModelToEntity on UserModel {
  UserEntity toEntity() {
    return UserEntity(
      id: id,
      role: UserRole.values.byName(role.name),
      secondaryRole: secondaryRole != null
          ? UserRole.values.byName((secondaryRole)!.name)
          : null,
    );
  }
}

extension UserModelToEntityList on Iterable<UserModel> {
  List<UserEntity> toEntityList() {
    return map((e) => e.toEntity()).toList();
  }
}
