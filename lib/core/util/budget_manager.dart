import 'package:shared_preferences/shared_preferences.dart';

class BudgetManager {
  static const String keyPrefix = "BUDGET_LIMIT_";

  static const List<String> categories = [
    "Alimentation",
    "Transport",
    "Loisirs",
    "Santé",
    "Maison",
    "Autre",
  ];

  static Future<int> getLimit(String category) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt("$keyPrefix$category") ?? 50000;
  }

  static Future<void> setLimit(String category, int limit) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt("$keyPrefix$category", limit);
  }

  static Future<void> removeLimit(String category) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove("$keyPrefix$category");
  }

  static Future<Map<String, int>> getAllLimits() async {
    final prefs = await SharedPreferences.getInstance();
    final Map<String, int> result = {};
    for (var cat in categories) {
      final val = prefs.getInt("$keyPrefix$cat");
      if (val != null) {
        result[cat] = val;
      }
    }
    return result;
  }
}
