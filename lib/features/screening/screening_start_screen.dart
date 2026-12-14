import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../services/screening_draft.dart';
import '../../services/screening_service.dart';
import 'questionnaire_data.dart';

/// Entry point of every screening. Reuses the information the account owner
/// already filled in; only asks for it the first time.
class ScreeningStartScreen extends StatefulWidget {
  const ScreeningStartScreen({super.key});

  @override
  State<ScreeningStartScreen> createState() => _ScreeningStartScreenState();
}

class _ScreeningStartScreenState extends State<ScreeningStartScreen> {
  @override
  void initState() {
    super.initState();
    ScreeningDraft.clear(); // every screening starts from a clean draft
    _load();
  }

  Future<void> _load() async {
    try {
      // Newest first, and only the account owner's own screenings.
      final list = await ScreeningService().myScreenings();
      for (final s in list) {
        final q = s.details?['questionnaire'];
        if (q is Map && q.isNotEmpty) {
          final saved = Map<String, dynamic>.from(q);
          // Age and BMI must follow today's date, not the old screening.
          final age = QuestionnaireData.ageFrom(saved['birthday'] as String?);
          if (age != null) saved['age'] = age;
          final bmi = QuestionnaireData.bmiFrom(
            saved['height'],
            saved['weight'],
          );
          if (bmi != null) saved['bmi'] = bmi;
          ScreeningDraft.questionnaire = saved;
          ScreeningDraft.fromSaved = true;
          break;
        }
      }
    } catch (_) {
      // Could not load: fall back to asking the questions.
    }
    if (!mounted) return;
    context.go(
      ScreeningDraft.questionnaire == null
          ? '/screening/questionnaire'
          : '/screening/steps/scoliometer',
    );
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator(color: AppColors.primary)),
    );
  }
}
