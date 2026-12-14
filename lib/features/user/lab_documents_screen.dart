import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/format.dart';
import '../../models/lab_document.dart';
import '../../services/api_client.dart';
import '../../services/lab_document_service.dart';

IconData _iconFor(String type) => switch (type) {
  'xray' => Icons.medical_information_outlined,
  'recommendation' => Icons.description_outlined,
  'lab' => Icons.science_outlined,
  _ => Icons.folder_outlined,
};

class LabDocumentsScreen extends StatefulWidget {
  const LabDocumentsScreen({super.key});

  @override
  State<LabDocumentsScreen> createState() => _LabDocumentsScreenState();
}

class _LabDocumentsScreenState extends State<LabDocumentsScreen> {
  final _service = LabDocumentService();
  final _picker = ImagePicker();
  List<LabDocument> _docs = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _service.mine();
      if (mounted) setState(() => _docs = list);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load your documents.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _add() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Upload from gallery or files'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 2400,
        maxHeight: 2400,
        imageQuality: 90,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      final saved = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        builder: (_) => _AddSheet(bytes: bytes, service: _service),
      );
      if (saved == true) _load();
    } catch (_) {
      _snack('Could not open the camera or gallery.');
    }
  }

  Future<void> _open(LabDocument d) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _ViewerScreen(doc: d, service: _service),
      ),
    );
    if (changed == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My Lab Documents')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add_a_photo_outlined),
        label: const Text('ADD'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: _body(),
          ),
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading && _docs.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          if (_error != null && _docs.isEmpty) ...[
            const SizedBox(height: 60),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(
              'Pull down to try again.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ] else if (_docs.isEmpty) ...[
            const SizedBox(height: 60),
            Icon(
              Icons.folder_open_outlined,
              size: 80,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 16),
            const Text(
              'No documents yet',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              'Add a photo of your X-ray, laboratory result or your '
              "doctor's recommendation. Only you can see them.",
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ] else
            for (final d in _docs) _tile(d),
        ],
      ),
    );
  }

  Widget _tile(LabDocument d) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.all(10),
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: 56,
            height: 56,
            child: d.thumb != null
                ? Image.memory(
                    d.thumb!,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                  )
                : Icon(_iconFor(d.type)),
          ),
        ),
        title: Text(
          d.typeLabel,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          d.note.isEmpty
              ? formatDate(d.createdAt)
              : '${formatDate(d.createdAt)}\n${d.note}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _open(d),
      ),
    );
  }
}

/// Dropdown for the document type.
class _TypeField extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const _TypeField({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      decoration: const InputDecoration(labelText: 'Document type'),
      items: [
        for (final e in LabDocument.types.entries)
          DropdownMenuItem(value: e.key, child: Text(e.value)),
      ],
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    );
  }
}

/// Preview + type + note, then compress and save.
class _AddSheet extends StatefulWidget {
  final Uint8List bytes;
  final LabDocumentService service;
  const _AddSheet({required this.bytes, required this.service});

  @override
  State<_AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends State<_AddSheet> {
  final _note = TextEditingController();
  String _type = 'xray';
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.service.add(
        bytes: widget.bytes,
        type: _type,
        note: _note.text,
      );
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not save the document. Try again.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Add document', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(
                widget.bytes,
                height: 180,
                fit: BoxFit.cover,
                cacheHeight: 360,
              ),
            ),
            const SizedBox(height: 16),
            _TypeField(
              value: _type,
              onChanged: (v) => setState(() => _type = v),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              maxLength: 500,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                hintText: 'e.g. Dr. Reyes, taken November 2026',
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!, style: const TextStyle(color: Colors.red)),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving
                        ? null
                        : () => Navigator.pop(context, false),
                    child: const Text('CANCEL'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('SAVE'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Full-size image with zoom, plus edit and delete.
class _ViewerScreen extends StatefulWidget {
  final LabDocument doc;
  final LabDocumentService service;
  const _ViewerScreen({required this.doc, required this.service});

  @override
  State<_ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends State<_ViewerScreen> {
  late LabDocument _doc = widget.doc;
  late final Future<Uint8List?> _file = widget.service.fileOf(widget.doc.id);
  bool _changed = false;

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _edit() async {
    final result = await showDialog<({String type, String note})>(
      context: context,
      builder: (_) => _EditDialog(type: _doc.type, note: _doc.note),
    );
    if (result == null) return;
    try {
      await widget.service.update(
        _doc.id,
        type: result.type,
        note: result.note,
      );
      if (!mounted) return;
      setState(() {
        _doc = LabDocument(
          id: _doc.id,
          type: result.type,
          note: result.note,
          createdAt: _doc.createdAt,
          thumb: _doc.thumb,
        );
        _changed = true;
      });
    } on ApiException catch (e) {
      _snack(e.message);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this document?'),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCEL'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('DELETE'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.service.delete(_doc.id);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      _snack(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_doc.typeLabel),
          actions: [
            IconButton(
              tooltip: 'Edit',
              onPressed: _edit,
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              tooltip: 'Delete',
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: FutureBuilder<Uint8List?>(
                  future: _file,
                  builder: (context, snap) {
                    if (snap.connectionState != ConnectionState.done) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final bytes = snap.data;
                    if (bytes == null) {
                      return const Center(
                        child: Text('Could not load the image.'),
                      );
                    }
                    return InteractiveViewer(
                      maxScale: 6,
                      child: Center(child: Image.memory(bytes)),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        formatDate(_doc.createdAt),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (_doc.note.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(_doc.note),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditDialog extends StatefulWidget {
  final String type;
  final String note;
  const _EditDialog({required this.type, required this.note});

  @override
  State<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends State<_EditDialog> {
  late String _type = widget.type;
  late final _note = TextEditingController(text: widget.note);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit document'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _TypeField(
              value: _type,
              onChanged: (v) => setState(() => _type = v),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              maxLength: 500,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Note (optional)'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('CANCEL'),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.pop(context, (type: _type, note: _note.text.trim())),
          child: const Text('SAVE'),
        ),
      ],
    );
  }
}
