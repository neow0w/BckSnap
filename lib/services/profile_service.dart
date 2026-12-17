import 'package:cloud_firestore/cloud_firestore.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../core/image_compress.dart';
import '../core/profile_crypto.dart';
import '../models/staff_profile.dart';
import 'api_client.dart';
import 'audit_log.dart';
import 'auth_service.dart';
import '../core/format.dart';
import '../config/backend_config.dart';

/// The doctor and receptionist profiles of a clinic.
/// staffProfiles/{id}: one profile.
/// doctors/{id}: the public card patients book (same id), created when a
/// doctor profile becomes active.
class ProfileService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final AuthService _auth = AuthService();

  dynamic get _me {
    final u = _auth.currentUser;
    if (u == null) throw ApiException(401, 'Please log in again.');
    return u;
  }

  String _providerType(StaffProfile p) {
    if (p.role == 'pt') {
      return 'Physical Therapist';
    }

    return p.professionalType;
  }

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on FirebaseException catch (e) {
      throw apiErrorFrom(e);
    }
  }

  void _requireAdmin() {
    if (_me.role != 'admin') {
      throw ApiException(403, 'Only the clinic administrator can do that.');
    }
  }

  static Map<String, dynamic> _doctorCard(
    String id,
    String clinicId,
    String name,
    String professionalType,
    List<String> professions,
  ) {
    final requiresReferral = professionalType == 'Physical Therapist';

    return {
      'userId': id,
      'clinicId': clinicId,
      'name': name,
      'professionalType': professionalType,
      'specializations': professions,
      'requiresReferral': requiresReferral,
      'supportsOnline': true,
      'supportsPhysical': true,
      'active': true,
    };
  }

  DocumentReference<Map<String, dynamic>> _roleSlotRef(
    String clinicId,
    String role,
  ) {
    return _db.collection('clinicStaffRoleSlots').doc('${clinicId}_$role');
  }

  /// All profiles of the clinic (or only the active ones).
  Future<List<StaffProfile>> profiles({bool activeOnly = false}) => _guard(
    () async {
      final snap = await _db
          .collection('staffProfiles')
          .where('clinicId', isEqualTo: _me.clinicId)
          .get();
      final list = [
        for (final d in snap.docs) StaffProfile.fromMap(d.id, d.data()),
      ];
      list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return activeOnly ? list.where((p) => p.isActive).toList() : list;
    },
  );

  /// Admin: initialize the clinic's one-receptionist and one-PT slots.
  /// Existing profile documents and passwords are never modified.

  /// Admin: initialize the clinic's one-receptionist and one-PT slots.
  /// Existing profile documents and passwords are never modified.
  Future<void> initializeClinicRoleSlots() => _guard(() async {
    _requireAdmin();

    final clinicId = _me.clinicId as String?;
    if (clinicId == null || clinicId.isEmpty) {
      throw ApiException(403, 'No clinic is assigned to this account.');
    }

    const roles = ['receptionist', 'pt'];

    // Find existing profiles that still occupy their role slots.
    final assignments = <String, String>{};

    for (final role in roles) {
      final snap = await _db
          .collection('staffProfiles')
          .where('clinicId', isEqualTo: clinicId)
          .where('role', isEqualTo: role)
          .get();

      final eligible = snap.docs
          .where((doc) => doc.data()['status'] != 'rejected')
          .toList();

      if (eligible.length != 1) {
        throw ApiException(
          409,
          'Expected exactly one existing $role profile, '
          'but found ${eligible.length}. Please review the clinic profiles.',
        );
      }

      assignments[role] = eligible.first.id;
    }

    var createdAnySlot = false;

    await _db.runTransaction((transaction) async {
      createdAnySlot = false;

      final profileSnapshots =
          <String, DocumentSnapshot<Map<String, dynamic>>>{};
      final slotSnapshots = <String, DocumentSnapshot<Map<String, dynamic>>>{};

      // Read all profile documents.
      for (final entry in assignments.entries) {
        final ref = _db.collection('staffProfiles').doc(entry.value);
        profileSnapshots[entry.key] = await transaction.get(ref);
      }

      // Read all slot documents.
      for (final role in roles) {
        slotSnapshots[role] = await transaction.get(
          _roleSlotRef(clinicId, role),
        );
      }

      // Validate all existing profiles and slots before writing.
      for (final role in roles) {
        final profile = profileSnapshots[role]!;
        final data = profile.data();

        if (!profile.exists ||
            data == null ||
            data['clinicId'] != clinicId ||
            data['role'] != role ||
            data['status'] == 'rejected') {
          throw ApiException(
            409,
            'The existing $role profile changed during initialization. '
            'Please refresh and try again.',
          );
        }

        final slot = slotSnapshots[role]!;

        if (slot.exists) {
          final slotData = slot.data()!;

          if (slotData['profileId'] != assignments[role] ||
              slotData['clinicId'] != clinicId ||
              slotData['role'] != role) {
            throw ApiException(
              409,
              'The $role slot is already assigned to a different profile. '
              'Please review it before continuing.',
            );
          }
        }
      }

      // Create only missing slots.
      for (final role in roles) {
        if (!slotSnapshots[role]!.exists) {
          transaction.set(_roleSlotRef(clinicId, role), {
            'clinicId': clinicId,
            'role': role,
            'profileId': assignments[role],
            'createdAt': FieldValue.serverTimestamp(),
          });

          createdAnySlot = true;
        }
      }
    });

    // Only log when at least one slot was actually created.
    if (createdAnySlot) {
      await AuditLog.record(
        action: 'profile.role_slots_initialized',
        clinicId: clinicId,
        targetType: 'clinic',
        targetId: clinicId,
        targetName: 'Clinic staff role slots',
        details: 'Initialized receptionist and PT role slots.',
      );
    }
  });

  /// Live map of doctor id -> the date the doctor was marked "in".
  /// Use [isPresentToday] on the value (an old date means "out").
  Stream<Map<String, String>> doctorPresenceStream() => _db
      .collection('doctors')
      .where('clinicId', isEqualTo: _me.clinicId)
      .snapshots()
      .map(
        (snap) => {
          for (final d in snap.docs)
            if (d.data()['presentOn'] is String)
              d.id: d.data()['presentOn'] as String,
        },
      );

  /// Receptionist: mark a doctor as in the clinic today, or as out.
  /// The status is stored as today's date, so it resets by itself each day.
  /// Receptionist: mark a doctor or physical therapist as in the clinic today.
  Future<void> setDoctorPresent(StaffProfile p, bool present) =>
      _guard(() async {
        if (_me.role != 'receptionist') {
          throw ApiException(
            403,
            'Only the receptionist can change practitioner availability.',
          );
        }

        if ((p.role != 'doctor' && p.role != 'pt') || !p.isActive) {
          throw ApiException(
            400,
            'Only active doctors and physical therapists can be marked in.',
          );
        }

        final batch = _db.batch();

        batch.update(_db.collection('doctors').doc(p.id), {
          'presentOn': present ? clinicToday() : FieldValue.delete(),
        });

        AuditLog.addTo(
          batch,
          action: 'practitioner.presence_changed',
          targetType: 'profile',
          targetId: p.id,
          targetName: p.name,
          details: present ? 'in' : 'out',
        );

        await batch.commit();
      });

  /// Admin: the clinic's shared staff account, or null if not created yet.
  Future<Map<String, dynamic>?> staffAccount() => _guard(() async {
    final snap = await _db
        .collection('users')
        .where('clinicId', isEqualTo: _me.clinicId)
        .where('role', isEqualTo: 'clinic_staff')
        .limit(1)
        .get();
    if (snap.docs.isEmpty) return null;
    final d = snap.docs.first;
    return {
      'id': d.id,
      'email': d.data()['email'],
      'status': d.data()['status'] ?? 'active',
    };
  });

  /// Admin: creates profiles active immediately.
  /// Other staff: creates doctor, PT, or receptionist profiles pending approval.
  Future<void> createProfile({
    required String name,
    required String role,
    required String password,
    String professionalType = 'Doctor',
    List<String> professions = const [],
  }) => _guard(() async {
    final me = _me;
    final isAdmin = me.role == 'admin';

    const allowedCreators = {
      'admin',
      'clinic_staff',
      'receptionist',
      'doctor',
      'pt',
    };

    const allowedProfileRoles = {'doctor', 'pt', 'receptionist'};

    if (!allowedCreators.contains(me.role)) {
      throw ApiException(403, 'Your account cannot create staff profiles.');
    }

    if (!allowedProfileRoles.contains(role)) {
      throw ApiException(
        400,
        'You can only create doctor, physical therapist, or receptionist profiles.',
      );
    }

    final clinicId = me.clinicId as String?;
    if (clinicId == null || clinicId.isEmpty) {
      throw ApiException(403, 'No clinic is assigned to this account.');
    }

    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw ApiException(400, 'Please enter a profile name.');
    }

    final status = isAdmin ? 'active' : 'pending';
    final salt = ProfileCrypto.newSalt();
    final ref = _db.collection('staffProfiles').doc();

    final slotRef = role == 'doctor' ? null : _roleSlotRef(clinicId, role);

    await _db.runTransaction((transaction) async {
      // Read the slot before writing anything.
      if (slotRef != null) {
        final slot = await transaction.get(slotRef);

        if (slot.exists) {
          throw ApiException(
            409,
            role == 'pt'
                ? 'This clinic already has a Physical Therapist profile. The existing account must be rejected before another can be created.'
                : 'This clinic already has a Receptionist profile. The existing account must be rejected before another can be created.',
          );
        }
      }

      transaction.set(ref, {
        'clinicId': clinicId,
        'name': cleanName,
        'role': role,
        'professionalType': role == 'pt'
            ? 'Physical Therapist'
            : professionalType,
        'status': status,
        'professions': (role == 'doctor' || role == 'pt')
            ? professions
            : <String>[],
        'passwordSalt': salt,
        'passwordHash': ProfileCrypto.hash(salt, password),
        'createdByName': me.displayName,
        'createdByRole': me.role,
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (slotRef != null) {
        transaction.set(slotRef, {
          'clinicId': clinicId,
          'role': role,
          'profileId': ref.id,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      if (status == 'active' && (role == 'doctor' || role == 'pt')) {
        final providerType = role == 'pt'
            ? 'Physical Therapist'
            : professionalType;

        transaction.set(
          _db.collection('doctors').doc(ref.id),
          _doctorCard(ref.id, clinicId, cleanName, providerType, professions),
        );
      }
    });

    // Audit logging is best-effort and happens after the transaction.
    await AuditLog.record(
      action: 'profile.created',
      clinicId: clinicId,
      targetType: 'profile',
      targetId: ref.id,
      targetName: cleanName,
      details: '$role${status == 'pending' ? ', waiting for approval' : ''}',
    );
  });

  /// Admin: approve or reject a profile that is waiting.

  /// Admin: approve or reject a profile that is waiting.

  /// Admin: approve or reject a profile that is waiting.
  Future<void> review(StaffProfile p, {required bool approve}) => _guard(
    () async {
      _requireAdmin();

      final profileRef = _db.collection('staffProfiles').doc(p.id);
      final slotRef = (p.role == 'pt' || p.role == 'receptionist')
          ? _roleSlotRef(p.clinicId, p.role)
          : null;

      await _db.runTransaction((transaction) async {
        // Read everything before writing.
        final profileSnapshot = await transaction.get(profileRef);

        DocumentSnapshot<Map<String, dynamic>>? slotSnapshot;
        if (slotRef != null) {
          slotSnapshot = await transaction.get(slotRef);
        }

        final data = profileSnapshot.data();

        if (!profileSnapshot.exists ||
            data == null ||
            data['clinicId'] != p.clinicId ||
            data['role'] != p.role ||
            data['status'] != 'pending') {
          throw ApiException(
            409,
            'This profile is no longer waiting for approval. Refresh the page.',
          );
        }

        if (!approve &&
            slotSnapshot != null &&
            slotSnapshot.exists &&
            slotSnapshot.data()?['profileId'] != p.id) {
          throw ApiException(
            409,
            'The role slot belongs to a different profile. '
            'Please review the slot before rejecting this profile.',
          );
        }

        transaction.update(profileRef, {
          'status': approve ? 'active' : 'rejected',
          'reviewedBy': _me.id,
          'reviewedAt': FieldValue.serverTimestamp(),
        });

        if (approve && (p.role == 'doctor' || p.role == 'pt')) {
          transaction.set(
            _db.collection('doctors').doc(p.id),
            _doctorCard(
              p.id,
              p.clinicId,
              p.name,
              _providerType(p),
              p.professions,
            ),
          );
        }

        // Release the slot only when the profile is rejected.
        if (!approve &&
            slotRef != null &&
            slotSnapshot != null &&
            slotSnapshot.exists) {
          transaction.delete(slotRef);
        }
      });

      await AuditLog.record(
        action: approve ? 'profile.approved' : 'profile.rejected',
        clinicId: p.clinicId,
        targetType: 'profile',
        targetId: p.id,
        targetName: p.name,
        details: p.role,
      );
    },
  );

  /// Admin: activate or deactivate a profile.
  Future<void> setActive(StaffProfile p, bool active) => _guard(() async {
    _requireAdmin();
    final batch = _db.batch();
    batch.update(_db.collection('staffProfiles').doc(p.id), {
      'status': active ? 'active' : 'inactive',
      if (p.role == 'pt') 'professionalType': 'Physical Therapist',
    });
    // A doctor is only bookable by patients while active.
    if (p.role == 'doctor' || p.role == 'pt') {
      batch.set(_db.collection('doctors').doc(p.id), {
        ..._doctorCard(
          p.id,
          p.clinicId,
          p.name,
          _providerType(p),
          p.professions,
        ),
        'active': active,
      }, SetOptions(merge: true));
    }
    if (p.role == 'pt') {
      batch.update(_db.collection('staffProfiles').doc(p.id), {
        'professionalType': 'Physical Therapist',
      });
    }
    AuditLog.addTo(
      batch,
      action: active ? 'profile.activated' : 'profile.deactivated',
      targetType: 'profile',
      targetId: p.id,
      targetName: p.name,
      details: p.role,
    );
    await batch.commit();
  });

  /// A signed-in doctor, physical therapist, or receptionist changes
  /// the password of their own active staff profile.
  ///
  /// The profile-session token is sent to the backend. The backend must
  /// verify the signed session, check the current password, and update the
  /// password hash/salt using privileged Firestore access.
  Future<void> changeOwnPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final me = _me;
    const allowedRoles = {'doctor', 'pt', 'receptionist'};

    if (!allowedRoles.contains(me.role)) {
      throw ApiException(
        403,
        'Only doctors, physical therapists, and receptionists can change their own password.',
      );
    }

    final profile = _auth.activeProfile;
    final token = _auth.profileSessionToken;

    if (profile == null ||
        profile.id != me.profileId ||
        profile.role != me.role ||
        !profile.isActive ||
        token == null ||
        token.isEmpty) {
      throw ApiException(
        401,
        'Your staff profile session could not be verified. Please sign in again.',
      );
    }

    if (currentPassword.isEmpty) {
      throw ApiException(400, 'Please enter your current password.');
    }

    if (newPassword.length < ProfileCrypto.minLength ||
        newPassword.length > 64) {
      throw ApiException(
        400,
        'New password must be between ${ProfileCrypto.minLength} and 64 characters.',
      );
    }

    if (currentPassword == newPassword) {
      throw ApiException(
        400,
        'Your new password must be different from your current password.',
      );
    }

    try {
      final response = await http
          .post(
            Uri.parse('${BackendConfig.baseUrl}/api/profile/password/change'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'currentPassword': currentPassword,
              'newPassword': newPassword,
            }),
          )
          .timeout(const Duration(seconds: 20));

      Map<String, dynamic> data = {};
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) data = decoded;
      } catch (_) {
        // Keep the generic message below if the backend did not return JSON.
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = data['error'] is String
            ? data['error'] as String
            : 'Could not change your password. Please try again.';
        throw ApiException(response.statusCode, message);
      }

      if (data['success'] != true) {
        throw ApiException(
          500,
          'The server did not confirm the password change.',
        );
      }
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException(
        0,
        'Unable to reach the password service. Check your connection and try again.',
      );
    }
  }

  /// Admin: set a new password for a profile.
  Future<void> resetPassword(StaffProfile p, String newPassword) =>
      _guard(() async {
        _requireAdmin();
        final salt = ProfileCrypto.newSalt();
        final batch = _db.batch();
        batch.update(_db.collection('staffProfiles').doc(p.id), {
          'passwordSalt': salt,
          'passwordHash': ProfileCrypto.hash(salt, newPassword),
        });
        AuditLog.addTo(
          batch,
          action: 'profile.password_reset',
          targetType: 'profile',
          targetId: p.id,
          targetName: p.name,
          details: p.role,
        );
        await batch.commit();
      });

  /// Photos of the clinic's staff profiles: profile id -> JPEG bytes.
  Future<Map<String, Uint8List>> profilePhotos() => _guard(() async {
    final snap = await _db
        .collection('staffProfilePhotos')
        .where('clinicId', isEqualTo: _me.clinicId)
        .get();
    final out = <String, Uint8List>{};
    for (final d in snap.docs) {
      final data = d.data()['data'];
      if (data is Blob) out[d.id] = data.bytes;
    }
    return out;
  });

  Future<Uint8List?> profilePhoto(String profileId) => _guard(() async {
    final snap = await _db
        .collection('staffProfilePhotos')
        .doc(profileId)
        .get();
    final data = snap.data()?['data'];
    return data is Blob ? data.bytes : null;
  });

  /// A staff member sets the photo of the profile they are using.
  Future<void> saveProfilePhoto(StaffProfile p, Uint8List bytes) =>
      _guard(() async {
        final small = await ImageCompressor.shrink(
          bytes,
          maxSide: 400,
          quality: 70,
          maxBytes: 60 * 1024,
        );
        await _db.collection('staffProfilePhotos').doc(p.id).set({
          'clinicId': p.clinicId,
          'data': Blob(small),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });

  Future<bool> isRoleSlotAvailable({
    required String clinicId,
    required String role,
  }) async {
    final slotRef = _roleSlotRef(clinicId, role);
    final slot = await slotRef.get();

    return !slot.exists;
  }
}
