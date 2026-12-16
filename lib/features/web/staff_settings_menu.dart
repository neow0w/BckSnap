import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../core/theme_controller.dart';
import '../../services/auth_service.dart';
import '../auth/profile_avatar.dart';

enum _SettingsAction { profile, switchProfile, theme, logout }

/// One button for everything personal: My profile, Switch profile and
/// Light / Dark mode. The name sits under the picture (pass [showName]).
class StaffSettingsMenu extends StatelessWidget {
  final String roleLabel;
  final bool showName;
  final double avatarRadius;

  const StaffSettingsMenu({
    super.key,
    required this.roleLabel,
    this.showName = false,
    this.avatarRadius = 16,
  });

  Future<void> _logout(BuildContext context) async {
    await AuthService().logout();
    if (context.mounted) context.go('/login');
  }

  Widget _item(IconData icon, String label, {Widget? trailing}) {
    return Row(
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: 12),
        Expanded(child: Text(label)),
        if (trailing != null) trailing,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = AuthService();
    final name = auth.currentUser?.displayName ?? '';
    final scheme = Theme.of(context).colorScheme;

    return PopupMenuButton<_SettingsAction>(
      tooltip: 'Settings',
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      onSelected: (action) {
        switch (action) {
          case _SettingsAction.profile:
            context.push('/profile');
          case _SettingsAction.switchProfile:
            auth.leaveProfile();
            context.go('/profiles');
          case _SettingsAction.theme:
            ThemeController.instance.toggle(context);
          case _SettingsAction.logout:
            _logout(context);
        }
      },
      itemBuilder: (menuContext) {
        final dark = ThemeController.instance.isDark(menuContext);
        return [
          // Who is logged in (not clickable).
          PopupMenuItem<_SettingsAction>(
            enabled: false,
            child: Row(
              children: [
                const MyAvatar(radius: 20),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name.isEmpty ? 'My account' : name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                      ),
                      Text(
                        roleLabel,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.hint,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const PopupMenuDivider(),
          PopupMenuItem<_SettingsAction>(
            value: _SettingsAction.profile,
            child: _item(Icons.account_circle_outlined, 'My profile'),
          ),
          if (auth.isStaffAccount)
            PopupMenuItem<_SettingsAction>(
              value: _SettingsAction.switchProfile,
              child: _item(Icons.switch_account_outlined, 'Switch profile'),
            ),
          PopupMenuItem<_SettingsAction>(
            value: _SettingsAction.theme,
            child: _item(
              dark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
              dark ? 'Dark mode' : 'Light mode',
              trailing: IgnorePointer(
                child: Switch(value: dark, onChanged: (_) {}),
              ),
            ),
          ),
          const PopupMenuDivider(),
          PopupMenuItem<_SettingsAction>(
            value: _SettingsAction.logout,
            child: _item(
              Icons.logout,
              'Log out',
            ),
          ),
        ];
      },
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MyAvatar(radius: avatarRadius),
            if (showName && name.isNotEmpty) ...[
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 160),
                child: Text(
                  name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
