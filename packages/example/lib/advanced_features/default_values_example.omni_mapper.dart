// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
// coverage:ignore-file

part of 'default_values_example.dart';

// **************************************************************************
// MapperGenerator
// **************************************************************************

extension DeviceModelToEntity on DeviceModel {
  DeviceEntity toEntity() {
    return DeviceEntity(
      deviceId: deviceId,
      type: DeviceType.web,
      isActive: true,
      loginCount: 0,
      version: 1.0,
    );
  }
}

extension DeviceModelToEntityList on Iterable<DeviceModel> {
  List<DeviceEntity> toEntityList() {
    return map((e) => e.toEntity()).toList();
  }
}

extension AppStateModelToEntity on AppStateModel {
  AppStateEntity toEntity() {
    return AppStateEntity(
      userId: 999,
      config: const CustomConfig(theme: 'dark', enableNotifications: true),
    );
  }
}

extension AppStateModelToEntityList on Iterable<AppStateModel> {
  List<AppStateEntity> toEntityList() {
    return map((e) => e.toEntity()).toList();
  }
}
