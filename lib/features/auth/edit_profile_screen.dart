import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/format.dart';
import '../../core/validators.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import 'profile_avatar.dart';

/// Edit personal information and the profile picture (all roles).
/// Every detail is an editable bar. Changing the email asks for the password
/// and sends a confirmation link to the new address.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  static const int _maxPhotoBytes = 5 * 1024 * 1024;

  final _formKey = GlobalKey<FormState>();
  final _auth = AuthService();
  final _picker = ImagePicker();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _dobCtrl;
  DateTime? _dob;

  Uint8List? _currentPhoto; // stored on the server
  Uint8List? _pendingPhoto; // picked, not uploaded yet
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final u = _auth.currentUser;
    _nameCtrl = TextEditingController(text: u?.name ?? '');
    _phoneCtrl = TextEditingController(text: u?.phone ?? '');
    _addressCtrl = TextEditingController(text: u?.address ?? '');
    _emailCtrl = TextEditingController(text: u?.email ?? '');
    _dob = u?.dateOfBirth;
    _dobCtrl = TextEditingController(
      text: _dob == null ? '' : formatDate(_dob!),
    );
    _loadPhoto();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _emailCtrl.dispose();
    _dobCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPhoto() async {
    final bytes = await _auth.loadMyPhoto();
    if (mounted) setState(() => _currentPhoto = bytes);
  }

  String? get _phoneValue {
    final p = Validators.normalizePhone(_phoneCtrl.text.trim());
    return p.isEmpty ? null : p;
  }

  String? get _addressValue {
    final a = _addressCtrl.text.trim();
    return a.isEmpty ? null : a;
  }

  String get _emailValue => _emailCtrl.text.trim().toLowerCase();

  bool get _emailChanged {
    final u = _auth.currentUser;
    return _auth.canChangeEmail &&
        _emailValue != (u?.email ?? '').trim().toLowerCase();
  }

  bool get _dobChanged {
    final old = _auth.currentUser?.dateOfBirth;
    if (_dob == null) return false;
    return old == null ||
        old.year != _dob!.year ||
        old.month != _dob!.month ||
        old.day != _dob!.day;
  }

  bool get _dirty {
    final u = _auth.currentUser;
    if (u == null) return false;
    return _pendingPhoto != null ||
        _nameCtrl.text.trim() != (u.name ?? '') ||
        (_phoneValue ?? '') != (u.phone ?? '') ||
        (_addressValue ?? '') != (u.address ?? '') ||
        _emailChanged ||
        _dobChanged;
  }

  void _close(bool changed) {
    if (context.canPop()) {
      context.pop(changed);
    } else {
      context.go('/profile');
    }
  }

  Future<void> _onBack() async {
    if (_saving) return;
    if (!_dirty) {
      _close(false);
      return;
    }
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text('Your changes have not been saved.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) _close(false);
  }

  // ---- date of birth --------------------------------------------------------

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dob ?? DateTime(now.year - 18, now.month, now.day),
      firstDate: DateTime(now.year - 110, 1, 1),
      lastDate: now,
      helpText: 'Date of birth',
    );
    if (picked == null) return;
    setState(() {
      _dob = picked;
      _dobCtrl.text = formatDate(picked);
    });
  }

  String? _validateDob() {
    final d = _dob;
    final old = _auth.currentUser?.dateOfBirth;
    if (d == null) {
      return old == null ? null : 'Please select your date of birth';
    }
    final err = Validators.dateOfBirth(d);
    if (err != null) return err;
    if (old != null) {
      final today = DateTime.now();
      final wasMinor = Validators.ageOn(old, today) < Validators.adultAge;
      final isMinor = Validators.ageOn(d, today) < Validators.adultAge;
      if (wasMinor != isMinor) {
        // The signup consent path (guardian consent for minors) depends on it.
        return 'This date changes the guardian-consent requirement. '
            'Please contact support to change it.';
      }
    }
    return null;
  }

  // ---- profile picture ------------------------------------------------------

  Future<void> _choosePhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            if (!kIsWeb)
              ListTile(
                leading: const Icon(Icons.photo_camera),
                title: const Text('Take a photo'),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source != null) await _pickPhoto(source);
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 800,
        maxHeight: 800,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      if (bytes.length > _maxPhotoBytes) {
        setState(() => _error = 'That photo is too large (max 5 MB).');
        return;
      }
      setState(() {
        _pendingPhoto = bytes;
        _error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not open the photo. Check the camera and photo permissions.',
        );
      }
    }
  }

  // ---- save -----------------------------------------------------------------

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    if (!_dirty) {
      _close(false);
      return;
    }

    final emailChanged = _emailChanged;
    String? password;
    if (emailChanged) {
      password = await showDialog<String>(
        context: context,
        builder: (_) => const _PasswordDialog(),
      );
      if (password == null || !mounted) return; // cancelled
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      // Email first: a wrong password stops everything before anything is saved.
      if (emailChanged) {
        await _auth.requestEmailChange(
          newEmail: _emailValue,
          password: password!,
        );
      }
      final photo = _pendingPhoto;
      if (photo != null) {
        await _auth.uploadPhoto(photo, 'profile.jpg');
        if (!mounted) return;
        setState(() {
          _currentPhoto = photo;
          _pendingPhoto = null;
        });
      }
      await _auth.updateProfile(
        name: _nameCtrl.text.trim(),
        phone: _phoneValue,
        address: _addressValue,
        dateOfBirth: _dobChanged ? _dob : null,
      );
      if (!mounted) return;
      if (emailChanged) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Check your new email'),
            content: Text(
              'We sent a confirmation link to $_emailValue. Your email changes '
              'after you open it, and then you log in again with the new '
              'address. Until then, keep using your current email.',
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK'),
              ),
            ],
          ),
        );
        if (!mounted) return;
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Profile updated.')));
      _close(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Something went wrong. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = _auth.currentUser;
    if (user == null) {
      return const Scaffold(
        body: Center(child: Text('You are not logged in.')),
      );
    }
    final canEmail = _auth.canChangeEmail;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit Profile'),
        leading: BackButton(onPressed: _onBack),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Stack(
                        children: [
                          ProfileAvatar(
                            bytes: _pendingPhoto ?? _currentPhoto,
                            name: _nameCtrl.text,
                            radius: 56,
                          ),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: CircleAvatar(
                              radius: 18,
                              backgroundColor: Theme.of(context)
                                  .colorScheme
                                  .primary,
                              child: IconButton(
                                padding: EdgeInsets.zero,
                                tooltip: 'Change photo',
                                icon: Icon(
                                  Icons.camera_alt,
                                  size: 18,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onPrimary,
                                ),
                                onPressed: _saving ? null : _choosePhoto,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: _saving ? null : _choosePhoto,
                      child: Text(
                        _pendingPhoto != null
                            ? 'Choose a different photo'
                            : 'Change profile picture',
                      ),
                    ),
                    if (_pendingPhoto != null)
                      const Text(
                        'The new picture is saved when you tap Save.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12),
                      ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _nameCtrl,
                      textCapitalization: TextCapitalization.words,
                      inputFormatters: [LengthLimitingTextInputFormatter(60)],
                      decoration: const InputDecoration(
                        labelText: 'Full name',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) => Validators.name(v, label: 'full name'),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _emailCtrl,
                      enabled: canEmail,
                      keyboardType: TextInputType.emailAddress,
                      inputFormatters: [LengthLimitingTextInputFormatter(254)],
                      decoration: InputDecoration(
                        labelText: 'Email',
                        helperText: canEmail
                            ? 'Changing it sends a confirmation link to the '
                                  'new address.'
                            : 'Your email comes from your Google or Facebook '
                                  'sign-in.',
                        border: const OutlineInputBorder(),
                      ),
                      validator: canEmail ? Validators.email : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp(r'[0-9+\-() ]'),
                        ),
                        LengthLimitingTextInputFormatter(25),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Phone (optional)',
                        border: OutlineInputBorder(),
                      ),
                      validator: Validators.phone,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _dobCtrl,
                      readOnly: true,
                      onTap: _saving ? null : _pickDob,
                      decoration: const InputDecoration(
                        labelText: 'Date of birth',
                        helperText: 'Tap to change, e.g. to fix a typo.',
                        border: OutlineInputBorder(),
                        suffixIcon: Icon(Icons.calendar_today_outlined),
                      ),
                      validator: (_) => _validateDob(),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _addressCtrl,
                      minLines: 1,
                      maxLines: 3,
                      inputFormatters: [LengthLimitingTextInputFormatter(200)],
                      decoration: const InputDecoration(
                        labelText: 'Address (optional)',
                        border: OutlineInputBorder(),
                      ),
                      validator: Validators.address,
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.red.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _error!,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Save'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: _saving ? null : _onBack,
                      child: const Text('Cancel'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Asks for the current password before the email is changed.
class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog();

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Confirm your password'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'To change your email, enter your current password. A '
            'confirmation link will be sent to the new address.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ctrl,
            obscureText: true,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Password',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (v) => Navigator.pop(context, v),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _ctrl.text),
          child: const Text('Continue'),
        ),
      ],
    );
  }
}
