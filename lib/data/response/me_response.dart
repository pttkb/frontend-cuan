import 'package:json_annotation/json_annotation.dart';
part 'me_response.g.dart';

@JsonSerializable()
class MeResponse {
  final String name;
  final String? username;
  @JsonKey(name: 'birth_place')
  final String? birthPlace;

  @JsonKey(name: 'birth_date')
  final String? birthDate;
  final String? domicile;
  final String email;
  final String? phone;

  final String role;
  @JsonKey(name: 'is_member')
  final bool isMember;
  @JsonKey(name: 'member_until')
  final String? memberUntil;
  @JsonKey(name: 'package_code')
  final String? packageCode;

  /// Kunci ubah profil: tanggal (ISO) profil bisa diubah lagi; null = tidak terkunci.
  @JsonKey(name: 'profile_change_available_on')
  final String? profileChangeAvailableOn;

  /// Lama kunci dalam hari (0 = tanpa kunci, juga untuk backend lama).
  @JsonKey(name: 'profile_change_cooldown_days', defaultValue: 0)
  final int profileChangeCooldownDays;

  /// Kunci nomor HP saja (nomor dari daftar akun atau diganti admin); ikut terisi selama profil terkunci.
  @JsonKey(name: 'phone_change_available_on')
  final String? phoneChangeAvailableOn;
  MeResponse({
    required this.name,
    this.username,
    this.birthPlace,
    this.birthDate,
    this.domicile,
    required this.email,
    this.phone,
    required this.role,
    required this.isMember,
    this.memberUntil,
    this.packageCode,
    this.profileChangeAvailableOn,
    this.profileChangeCooldownDays = 0,
    this.phoneChangeAvailableOn,
  });

  /// Salinan dengan sebagian field diganti (null = tetap).
  MeResponse copyWith({
    String? name,
    String? birthPlace,
    String? birthDate,
    String? domicile,
    String? phone,
  }) => MeResponse(
    name: name ?? this.name,
    username: username,
    birthPlace: birthPlace ?? this.birthPlace,
    birthDate: birthDate ?? this.birthDate,
    domicile: domicile ?? this.domicile,
    email: email,
    phone: phone ?? this.phone,
    role: role,
    isMember: isMember,
    memberUntil: memberUntil,
    packageCode: packageCode,
    profileChangeAvailableOn: profileChangeAvailableOn,
    profileChangeCooldownDays: profileChangeCooldownDays,
    phoneChangeAvailableOn: phoneChangeAvailableOn,
  );

  factory MeResponse.fromJson(Map<String, dynamic> json) =>
      _$MeResponseFromJson(json);
  Map<String, dynamic> toJson() => _$MeResponseToJson(this);
}
