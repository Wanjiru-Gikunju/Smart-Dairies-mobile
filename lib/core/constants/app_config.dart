/// Settings chosen when the app is built.
///
/// Build for Margaret's phone with the real server address, e.g.
/// `flutter build apk --dart-define=API_BASE_URL=https://api.example.com/api/v1`.
/// The default reaches a backend on the computer from an Android emulator.
class AppConfig {
  AppConfig._();

  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000/api/v1',
  );

  /// How often the app tries to sync while open.
  static const syncInterval = Duration(minutes: 1);
}

/// Money-out types, in the order Margaret sees them.
class ExpenseCategory {
  const ExpenseCategory(this.key, this.label, this.hint, {this.countsAgainstProfit = true});

  final String key;
  final String label;
  final String hint;
  final bool countsAgainstProfit;

  static const all = [
    ExpenseCategory('fuel', 'Fuel', 'Motorbike fuel'),
    ExpenseCategory('electricity', 'Electricity', 'Tokens'),
    ExpenseCategory('water', 'Water', 'Jerrycans at Kahiga'),
    ExpenseCategory('cows', 'Cows', 'Medicine, vet, treatment'),
    ExpenseCategory('worker', 'Worker', 'Motorbike worker pay'),
    ExpenseCategory('rent', 'Rent', 'Shop rent'),
    ExpenseCategory('other', 'Other', 'Containers, repairs...'),
    ExpenseCategory('family', 'Family money', 'Not a business cost', countsAgainstProfit: false),
  ];

  static ExpenseCategory byKey(String key) =>
      all.firstWhere((c) => c.key == key, orElse: () => all[6]);
}
