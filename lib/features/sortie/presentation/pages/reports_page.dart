import 'package:flutter/material.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/util/budget_manager.dart';
import '../../../../core/util/currency_manager.dart';
import '../../../../core/util/data_change_notifier.dart';
import '../../../../core/util/report_exporter.dart';
import '../../../entree/domain/entities/entree_entity.dart';
import '../../domain/entities/sortie_entity.dart';

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  bool isExpenseMode = true;
  late String selectedMonth;
  List<EntreeEntity> _entrees = [];
  List<SortieEntity> _sorties = [];
  Map<String, int> _categoryLimits = {};
  String _currencySymbol = "FCFA";

  static const List<String> _monthNames = [
    "Janvier", "Février", "Mars", "Avril", "Mai", "Juin",
    "Juillet", "Août", "Septembre", "Octobre", "Novembre", "Décembre"
  ];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    selectedMonth = "${_monthNames[now.month - 1]} ${now.year}";
    _loadData();
    dataChangeNotifier.addListener(_loadData);
  }

  @override
  void dispose() {
    dataChangeNotifier.removeListener(_loadData);
    super.dispose();
  }

  Future<void> _loadData() async {
    final entreesList = await sl.getEntreesUseCase();
    final sortiesList = await sl.getSortiesUseCase();
    final limits = await BudgetManager.getAllLimits();
    final currency = await CurrencyManager.getCurrency();

    if (mounted) {
      setState(() {
        _entrees = entreesList;
        _sorties = sortiesList;
        _categoryLimits = limits;
        _currencySymbol = currency;
      });
    }
  }

  DateTime? _parseDate(String dateStr) {
    try {
      if (dateStr.contains('/')) {
        final parts = dateStr.split('/');
        if (parts.length == 3) {
          return DateTime(int.parse(parts[2]), int.parse(parts[1]), int.parse(parts[0]));
        }
      } else if (dateStr.contains('-')) {
        return DateTime.tryParse(dateStr);
      }
    } catch (_) {}
    return null;
  }

  /// Dynamically computes all available months from the earliest recorded transaction up to current month!
  List<String> get _availableMonthOptions {
    final now = DateTime.now();
    DateTime earliest = now;

    for (var e in _entrees) {
      final dt = _parseDate(e.date);
      if (dt != null && dt.isBefore(earliest)) {
        earliest = dt;
      }
    }
    for (var s in _sorties) {
      final dt = _parseDate(s.date);
      if (dt != null && dt.isBefore(earliest)) {
        earliest = dt;
      }
    }

    final List<String> options = [];

    int year = now.year;
    int month = now.month;

    final earliestYear = earliest.year;
    final earliestMonth = earliest.month;

    while (year > earliestYear || (year == earliestYear && month >= earliestMonth)) {
      options.add("${_monthNames[month - 1]} $year");
      month--;
      if (month < 1) {
        month = 12;
        year--;
      }
    }

    if (options.isEmpty) {
      options.add("${_monthNames[now.month - 1]} ${now.year}");
    }

    options.add("Année en cours (${now.year})");
    options.add("Historique complet");

    return options;
  }

  List<SortieEntity> get _filteredSorties {
    if (selectedMonth == "Historique complet") {
      return _sorties;
    }

    final now = DateTime.now();
    if (selectedMonth == "Année en cours (${now.year})") {
      return _sorties.where((s) {
        final dt = _parseDate(s.date);
        if (dt == null) return true;
        return dt.year == now.year;
      }).toList();
    }

    final parts = selectedMonth.split(' ');
    if (parts.length == 2) {
      final monthIdx = _monthNames.indexOf(parts[0]) + 1;
      final targetYear = int.tryParse(parts[1]);
      if (monthIdx > 0 && targetYear != null) {
        return _sorties.where((s) {
          final dt = _parseDate(s.date);
          if (dt == null) return true;
          return dt.year == targetYear && dt.month == monthIdx;
        }).toList();
      }
    }

    return _sorties;
  }

  List<EntreeEntity> get _filteredEntrees {
    if (selectedMonth == "Historique complet") {
      return _entrees;
    }

    final now = DateTime.now();
    if (selectedMonth == "Année en cours (${now.year})") {
      return _entrees.where((e) {
        final dt = _parseDate(e.date);
        if (dt == null) return true;
        return dt.year == now.year;
      }).toList();
    }

    final parts = selectedMonth.split(' ');
    if (parts.length == 2) {
      final monthIdx = _monthNames.indexOf(parts[0]) + 1;
      final targetYear = int.tryParse(parts[1]);
      if (monthIdx > 0 && targetYear != null) {
        return _entrees.where((e) {
          final dt = _parseDate(e.date);
          if (dt == null) return true;
          return dt.year == targetYear && dt.month == monthIdx;
        }).toList();
      }
    }

    return _entrees;
  }

  int get _totalSorties => _filteredSorties.fold<int>(0, (sum, item) => sum + item.montant);
  int get _totalEntrees => _filteredEntrees.fold<int>(0, (sum, item) => sum + item.montant);

  Map<String, int> get _categoryTotals {
    final Map<String, int> totals = {
      "Alimentation": 0,
      "Transport": 0,
      "Loisirs": 0,
      "Santé": 0,
      "Maison": 0,
      "Autre": 0,
    };

    for (var s in _filteredSorties) {
      if (s.message.contains("Alimentation")) {
        totals["Alimentation"] = (totals["Alimentation"] ?? 0) + s.montant;
      } else if (s.message.contains("Transport")) {
        totals["Transport"] = (totals["Transport"] ?? 0) + s.montant;
      } else if (s.message.contains("Loisirs")) {
        totals["Loisirs"] = (totals["Loisirs"] ?? 0) + s.montant;
      } else if (s.message.contains("Santé")) {
        totals["Santé"] = (totals["Santé"] ?? 0) + s.montant;
      } else if (s.message.contains("Maison")) {
        totals["Maison"] = (totals["Maison"] ?? 0) + s.montant;
      } else {
        totals["Autre"] = (totals["Autre"] ?? 0) + s.montant;
      }
    }
    return totals;
  }

  @override
  Widget build(BuildContext context) {
    final cardBg = Theme.of(context).cardColor;
    final textColor = Theme.of(context).colorScheme.onSurface;
    final subtextColor = textColor.withValues(alpha: 0.7);

    final totalFormatted = isExpenseMode
        ? CurrencyManager.formatConverted(_totalSorties, _currencySymbol)
        : CurrencyManager.formatConverted(_totalEntrees, _currencySymbol);

    final options = _availableMonthOptions;
    final activeValue = options.contains(selectedMonth) ? selectedMonth : options.first;

    return Scaffold(
      appBar: AppBar(
        title: const Text("Rapports & Statistiques"),
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.share_rounded, color: AppColors.primaryGreen),
            tooltip: "Exporter le rapport",
            onPressed: () {
              ReportExporter.showExportDialog(
                context: context,
                month: selectedMonth,
                entrees: _filteredEntrees,
                sorties: _filteredSorties,
                categoryLimits: _categoryLimits,
                currencySymbol: _currencySymbol,
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadData,
          color: AppColors.primaryGreen,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Toggle Pills (Dépenses / Revenus)
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: AppColors.border.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => isExpenseMode = true),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: isExpenseMode ? AppColors.accentRed : Colors.transparent,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              "Dépenses (-)",
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: isExpenseMode ? Colors.white : subtextColor,
                                fontWeight: isExpenseMode ? FontWeight.bold : FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => isExpenseMode = false),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: !isExpenseMode ? AppColors.primaryGreen : Colors.transparent,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              "Revenus (+)",
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: !isExpenseMode ? Colors.white : subtextColor,
                                fontWeight: !isExpenseMode ? FontWeight.bold : FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // 2. Month Filter Dropdown
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text("Période du rapport", style: TextStyle(color: subtextColor, fontSize: 13)),
                      DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: activeValue,
                          dropdownColor: cardBg,
                          style: TextStyle(color: textColor, fontWeight: FontWeight.bold),
                          items: options
                              .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                              .toList(),
                          onChanged: (val) {
                            if (val != null) setState(() => selectedMonth = val);
                          },
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // 3. Total Expenses Card Header
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.border.withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isExpenseMode ? "Total des dépenses (Sorties)" : "Total des revenus (Entrées)",
                        style: TextStyle(fontSize: 13, color: subtextColor),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            totalFormatted,
                            style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.bold,
                              color: isExpenseMode ? AppColors.accentRed : AppColors.primaryGreen,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: (isExpenseMode ? AppColors.accentRed : AppColors.primaryGreen).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              isExpenseMode ? "${_filteredSorties.length} opérations" : "${_filteredEntrees.length} opérations",
                              style: TextStyle(
                                color: isExpenseMode ? AppColors.accentRed : AppColors.primaryGreen,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_currencySymbol != "FCFA") ...[
                        const SizedBox(height: 4),
                        const Text(
                          "* Montants convertis (approximation)",
                          style: TextStyle(color: AppColors.yellowEnergy, fontSize: 11, fontStyle: FontStyle.italic),
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // 4. Category Budget Limits Status Card Section
                _buildBudgetStatusSection(context),

                const SizedBox(height: 16),

                // 5. Export Button Callout
                ElevatedButton.icon(
                  onPressed: () {
                    ReportExporter.showExportDialog(
                      context: context,
                      month: selectedMonth,
                      entrees: _filteredEntrees,
                      sorties: _filteredSorties,
                      categoryLimits: _categoryLimits,
                      currencySymbol: _currencySymbol,
                    );
                  },
                  icon: const Icon(Icons.picture_as_pdf_rounded),
                  label: const Text("Exporter le rapport (PDF / Excel / CSV)"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryGreen,
                    minimumSize: const Size(double.infinity, 50),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
                  ),
                ),

                const SizedBox(height: 20),

                // 6. Category Details List
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.border.withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isExpenseMode ? "Historique des dépenses ($selectedMonth)" : "Historique des revenus ($selectedMonth)",
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: textColor),
                      ),
                      const SizedBox(height: 16),
                      if (isExpenseMode && _filteredSorties.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 20.0),
                          child: Center(
                            child: Text(
                              "Aucune dépense enregistrée sur $selectedMonth.",
                              style: TextStyle(color: subtextColor),
                            ),
                          ),
                        )
                      else if (!isExpenseMode && _filteredEntrees.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 20.0),
                          child: Center(
                            child: Text(
                              "Aucun revenu enregistré sur $selectedMonth.",
                              style: TextStyle(color: subtextColor),
                            ),
                          ),
                        )
                      else if (isExpenseMode)
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _filteredSorties.length,
                          separatorBuilder: (context, index) => const Divider(height: 20),
                          itemBuilder: (context, index) {
                            final item = _filteredSorties[index];
                            final formattedAmount = "-${CurrencyManager.formatConverted(item.montant, _currencySymbol)}";
                            return _buildTransactionRow(
                              context: context,
                              title: item.message,
                              date: item.date,
                              amount: formattedAmount,
                              color: AppColors.accentRed,
                              icon: Icons.remove_circle_outline_rounded,
                            );
                          },
                        )
                      else
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _filteredEntrees.length,
                          separatorBuilder: (context, index) => const Divider(height: 20),
                          itemBuilder: (context, index) {
                            final item = _filteredEntrees[index];
                            final formattedAmount = "+${CurrencyManager.formatConverted(item.montant, _currencySymbol)}";
                            return _buildTransactionRow(
                              context: context,
                              title: item.origine,
                              date: item.date,
                              amount: formattedAmount,
                              color: AppColors.primaryGreen,
                              icon: Icons.add_circle_outline_rounded,
                            );
                          },
                        ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBudgetStatusSection(BuildContext context) {
    final cardBg = Theme.of(context).cardColor;
    final textColor = Theme.of(context).colorScheme.onSurface;
    final subtextColor = textColor.withValues(alpha: 0.7);

    final checkedCategories = _categoryLimits.keys.toList();
    final catTotals = _categoryTotals;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.tune_rounded, color: AppColors.primaryGreen, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  "Plafonds de Budget & Dépenses ($selectedMonth)",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: textColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (checkedCategories.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8.0),
              child: Text(
                "Aucun plafond configuré dans les paramètres.",
                style: TextStyle(color: subtextColor, fontSize: 12),
              ),
            )
          else
            Column(
              children: checkedCategories.map((cat) {
                final spent = catTotals[cat] ?? 0;
                final limit = _categoryLimits[cat] ?? 50000;
                final ratio = limit > 0 ? (spent / limit).clamp(0.0, 1.0) : 0.0;

                Color badgeColor = AppColors.primaryGreen;
                String badgeLabel = "OK";
                if (spent >= limit) {
                  badgeColor = AppColors.accentRed;
                  badgeLabel = "DÉPASSÉ";
                } else if (ratio >= 0.8) {
                  badgeColor = Colors.orange;
                  badgeLabel = "ALERTE";
                }

                final fmtSpent = CurrencyManager.formatConverted(spent, _currencySymbol);
                final fmtLimit = CurrencyManager.formatConverted(limit, _currencySymbol);

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            cat,
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: textColor),
                          ),
                          Row(
                            children: [
                              Text(
                                "$fmtSpent / $fmtLimit",
                                style: TextStyle(fontSize: 12, color: subtextColor),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: badgeColor.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: badgeColor, width: 1),
                                ),
                                child: Text(
                                  badgeLabel,
                                  style: TextStyle(color: badgeColor, fontSize: 10, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 6,
                          backgroundColor: badgeColor.withValues(alpha: 0.15),
                          valueColor: AlwaysStoppedAnimation<Color>(badgeColor),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildTransactionRow({
    required BuildContext context,
    required String title,
    required String date,
    required String amount,
    required Color color,
    required IconData icon,
  }) {
    final textColor = Theme.of(context).colorScheme.onSurface;
    final subtextColor = textColor.withValues(alpha: 0.7);

    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 20),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: textColor)),
              Text(date, style: TextStyle(color: subtextColor, fontSize: 12)),
            ],
          ),
        ),
        Text(
          amount,
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: color),
        ),
      ],
    );
  }
}
