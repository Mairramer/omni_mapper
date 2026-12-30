// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
// coverage:ignore-file

part of 'multiple_sources.dart';

// **************************************************************************
// MapperGenerator
// **************************************************************************

class UserProfileMapperImpl extends UserProfileMapper {
  UserProfileMapperImpl();

  @override
  UserProfile toProfile(
    User user,
    Address address,
  ) {
    const UserProfileHook().before(user);
    final target = UserProfile(
      id: user.id,
      name: user.name,
      street: address.street,
      city: address.city,
      zipCode: address.zipCode,
    );
    const UserProfileHook().after(user, target);
    return target;
  }
}
