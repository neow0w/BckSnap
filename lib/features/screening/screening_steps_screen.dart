import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../services/screening_draft.dart';
import 'back_levels.dart';
import 'step_illustration.dart';

class _Step {
  final String title;
  final String text;
  final StepVisual kind;
  const _Step({required this.title, required this.text, required this.kind});
}

/// Steps 1 and 2. Steps 3+ (one per back level) are shown on the
/// measurement screen, before each reading.
const _steps = <_Step>[
  _Step(
    kind: StepVisual.bend,
    title: "Adam's Forward Bend Test",
    text:
        'Stand with your feet together and your knees straight. Bend '
        'forward at the waist until your back is flat (horizontal) and let '
        'your arms hang loosely. Stay bent for the whole test. A helper can '
        'place the phone for you.',
  ),
  _Step(
    kind: StepVisual.zero,
    title: 'Place the phone on a flat surface to set 0',
    text:
        'Put the phone flat on a level table, screen up, with the long '
        'edge pointing left to right. Keep it still. The zero is set '
        'automatically after about 1.5 seconds.',
  ),
];

/// Illustrated walkthrough before the test, in landscape.
class ScreeningStepsScreen extends StatefulWidget {
  final String method; // 'pose' or 'scoliometer'
  const ScreeningStepsScreen({super.key, required this.method});

  @override
  State<ScreeningStepsScreen> createState() => _ScreeningStepsScreenState();
}

class _ScreeningStepsScreenState extends State<ScreeningStepsScreen> {
  final _pages = PageController();
  int _index = 0;
  bool _forward = false; // going on to the measurement screen (also landscape)

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  @override
  void dispose() {
    _pages.dispose();
    // Keep landscape when moving on to the measurement screen.
    if (!_forward) {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
    super.dispose();
  }

  void _finish() {
    _forward = true;
    context.go('/screening/test');
  }

  void _back() => context.go(
    ScreeningDraft.fromSaved ? '/home' : '/screening/questionnaire',
  );

  void _prevPage() => _pages.previousPage(
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeOut,
  );

  void _next() {
    if (_index >= _steps.length - 1) {
      _finish();
    } else {
      _pages.nextPage(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 48,
        title: const Text('Scoliometer'),
        leading: BackButton(onPressed: _back),
      ),
      body: SafeArea(
        child: PageView.builder(
          controller: _pages,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _steps.length,
          onPageChanged: (i) => setState(() => _index = i),
          itemBuilder: (context, i) => _page(_steps[i], i),
        ),
      ),
    );
  }

  Widget _page(_Step s, int i) {
    // Steps 1-2 here, plus one step for every back level on the next screen.
    final total = _steps.length + BackLevels.all.length;
    final last = i == _steps.length - 1;
    return Row(
      children: [
        Expanded(
          flex: 5,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Center(child: StepIllustration(kind: s.kind)),
          ),
        ),
        const VerticalDivider(width: 1),

        Expanded(
          flex: 6,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                // Only the text scrolls on small screens.
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'STEP ${i + 1} OF $total',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: AppColors.hint,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            s.title,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            s.text,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 14),
                          LinearProgressIndicator(
                            value: (i + 1) / total,
                            minHeight: 6,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Always visible: buttons are outside the scroll area.
                Row(
                  children: [
                    if (i > 0) ...[
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _prevPage,
                          child: const Text('BACK'),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: FilledButton(
                        onPressed: _next,
                        child: Text(last ? 'START' : 'NEXT'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
