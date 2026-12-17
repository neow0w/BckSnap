import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/patient_profile.dart';

class PatientProfileService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  CollectionReference<Map<String, dynamic>> get _profiles {
    final user = _auth.currentUser;

    if (user == null) {
      throw Exception('Please log in again.');
    }

    return _db.collection('users').doc(user.uid).collection('patientProfiles');
  }

  Future<List<PatientProfile>> getProfiles() async {
    final snapshot = await _profiles.orderBy('createdAt').get();

    return snapshot.docs
        .map((doc) => PatientProfile.fromMap(doc.id, doc.data()))
        .toList();
  }

  Future<String> addProfile({
    required String name,
    DateTime? dateOfBirth,
    String? phone,
    String? address,
    required bool sameAddressAsAccount,
  }) async {
    final cleanName = name.trim();

    if (cleanName.isEmpty) {
      throw Exception("Please enter the patient's name.");
    }

    final user = _auth.currentUser;

    if (user == null) {
      throw Exception('Please log in again.');
    }

    String? finalAddress = address?.trim();

    if (sameAddressAsAccount) {
      final accountDoc = await _db.collection('users').doc(user.uid).get();

      final accountData = accountDoc.data();

      finalAddress = accountData?['address'] as String?;
    }

    final doc = _profiles.doc();

    await doc.set({
      'name': cleanName,
      'dateOfBirth': dateOfBirth?.toIso8601String().split('T').first,
      'phone': phone?.trim(),
      'address': finalAddress,
      'sameAddressAsAccount': sameAddressAsAccount,
      'createdAt': FieldValue.serverTimestamp(),
    });

    return doc.id;
  }

  Future<void> updateProfile(PatientProfile profile) async {
    await _profiles.doc(profile.id).update(profile.toMap());
  }

  Future<void> deleteProfile(String profileId) async {
    await _profiles.doc(profileId).delete();
  }
}
