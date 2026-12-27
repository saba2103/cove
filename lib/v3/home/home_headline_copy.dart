/// Centralised copy strings for the Cove v3 Home headline (`486:11536`
/// `Home · the headline through the day`).
///
/// Every literal headline string lives here so wording can be edited in one
/// place without touching the rule engine in `home_headline.dart`.
abstract final class HomeHeadlineCopy {
  // --- 1. When a payment slipped ---

  static const String oneEmiSlippedLine1 = 'One EMI slipped by.';
  static const String oneSavingSlippedLine1 = 'One saving slipped by.';
  static const String oneBillSlippedLine1 = 'One bill slipped by.';
  static const String paymentSlippedLine2 = 'Sort it today.';

  // NO-FRAME: "Two payments slipped by." has no frame (PROPOSED).
  /// Two or more (`V3.12k`). "Two payments slipped by." is PROPOSED (no
  /// frame for two); three is `692:12915`.
  static String manyPaymentsSlippedLine1(int count) =>
      '${countWord(count)} payments slipped by.';
  static const String paymentsSlippedLine2 = 'Sort them today.';

  // --- 2. The 1st of the month ---

  static const String paydayLine1 = 'Payday! A fresh month.';
  static const String paydayLine2 = 'Plan it together today.';

  // --- 3. Over budget this month ---

  static String overBudgetLine1(String month) => '$month ran over budget.';
  static const String overBudgetLine2 = 'Go slow till payday.';

  // --- 4. Day one ---

  static const String dayOneUnnamedLine1 = 'Welcome home.';

  static String dayOneLine1(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.toLowerCase() == 'you') {
      return dayOneUnnamedLine1;
    }
    return 'Welcome home, $trimmed.';
  }

  static const String dayOneLine2 = 'Let’s set up money first.';

  // --- 5a. Morning (05:00 – 11:59) ---

  static const String morningLine1 = 'A full day ahead.';

  static String morningLine2(String time) => 'Free together from $time.';

  // NO-FRAME: PROPOSED 3 (V3.21y, Saba 28 Dec; Ancy confirms wording).
  /// Inside a window: its end, as the widget writes it ("7:40 AM", "17:00").
  static String morningInsideLine2(String end) => 'Free together until $end.';

  // --- 5b. Afternoon (12:00 – 16:59) ---

  static const String afternoonOnTrackLine1 = 'Spends are on track.';
  static const String afternoonOnTrackLine2 = 'Nice. Keep it going.';
  static const String afternoonAheadLine1 = 'Spends are a bit speedy.';
  static const String afternoonAheadLine2 = 'One less takeaway?';

  // --- 5c. Evening (17:00 – 21:59) ---

  static String eveningLine1(String time) => 'Free at $time.';

  /// Inside a window (PROPOSED 3, V3.21y): "Free until 5 PM.".
  static String eveningInsideLine1(String end) => 'Free until $end.';
  static const String eveningLine2 = 'Movie night?';

  // --- 5d. Night (22:00 – 04:59) ---

  static const String oneHabitLeftLine1 = 'One habit left.';

  static String manyHabitsLeftLine1(int count) =>
      '${countWord(count)} habits left.';

  static String habitLeftLine2(String habitName) {
    var cleaned = habitName.trim();
    while (cleaned.endsWith('?') || cleaned.endsWith('.')) {
      cleaned = cleaned.substring(0, cleaned.length - 1).trimRight();
    }
    return '$cleaned?';
  }

  static const String allHabitsDoneLine1 = 'All done for today.';
  static const String allHabitsDoneLine2 = 'Sleep well, you two.';

  // --- Shared English helpers ---

  static const List<String> monthNames = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static String monthName(int month) {
    final idx = (month - 1).clamp(0, monthNames.length - 1);
    return monthNames[idx];
  }

  static const List<String> _smallCountWords = <String>[
    'Zero',
    'One',
    'Two',
    'Three',
    'Four',
    'Five',
    'Six',
    'Seven',
    'Eight',
    'Nine',
    'Ten',
    'Eleven',
    'Twelve',
  ];

  /// Formats small counts (`1..12`) as capitalised words (`"Two EMIs slipped by."`)
  /// and larger counts (`13+`) as digits.
  static String countWord(int count) {
    if (count >= 0 && count < _smallCountWords.length) {
      return _smallCountWords[count];
    }
    return count.toString();
  }
}
