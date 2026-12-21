import 'package:equatable/equatable.dart';

enum SyncStatus { synced, pending, failed }

/// A contact as the app sees it. Always read from the local database.
class Contact extends Equatable {
  const Contact({
    required this.id,
    required this.firstName,
    this.remoteId,
    this.lastName = '',
    this.email = '',
    this.phone = '',
    this.imageUrl,
    this.company = '',
    this.jobTitle = '',
    this.city = '',
    this.address = '',
    this.country = '',
    this.birthDate = '',
    this.syncStatus = SyncStatus.synced,
    this.syncError,
  });

  /// Stable local identifier (`r_<remoteId>` for server rows, a UUID for
  /// contacts created on this device).
  final String id;

  /// Server id, known once the contact exists on the server.
  final int? remoteId;
  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String? imageUrl;
  final String company;
  final String jobTitle;
  final String city;
  final String address;
  final String country;
  final String birthDate;
  final SyncStatus syncStatus;
  final String? syncError;

  String get fullName => '$firstName $lastName'.trim();

  String get initials {
    final parts = [firstName, lastName]
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty);
    final letters = parts.map((p) => String.fromCharCode(p.runes.first));
    final result = letters.join().toUpperCase();
    return result.isEmpty ? '?' : result;
  }

  Contact copyWith({
    int? remoteId,
    String? firstName,
    String? lastName,
    String? email,
    String? phone,
    String? imageUrl,
    String? company,
    String? jobTitle,
    String? city,
    String? address,
    String? country,
    String? birthDate,
    SyncStatus? syncStatus,
    String? syncError,
    bool clearSyncError = false,
  }) {
    return Contact(
      id: id,
      remoteId: remoteId ?? this.remoteId,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      imageUrl: imageUrl ?? this.imageUrl,
      company: company ?? this.company,
      jobTitle: jobTitle ?? this.jobTitle,
      city: city ?? this.city,
      address: address ?? this.address,
      country: country ?? this.country,
      birthDate: birthDate ?? this.birthDate,
      syncStatus: syncStatus ?? this.syncStatus,
      syncError: clearSyncError ? null : (syncError ?? this.syncError),
    );
  }

  @override
  List<Object?> get props => [
        id,
        remoteId,
        firstName,
        lastName,
        email,
        phone,
        imageUrl,
        company,
        jobTitle,
        city,
        address,
        country,
        birthDate,
        syncStatus,
        syncError,
      ];
}
