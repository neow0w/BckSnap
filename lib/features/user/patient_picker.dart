import 'package:flutter/material.dart';

import '../../models/patient_profile.dart';
import '../../services/auth_service.dart';

/// Chooses who the app is acting for: the account holder or a family profile.
/// Used on the dashboard, when booking and before a screening. Profiles are
/// added in the Profile tab.
class PatientPicker extends StatefulWidget {
  final String label;
  final bool enabled;
  final VoidCallback? onChanged;

  const PatientPicker({
    super.key,
    required this.label,
    this.enabled = true,
    this.onChanged,
  });

  @override
  State<PatientPicker> createState() => _PatientPickerState();
}

class _PatientPickerState extends State<PatientPicker> {
  final _auth = AuthService();
  List<PatientProfile>? _profiles;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final profiles = await _auth.loadPatientProfiles();
      if (mounted) setState(() => _profiles = profiles);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return TextButton.icon(
        onPressed: _load,
        icon: const Icon(Icons.refresh),
        label: const Text('Could not load family profiles. Try again'),
      );
    }
    final profiles = _profiles;
    if (profiles == null) return const LinearProgressIndicator();

    return ListenableBuilder(
      listenable: _auth,
      builder: (context, _) {
        final active = _auth.activePatientProfile;
        // A profile added after this list was loaded must still be listed.
        final options = [
          ...profiles,
          if (active != null && !profiles.any((p) => p.id == active.id)) active,
        ];
        return DropdownButtonFormField<String>(
          key: ValueKey(active?.id),
          initialValue: active?.id ?? '',
          isExpanded: true,
          decoration: InputDecoration(
            labelText: widget.label,
            border: const OutlineInputBorder(),
          ),
          items: [
            DropdownMenuItem(
              value: '',
              child: Text('${_auth.accountUser?.displayName ?? 'Me'} (Me)'),
            ),
            for (final p in options)
              DropdownMenuItem(value: p.id, child: Text(p.name)),
          ],
          onChanged: !widget.enabled
              ? null
              : (value) {
                  _auth.selectPatientProfile(
                    value == null || value.isEmpty
                        ? null
                        : options.firstWhere((p) => p.id == value),
                  );
                  widget.onChanged?.call();
                },
        );
      },
    );
  }
}
