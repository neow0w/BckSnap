import '../../models/screening.dart';
import 'screening_result.dart';

/// Settings for repeat screenings. Confirm the numbers with your adviser.
class ProgressRules {
  // A new screening is suggested this many months after the last one.
  static const int intervalMonths = 3;

  // After this many months without one, a screening is required.
  static const int requiredMonths = 6;

  /// Same day [months] later (31 Aug + 6 months = the last day of February).
  static DateTime addMonths(DateTime d, int months) {
    final lastDay = DateTime(d.year, d.month + months + 1, 0).day;
    return DateTime(
      d.year,
      d.month + months,
      d.day > lastDay ? lastDay : d.day,
      d.hour,
      d.minute,
    );
  }

  // A change in the highest ATR smaller than this counts as "about the
  // same" (scoliometer readings vary a little from one measurement to the next).
  static const double meaningfulChange = 2.0;
}

enum Trend { first, improved, worse, same }

class ProgressSummary {
  final List<Screening> entries; // newest first
  const ProgressSummary(this.entries);

  bool get isEmpty => entries.isEmpty;
  Screening? get latest => entries.isEmpty ? null : entries.first;
  Screening? get previous => entries.length < 2 ? null : entries[1];

  /// Latest minus previous highest ATR (negative = lower = better).
  double? get change {
    final a = latest;
    final b = previous;
    return (a == null || b == null) ? null : a.angle - b.angle;
  }

  Trend get trend {
    final c = change;
    if (c == null) return Trend.first;
    if (c <= -ProgressRules.meaningfulChange) return Trend.improved;
    if (c >= ProgressRules.meaningfulChange) return Trend.worse;
    return Trend.same;
  }

  DateTime? get nextDue => latest == null
      ? null
      : ProgressRules.addMonths(
          latest!.createdAt,
          ProgressRules.intervalMonths,
        );

  /// Fixed checkpoints: 6, 12, 18... months after the FIRST screening.
  DateTime? get lastCheckpoint {
    if (entries.isEmpty) return null;
    final first = entries.last.createdAt; // entries are newest first
    DateTime? passed;
    for (var k = 1; ; k++) {
      final c = ProgressRules.addMonths(
        first,
        ProgressRules.requiredMonths * k,
      );
      if (c.isAfter(DateTime.now())) return passed;
      passed = c;
    }
  }

  bool get isDue => nextDue != null && !DateTime.now().isBefore(nextDue!);

  bool get isRequired {
    final c = lastCheckpoint;
    if (c == null || latest == null) return false;
    return latest!.createdAt.isBefore(
      ProgressRules.addMonths(c, -ProgressRules.intervalMonths),
    );
  }

  int get daysLeft {
    final d = nextDue?.difference(DateTime.now()).inDays ?? 0;
    return d < 0 ? 0 : d;
  }

  static String levelLabel(double atr) {
    if (atr >= ResultRules.referAtr) return 'Referral range';
    if (atr >= ResultRules.borderlineAtr) return 'Borderline';
    return 'Low';
  }
}
