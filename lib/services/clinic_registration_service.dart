import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;

import 'dart:convert';
import 'dart:typed_data';

import 'api_client.dart';
import 'auth_service.dart';
import '../config/backend_config.dart';

/// A clinic's request to join BckSnap.
class ClinicRegistration {
  final String id; // same as the applicant's user id
  final String applicantId;
  final String applicantName;
  final String applicantEmail;
  final String clinicName;
  final String address;
  final String phone;
  final String clinicEmail;
  final String? description;
  final String? licenseNumber;
  final List<String> services;
  final bool supportsPhysical;
  final bool supportsOnline;
  final String status; // pending / approved / rejected
  final String? rejectionReason;
  final DateTime? createdAt;

  const ClinicRegistration({
    required this.id,
    required this.applicantId,
    required this.applicantName,
    required this.applicantEmail,
    required this.clinicName,
    required this.address,
    required this.phone,
    required this.clinicEmail,
    required this.services,
    required this.supportsPhysical,
    required this.supportsOnline,
    required this.status,
    this.description,
    this.licenseNumber,
    this.rejectionReason,
    this.createdAt,
  });

  factory ClinicRegistration.fromMap(String id, Map<String, dynamic> m) =>
      ClinicRegistration(
        id: id,
        applicantId: (m['applicantId'] ?? id).toString(),
        applicantName: (m['applicantName'] ?? '').toString(),
        applicantEmail: (m['applicantEmail'] ?? '').toString(),
        clinicName: (m['clinicName'] ?? 'Clinic').toString(),
        address: (m['address'] ?? '').toString(),
        phone: (m['phone'] ?? '').toString(),
        clinicEmail: (m['clinicEmail'] ?? '').toString(),
        description: m['description'] as String?,
        licenseNumber: m['licenseNumber'] as String?,
        services: [
          for (final s in (m['services'] as List? ?? const [])) s.toString(),
        ],
        supportsPhysical: m['supportsPhysical'] == true,
        supportsOnline: m['supportsOnline'] == true,
        status: (m['status'] ?? 'pending').toString(),
        rejectionReason: m['rejectionReason'] as String?,
        createdAt: m['createdAt'] is Timestamp
            ? (m['createdAt'] as Timestamp).toDate()
            : null,
      );
}

/// The developer reviews clinic registrations.
class ClinicRegistrationService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  dynamic get _me {
    final u = AuthService().currentUser;
    if (u == null || u.role != 'developer') {
      throw ApiException(
        403,
        'Only the developer can review clinic registrations.',
      );
    }
    return u;
  }

  /// Live list, newest first.
  Stream<List<ClinicRegistration>> stream() {
    return _db.collection('clinicRegistrations').snapshots().map((snap) {
      final list = [
        for (final d in snap.docs) ClinicRegistration.fromMap(d.id, d.data()),
      ];
      final now = DateTime.now();
      list.sort((a, b) => (b.createdAt ?? now).compareTo(a.createdAt ?? now));
      return list;
    });
  }

  /// Downloads a registration document through the authenticated Worker.
  /// The Worker verifies the Firebase token and developer role before
  /// returning the private Cloudinary file.
  Future<ClinicRegistrationDocument> getDocument({
    required String clinicId,
    required String documentType,
  }) async {
    _me; // Enforce the developer role in the app before making the request.

    if (!const ['birCertificate', 'dohLto'].contains(documentType)) {
      throw ApiException(400, 'Invalid registration document type.');
    }

    try {
      final token = await AuthService().getFirebaseIdToken();
      final uri =
          Uri.parse('${BackendConfig.baseUrl}/api/clinic-registration/document')
              .replace(
                queryParameters: {
                  'clinicId': clinicId,
                  'documentType': documentType,
                },
              );

      final response = await http
          .get(uri, headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 30));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        var message = 'Could not retrieve this document.';
        try {
          final decoded = jsonDecode(response.body);
          if (decoded is Map && decoded['error'] is String) {
            message = decoded['error'] as String;
          }
        } catch (_) {}
        throw ApiException(response.statusCode, message);
      }

      final contentType =
          response.headers['content-type']?.split(';').first.trim() ??
          'application/octet-stream';
      if (!contentType.startsWith('application/pdf') &&
          !contentType.startsWith('image/')) {
        throw ApiException(502, 'The server returned an unsupported file.');
      }

      return ClinicRegistrationDocument(
        bytes: response.bodyBytes,
        contentType: contentType,
      );
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException(
        0,
        'Unable to retrieve the document. Check your connection and try again.',
      );
    }
  }

  /// Creates the clinic and activates the applicant as its administrator.
  Future<void> approve(
    ClinicRegistration r, {
    double? latitude,
    double? longitude,
  }) async {
    final me = _me;
    try {
      final clinicRef = _db.collection('clinics').doc();
      final batch = _db.batch();
      batch.set(clinicRef, {
        'name': r.clinicName,
        'description': r.description,
        'address': r.address,
        'latitude': latitude,
        'longitude': longitude,
        'phone': r.phone,
        'email': r.clinicEmail,
        'timezone': 'Asia/Manila',
        'operatingHours': <String, dynamic>{},
        'supportsOnline': r.supportsOnline,
        'supportsPhysical': r.supportsPhysical,
        'services': r.services,
        'registrationId': r.id,
        'createdAt': FieldValue.serverTimestamp(),
      });
      batch.update(_db.collection('users').doc(r.applicantId), {
        'status': 'active',
        'clinicId': clinicRef.id,
      });
      batch.update(_db.collection('clinicRegistrations').doc(r.id), {
        'status': 'approved',
        'clinicId': clinicRef.id,
        'rejectionReason': null,
        'reviewedBy': me.id,
        'reviewedAt': FieldValue.serverTimestamp(),
      });
      await batch.commit();
    } on FirebaseException catch (e) {
      throw apiErrorFrom(e);
    }
  }

  Future<void> reject(ClinicRegistration r, String reason) async {
    final me = _me;
    try {
      final batch = _db.batch();
      batch.update(_db.collection('users').doc(r.applicantId), {
        'status': 'rejected',
      });
      batch.update(_db.collection('clinicRegistrations').doc(r.id), {
        'status': 'rejected',
        'rejectionReason': reason.trim().isEmpty ? null : reason.trim(),
        'reviewedBy': me.id,
        'reviewedAt': FieldValue.serverTimestamp(),
      });
      await batch.commit();
    } on FirebaseException catch (e) {
      throw apiErrorFrom(e);
    }
  }
}

/// Private registration document returned by the authenticated Worker.
class ClinicRegistrationDocument {
  final Uint8List bytes;
  final String contentType;

  const ClinicRegistrationDocument({
    required this.bytes,
    required this.contentType,
  });
}
