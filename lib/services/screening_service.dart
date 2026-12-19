import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../core/image_compress.dart';
import '../features/screening/progress_summary.dart';
import '../models/screening.dart';
import 'api_client.dart';
import 'auth_service.dart';
import 'audit_log.dart';

class ScreeningService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Same limit as ResultRules.referAtr.
  static const double _referAtr = 7.0;

  Future<String?> saveScreening({
    required double angle,
    Uint8List? photoBytes,
    String? photoName,
    Map<String, dynamic>? details,
    bool forSelf = true,
    Map<String, dynamic>? subject,
  }) async {
    final me = AuthService().currentUser;
    if (me == null) throw ApiException(401, 'Please log in again.');

    try {
      final small = photoBytes == null
          ? null
          : await ImageCompressor.shrink(
              photoBytes,
              maxSide: 720,
              quality: 60,
              maxBytes: 120 * 1024,
            );

      final patientProfileId = AuthService().activePatientProfile?.id;

      final ref = _db.collection('screenings').doc();
      final batch = _db.batch();

      batch.set(ref, {
        'userId': me.id,
        'patientProfileId': patientProfileId,
        'patientName': me.displayName,
        'angle': angle,
        'hasScoliosis': angle >= _referAtr,
        'hasPhoto': small != null,
        'details': details,
        'forSelf': true,
        'subject': null,
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (small != null) {
        batch.set(_db.collection('screeningPhotos').doc(ref.id), {
          'userId': me.id,
          'data': Blob(small),
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      await batch.commit();
      return ref.id;
    } on FirebaseException catch (e) {
      throw apiErrorFrom(e);
    }
  }

  /// The logged-in user's screenings, newest first.
  Future<List<Screening>> myScreenings() async {
    final me = AuthService().currentUser;
    if (me == null) return [];
    try {
      final snap = await _db
          .collection('screenings')
          .where('userId', isEqualTo: me.id)
          .get();
      final patientProfileId = AuthService().activePatientProfile?.id;

      final list = [
        for (final d in snap.docs)
          if (d.data()['patientProfileId'] == patientProfileId)
            Screening.fromMap(d.id, d.data()),
      ].where((s) => s.forSelf).toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    } on FirebaseException catch (e) {
      throw apiErrorFrom(e);
    }
  }

  /// Leaves a notification for every person on this account whose screening
  /// is due (3 months) or required (6 months). Each is sent only once.
  Future<void> sendReminders() async {
    final me = AuthService().accountUser;
    if (me == null) return;
    try {
      final screenings = await screeningsOf(me.id);
      // Newest first, so the first one seen is each person's latest.
      final byPerson = <String?, List<Screening>>{};
      for (final s in screenings.where((s) => s.forSelf)) {
        byPerson.putIfAbsent(s.patientProfileId, () => []).add(s);
      }
      final existing = await _db
          .collection('notifications')
          .where('userId', isEqualTo: me.id)
          .get();
      final sent = {for (final d in existing.docs) d.id};

      for (final list in byPerson.values) {
        final status = ProgressSummary(list);
        final s = list.first; // this person's latest screening
        if (!status.isDue) continue;
        final required = status.isRequired;
        final id = '${required ? 'required' : 'due'}_${s.id}';
        if (sent.contains(id)) continue;
        final who = s.patientProfileId == null
            ? 'you'
            : s.patientName ?? 'your family member';
        await _db.collection('notifications').doc(id).set({
          'userId': me.id,
          'screeningId': s.id,
          'appointmentId': '',
          'eventType': 'screening_due',
          'title': required
              ? 'Screening required for $who'
              : 'Time for a check-up for $who',
          'message': required
              ? 'It has been 6 months since the last screening. A new one is '
                    'required before booking.'
              : 'It has been 3 months since the last screening. Please screen '
                    'again.',
          'read': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    } on FirebaseException {
      // Reminders must never block the screen that asked for them.
    } on ApiException {
      // Same as above.
    }
  }

  /// Staff: one patient's screenings, newest first.
  Future<List<Screening>> screeningsOf(String userId) async {
    final viewer = AuthService().currentUser;
    if (viewer != null && viewer.role != 'user' && viewer.id != userId) {
      AuditLog.record(
        action: 'screening.viewed',
        targetType: 'user',
        targetId: userId,
      );
    }
    try {
      final snap = await _db
          .collection('screenings')
          .where('userId', isEqualTo: userId)
          .get();
      final list = [
        for (final d in snap.docs) Screening.fromMap(d.id, d.data()),
      ];
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    } on FirebaseException catch (e) {
      throw apiErrorFrom(e);
    }
  }

  /// Staff: the compressed back photo of one screening (null if none).
  Future<Uint8List?> photoOf(String screeningId) async {
    final viewer = AuthService().currentUser;
    if (viewer != null && viewer.role != 'user') {
      AuditLog.record(
        action: 'screening.photo_viewed',
        targetType: 'screening',
        targetId: screeningId,
      );
    }
    try {
      final snap = await _db
          .collection('screeningPhotos')
          .doc(screeningId)
          .get();
      final data = snap.data()?['data'];
      return data is Blob ? data.bytes : null;
    } on FirebaseException catch (e) {
      throw apiErrorFrom(e);
    }
  }

  /// Saves edited questionnaire answers onto one of the user's own screenings.
  Future<void> updateQuestionnaire(
    String screeningId,
    Map<String, dynamic> answers,
  ) async {
    final me = AuthService().currentUser;
    if (me == null) throw ApiException(401, 'Please log in again.');
    try {
      await _db.collection('screenings').doc(screeningId).update({
        'details.questionnaire': answers,
      });
    } on FirebaseException catch (e) {
      throw apiErrorFrom(e);
    }
  }
}
