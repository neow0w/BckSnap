class PatientProfile {
  final String id;
  final String name;
  final DateTime? dateOfBirth;
  final String? phone;
  final String? address;
  final bool sameAddressAsAccount;

  const PatientProfile({
    required this.id,
    required this.name,
    this.dateOfBirth,
    this.phone,
    this.address,
    this.sameAddressAsAccount = false,
  });

  factory PatientProfile.fromMap(String id, Map<String, dynamic> data) {
    final dob = data['dateOfBirth'];

    return PatientProfile(
      id: id,
      name: (data['name'] as String?) ?? '',
      dateOfBirth: dob is String ? DateTime.tryParse(dob) : null,
      phone: data['phone'] as String?,
      address: data['address'] as String?,
      sameAddressAsAccount: data['sameAddressAsAccount'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name.trim(),
      'dateOfBirth': dateOfBirth?.toIso8601String().split('T').first,
      'phone': phone,
      'address': address,
      'sameAddressAsAccount': sameAddressAsAccount,
    };
  }
}
