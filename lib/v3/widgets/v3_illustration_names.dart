/// Names of the v3 illustrations in `assets/v3/illustrations/` (Figma sheet
/// 486:36277). Pass these to `V3Illustration`, never a bare string.
abstract final class V3Art {
  // Medium, drawn on a 140 by 140 viewBox (day one pages).
  static const String home = 'home';
  static const String money = 'money';
  static const String income = 'income';
  static const String spends = 'spends';
  static const String bills = 'bills';
  static const String loans = 'loans';
  static const String savings = 'savings';
  static const String time = 'time';
  static const String routines = 'routines';
  static const String habits = 'habits';
  static const String todo = 'todo';
  static const String mood = 'mood';
  static const String documents = 'documents';
  static const String accounts = 'accounts';

  // Large, drawn on a 200 by 200 viewBox (joining and celebrations).
  static const String welcome = 'welcome';
  static const String join = 'join';
  static const String joined = 'joined';
  static const String loanFree = 'loan-free';
  static const String loanClosed = 'loan-closed';
  static const String fundFull = 'fund-full';
  static const String budgetHeld = 'budget-held';
  static const String billsPaid = 'bills-paid';
  static const String habitSticks = 'habit-sticks';

  static const List<String> medium = <String>[
    home, money, income, spends, bills, loans, savings,
    time, routines, habits, todo, mood, documents, accounts,
  ];

  static const List<String> large = <String>[
    welcome, join, joined, loanFree, loanClosed,
    fundFull, budgetHeld, billsPaid, habitSticks,
  ];

  static const List<String> all = <String>[...medium, ...large];
}
