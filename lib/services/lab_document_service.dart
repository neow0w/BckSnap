import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/image_compress.dart';
import '../models/lab_document.dart';
import 'api_client.dart';
import 'auth_service.dart';

class LabDocumentService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // The full image has to fit in one Firestore document (1 MiB limit).
  static const int maxBytes = 700 * 1024;

  /// The logged-in user's documents, newest first (thumbnails only).
  Future<List<LabDocument>> mine() async {
    final me = AuthService().currentUser;
    if (me == null) return [];
    try {
      final snap = await _db
          .collection('labDocuments')
          .where('userId', isEqualTo: me.id)
          .get();
      final list = [
        for (final d in snap.docs) LabDocument.fromMap(d.id, d.data()),
      ];
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    } on FirebaseException catch (e) {
      throw apiErrorFrom(e);
    }
  }

  /// Compresses and saves one image: a light record with a thumbnail, and
  /// the full image in a second document with the same id.
  Future<void> add({
    required Uint8List bytes,
    required String type,
    String note = '',
  }) async {
    final me = AuthService().currentUser;
    if (me == null) throw ApiException(401, 'Please log in again.');
    try {
      final full = await ImageCompressor.shrink(
        bytes,
        maxSide: 1600,
        quality: 85,
        maxBytes: maxBytes,
      );
      final thumb = await ImageCompressor.shrink(
        bytes,
        maxSide: 240,
        quality: 65,
        maxBytes: 30 * 1024,
      );
      final ref = _db.collection('labDocuments').doc();
      final batch = _db.batch();
      batch.set(ref, {
        'userId': me.id,
        'type': type,
        'note': note.trim(),
        'thumb': Blob(thumb),
        'createdAt': FieldValue.serverTimestamp(),
      });
      batch.set(_db.collection('labDocumentFiles').doc(ref.id), {
        'userId': me.id,
        'data': Blob(full),
        'createdAt': FieldValue.serverTimestamp(),
      });
      await batch.commit();
    } on FormatException {
      throw ApiException(400, 'That file is not a valid image.');
    } on FirebaseException catch (e) {
      throw apiErrorFrom(e);
    }
  }

  /// The full-size image of one document.
  Future<Uint8List?> fileOf(String id) async {
    try {
      final snap = await _db.collection('labDocumentFiles').doc(id).get();
      final data = snap.data()?['data'];
      return data is Blob ? data.bytes : null;
    } on FirebaseException catch (e) {
      throw apiErrorFrom(e);
    }
  }

  Future<void> update(
    String id, {
    required String type,
    required String note,
  }) async {
    try {
      await _db.collection('labDocuments').doc(id).update({
        'type': type,
        'note': note.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      throw apiErrorFrom(e);
    }
  }

  Future<void> delete(String id) async {
    try {
      final batch = _db.batch();
      batch.delete(_db.collection('labDocuments').doc(id));
      batch.delete(_db.collection('labDocumentFiles').doc(id));
      await batch.commit();
    } on FirebaseException catch (e) {
      throw apiErrorFrom(e);
    }
  }
}
