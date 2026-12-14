import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

/// One uploaded X-ray, doctor's recommendation or lab result.
class LabDocument {
  final String id;
  final String type; // a key of [types]
  final String note;
  final DateTime createdAt;
  final Uint8List? thumb;

  const LabDocument({
    required this.id,
    required this.type,
    required this.note,
    required this.createdAt,
    this.thumb,
  });

  static const types = <String, String>{
    'xray': 'X-ray',
    'recommendation': "Doctor's recommendation",
    'lab': 'Laboratory result',
    'other': 'Other',
  };

  String get typeLabel => types[type] ?? 'Other';

  factory LabDocument.fromMap(String id, Map<String, dynamic> m) {
    final created = m['createdAt'];
    final thumb = m['thumb'];
    return LabDocument(
      id: id,
      type: (m['type'] as String?) ?? 'other',
      note: (m['note'] as String?) ?? '',
      createdAt: created is Timestamp ? created.toDate() : DateTime.now(),
      thumb: thumb is Blob ? thumb.bytes : null,
    );
  }
}
