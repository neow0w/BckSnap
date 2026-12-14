import 'dart:async';

import 'package:flutter/material.dart';

import 'theme.dart';

enum ToastType { success, error, warning, info }

class _ToastData {
  final int id;
  final ToastType type;
  final String title;
  final String? message;
  final Duration duration;

  const _ToastData({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    required this.duration,
  });
}

/// Pop-up notices in the lower-right corner of the screen.
///
/// Works from anywhere (no BuildContext needed):
///   AppToast.success('Appointment completed', 'Juan Dela Cruz');
///   AppToast.error('Could not save', 'Please try again.');
class AppToast {
  AppToast._();

  static final ValueNotifier<List<_ToastData>> _items =
      ValueNotifier<List<_ToastData>>(const []);
  static int _nextId = 0;
  static const int _maxVisible = 4;

  static void success(String title, [String? message]) =>
      _show(ToastType.success, title, message);

  static void info(String title, [String? message]) =>
      _show(ToastType.info, title, message);

  static void warning(String title, [String? message]) =>
      _show(ToastType.warning, title, message);

  static void error(String title, [String? message]) =>
      _show(ToastType.error, title, message, const Duration(seconds: 7));

  static void _show(
    ToastType type,
    String title,
    String? message, [
    Duration duration = const Duration(seconds: 5),
  ]) {
    final list = [
      ..._items.value,
      _ToastData(
        id: _nextId++,
        type: type,
        title: title,
        message: message,
        duration: duration,
      ),
    ];
    // Never stack more than a few; the oldest one goes first.
    if (list.length > _maxVisible) {
      list.removeRange(0, list.length - _maxVisible);
    }
    _items.value = list;
  }

  static void _dismiss(int id) {
    _items.value = _items.value.where((t) => t.id != id).toList();
  }
}

/// Put this once above the app (see main.dart). It draws the pop-ups on top
/// of every screen and dialog.
class ToastHost extends StatelessWidget {
  final Widget child;
  const ToastHost({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 480;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return Stack(
      children: [
        child,
        Positioned(
          right: 16,
          bottom: 16 + bottomInset,
          left: narrow ? 16 : null,
          width: narrow ? null : 380,
          child: ValueListenableBuilder<List<_ToastData>>(
            valueListenable: AppToast._items,
            builder: (context, items, _) {
              if (items.isEmpty) return const SizedBox.shrink();
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final t in items)
                    _ToastCard(key: ValueKey(t.id), data: t),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ToastCard extends StatefulWidget {
  final _ToastData data;
  const _ToastCard({super.key, required this.data});

  @override
  State<_ToastCard> createState() => _ToastCardState();
}

class _ToastCardState extends State<_ToastCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  Timer? _timer;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _anim.forward();
    _timer = Timer(widget.data.duration, _close);
  }

  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    _timer?.cancel();
    if (mounted) await _anim.reverse();
    AppToast._dismiss(widget.data.id);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;

    final (IconData icon, Color color) = switch (d.type) {
      ToastType.success => (Icons.check_circle, AppColors.normal),
      ToastType.error => (Icons.error, AppColors.high),
      ToastType.warning => (Icons.warning_amber_rounded, AppColors.mild),
      ToastType.info => (
        Icons.info,
        dark ? AppColors.primaryLight : AppColors.primary,
      ),
    };

    final bodyColor = theme.colorScheme.onSurface;

    return FadeTransition(
      opacity: _anim,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.25, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic)),
        child: MouseRegion(
          // Hovering keeps the pop-up open so it can be read.
          onEnter: (_) => _timer?.cancel(),
          onExit: (_) {
            if (!_closing) _timer = Timer(const Duration(seconds: 2), _close);
          },
          child: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Semantics(
              liveRegion: true,
              child: Material(
                color: dark ? AppColors.darkSurface : Colors.white,
                elevation: 8,
                shadowColor: Colors.black54,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: Container(
                  decoration: BoxDecoration(
                    border: Border(left: BorderSide(color: color, width: 5)),
                  ),
                  padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, color: color, size: 22),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              d.title,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                                color: bodyColor,
                              ),
                            ),
                            if (d.message != null && d.message!.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                d.message!,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: bodyColor.withValues(alpha: 0.75),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      InkResponse(
                        onTap: _close,
                        radius: 16,
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(
                            Icons.close,
                            size: 18,
                            color: AppColors.hint,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
