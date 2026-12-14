import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_toast.dart';
import '../../core/theme.dart';
import '../../services/staff_notification_service.dart';

class StaffNotificationBell extends StatefulWidget {
  const StaffNotificationBell({super.key});

  @override
  State<StaffNotificationBell> createState() => _StaffNotificationBellState();
}

class _StaffNotificationBellState extends State<StaffNotificationBell> {
  static const _refreshEvery = Duration(seconds: 30);

  final StaffNotificationService _service = StaffNotificationService();

  List<StaffNotification> _notifications = [];
  bool _loading = true;
  bool _fetching = false;
  String? _error;

  // Used to pop up only notifications that arrived after the first load.
  final Set<String> _seenIds = {};
  bool _hasBaseline = false;

  Timer? _timer;
  StateSetter? _dialogSetState;

  int get _unreadCount => _notifications.where((n) => !n.read).length;

  @override
  void initState() {
    super.initState();
    _loadNotifications();
    // There is no reload button, so the list refreshes by itself.
    _timer = Timer.periodic(
      _refreshEvery,
      (_) => _loadNotifications(silent: true),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _loadNotifications({bool silent = false}) async {
    if (_fetching) return;
    _fetching = true;

    try {
      final items = await _service.getNotifications();

      if (!mounted) return;

      if (_hasBaseline) {
        final fresh = items
            .where((n) => !n.read && !_seenIds.contains(n.id))
            .toList();
        if (fresh.length == 1) {
          AppToast.info(fresh.first.title, fresh.first.message);
        } else if (fresh.length > 1) {
          AppToast.info(
            '${fresh.length} new notifications',
            'Open the bell to read them.',
          );
        }
      }
      _seenIds.addAll(items.map((n) => n.id));
      _hasBaseline = true;

      setState(() {
        _notifications = items;
        _loading = false;
        _error = null;
      });
      _dialogSetState?.call(() {});
    } catch (e) {
      if (!mounted) return;

      // A failed background refresh keeps what is already on screen.
      if (silent) return;

      setState(() {
        _loading = false;
        _error = e.toString();
      });
      _dialogSetState?.call(() {});
    } finally {
      _fetching = false;
    }
  }

  Future<void> _openNotifications() async {
    await _loadNotifications();

    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            _dialogSetState = setDialogState;
            final theme = Theme.of(context);
            final dark = theme.brightness == Brightness.dark;

            return AlertDialog(
              title: const Text('Notifications'),
              content: SizedBox(
                width: 420,
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                    ? Text(_error!)
                    : _notifications.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text('You have no notifications yet.'),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: _notifications.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final item = _notifications[index];

                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: item.read
                                  ? (dark
                                        ? AppColors.darkTonal
                                        : Colors.grey.shade200)
                                  : theme.colorScheme.primaryContainer,
                              child: Icon(
                                Icons.event_note_outlined,
                                color: item.read
                                    ? AppColors.hint
                                    : theme.colorScheme.primary,
                              ),
                            ),
                            title: Text(
                              item.title,
                              style: TextStyle(
                                fontWeight: item.read
                                    ? FontWeight.normal
                                    : FontWeight.bold,
                              ),
                            ),
                            subtitle: Text(item.message),
                            trailing: item.read
                                ? null
                                : Icon(
                                    Icons.circle,
                                    size: 9,
                                    color: theme.colorScheme.primary,
                                  ),
                            onTap: () async {
                              if (item.read) return;
                              try {
                                await _service.markAsRead(item.id);
                                await _loadNotifications();
                              } catch (e) {
                                AppToast.error(
                                  'Could not update the notification',
                                  e.toString(),
                                );
                              }
                            },
                          );
                        },
                      ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Close'),
                ),
              ],
            );
          },
        );
      },
    );

    _dialogSetState = null;
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Notifications',
      onPressed: _openNotifications,
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          const Icon(Icons.notifications_outlined),
          if (_unreadCount > 0)
            Positioned(
              right: -6,
              top: -6,
              child: Container(
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
                decoration: const BoxDecoration(
                  color: Colors.red,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  _unreadCount > 99 ? '99+' : '$_unreadCount',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
