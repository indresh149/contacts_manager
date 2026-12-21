import 'package:equatable/equatable.dart';

import '../../domain/entities/contact.dart';

/// Wire format of a dummyjson user. Hand-written (de)serialization keeps the
/// mapping explicit and tolerant of missing/null fields.
class ContactDto extends Equatable {
  const ContactDto({
    this.id,
    this.firstName = '',
    this.lastName = '',
    this.email = '',
    this.phone = '',
    this.image,
    this.company = '',
    this.jobTitle = '',
    this.city = '',
    this.address = '',
    this.country = '',
    this.birthDate = '',
  });

  factory ContactDto.fromJson(Map<String, dynamic> json) {
    final company = _map(json['company']);
    final address = _map(json['address']);
    return ContactDto(
      id: _int(json['id']),
      firstName: _str(json['firstName']),
      lastName: _str(json['lastName']),
      email: _str(json['email']),
      phone: _str(json['phone']),
      image: _nullableStr(json['image']),
      company: _str(company['name']),
      jobTitle: _str(company['title']),
      city: _str(address['city']),
      address: _str(address['address']),
      country: _str(address['country']),
      birthDate: _str(json['birthDate']),
    );
  }

  factory ContactDto.fromEntity(Contact c) => ContactDto(
        id: c.remoteId,
        firstName: c.firstName,
        lastName: c.lastName,
        email: c.email,
        phone: c.phone,
        image: c.imageUrl,
        company: c.company,
        jobTitle: c.jobTitle,
        city: c.city,
        address: c.address,
        country: c.country,
        birthDate: c.birthDate,
      );

  final int? id;
  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String? image;
  final String company;
  final String jobTitle;
  final String city;
  final String address;
  final String country;
  final String birthDate;

  /// Body for POST/PUT. Only the fields the app lets users edit.
  Map<String, dynamic> toJson() => {
        'firstName': firstName,
        'lastName': lastName,
        'email': email,
        'phone': phone,
        'company': {'name': company, 'title': jobTitle},
        'address': {'city': city},
      };

  /// Server rows get a deterministic local id so re-fetching a page upserts
  /// instead of duplicating.
  static String localIdFor(int remoteId) => 'r_$remoteId';

  Contact toEntity() {
    final rid = id;
    if (rid == null) throw const FormatException('Remote user without id');
    return Contact(
      id: localIdFor(rid),
      remoteId: rid,
      firstName: firstName,
      lastName: lastName,
      email: email,
      phone: phone,
      imageUrl: image,
      company: company,
      jobTitle: jobTitle,
      city: city,
      address: address,
      country: country,
      birthDate: birthDate,
    );
  }

  static Map<String, dynamic> _map(Object? v) =>
      v is Map<String, dynamic> ? v : const <String, dynamic>{};
  static String _str(Object? v) => v is String ? v.trim() : '';
  static String? _nullableStr(Object? v) =>
      v is String && v.trim().isNotEmpty ? v.trim() : null;
  static int? _int(Object? v) => switch (v) {
        final int i => i,
        final num n => n.toInt(),
        final String s => int.tryParse(s),
        _ => null,
      };

  @override
  List<Object?> get props =>
      [id, firstName, lastName, email, phone, image, company, jobTitle, city, address, country, birthDate];
}

/// One page of the `/users` or `/users/search` response.
class RemoteUsersPage {
  const RemoteUsersPage({required this.users, required this.total});

  factory RemoteUsersPage.fromJson(Map<String, dynamic> json) {
    final raw = json['users'];
    final users = raw is List
        ? raw.whereType<Map<String, dynamic>>().map(ContactDto.fromJson).where((u) => u.id != null).toList()
        : <ContactDto>[];
    final total = json['total'];
    return RemoteUsersPage(users: users, total: total is int ? total : users.length);
  }

  final List<ContactDto> users;
  final int total;
}
