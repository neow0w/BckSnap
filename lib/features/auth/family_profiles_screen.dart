import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/validators.dart';
import '../../models/patient_profile.dart';
import '../../services/auth_service.dart';

/// Profile tab > Family profiles: where a parent adds and edits the people
/// they book and screen for.
class FamilyProfilesScreen extends StatefulWidget {
  const FamilyProfilesScreen({super.key});

  @override
  State<FamilyProfilesScreen> createState() => _FamilyProfilesScreenState();
}

class _FamilyProfilesScreenState extends State<FamilyProfilesScreen> {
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
      final profiles = await AuthService().loadPatientProfiles();
      if (mounted) setState(() => _profiles = profiles);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _openForm([PatientProfile? profile]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _ProfileForm(profile: profile),
    );
    if (saved != true || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(profile == null ? 'Profile added.' : 'Profile updated.'),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final profiles = _profiles;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Family profiles'),
        leading: BackButton(
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/profile'),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_failed)
                  TextButton.icon(
                    onPressed: _load,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Could not load profiles. Try again'),
                  )
                else if (profiles == null)
                  const Center(child: CircularProgressIndicator())
                else if (profiles.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'No family profiles yet. Add one to book appointments '
                      'and screen for them.',
                      textAlign: TextAlign.center,
                    ),
                  )
                else
                  for (final p in profiles)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.person_outline),
                        title: Text(p.name),
                        subtitle: p.dateOfBirth == null
                            ? null
                            : Text('Born ${formatDate(p.dateOfBirth!)}'),
                        trailing: const Icon(Icons.edit_outlined),
                        onTap: () => _openForm(p),
                      ),
                    ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _openForm,
                  icon: const Icon(Icons.person_add_alt_1),
                  label: const Text('Add profile'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Add (profile == null) or edit one family profile.
class _ProfileForm extends StatefulWidget {
  final PatientProfile? profile;
  const _ProfileForm({this.profile});

  @override
  State<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<_ProfileForm> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.profile?.name);
  late final _phone = TextEditingController(text: widget.profile?.phone);
  late final _address = TextEditingController(text: widget.profile?.address);
  late DateTime? _dob = widget.profile?.dateOfBirth;
  late bool _sameAddress = widget.profile?.sameAddressAsAccount ?? true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _dob ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (date != null && mounted) setState(() => _dob = date);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final auth = AuthService();
    final phone = Validators.normalizePhone(_phone.text.trim());
    final old = widget.profile;
    try {
      if (old == null) {
        await auth.addPatientProfile(
          name: _name.text,
          phone: phone.isEmpty ? null : phone,
          dateOfBirth: _dob,
          address: _sameAddress ? null : _address.text,
          sameAddressAsAccount: _sameAddress,
        );
      } else {
        await auth.updatePatientProfile(
          PatientProfile(
            id: old.id,
            name: _name.text.trim(),
            phone: phone.isEmpty ? null : phone,
            dateOfBirth: _dob,
            address: _sameAddress
                ? auth.accountUser?.address
                : _address.text.trim(),
            sameAddressAsAccount: _sameAddress,
          ),
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not save the profile. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.profile == null ? 'Add profile' : 'Edit profile'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Patient name'),
                validator: (v) => (v ?? '').trim().isEmpty
                    ? 'Please enter the patient name.'
                    : null,
              ),
              TextFormField(
                controller: _phone,
                decoration: const InputDecoration(
                  labelText: 'Phone number (optional)',
                ),
                keyboardType: TextInputType.phone,
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  _dob == null
                      ? 'Date of birth'
                      : 'Date of birth: ${formatDate(_dob!)}',
                ),
                trailing: const Icon(Icons.calendar_today),
                onTap: _pickDate,
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Same address as mine'),
                value: _sameAddress,
                onChanged: (v) => setState(() => _sameAddress = v ?? false),
              ),
              if (!_sameAddress)
                TextFormField(
                  controller: _address,
                  decoration: const InputDecoration(labelText: 'Address'),
                  maxLines: 2,
                ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
