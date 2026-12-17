import 'package:flutter/material.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/util/budget_manager.dart';
import '../../../../core/util/currency_manager.dart';
import '../../../../core/util/data_change_notifier.dart';
import '../../../../core/util/db_loading_dialog.dart';
import '../../../../core/util/notification_manager.dart';
import '../../../auth/domain/entities/user_entity.dart';
import '../../../auth/presentation/pages/login_page.dart';
import '../../../entree/domain/entities/entree_entity.dart';
import '../../../sortie/domain/entities/sortie_entity.dart';

class AccueilTab extends StatefulWidget {
  const AccueilTab({super.key});

  @override
  State<AccueilTab> createState() => _AccueilTabState();
}

class _AccueilTabState extends State<AccueilTab> {
  String _selectedPeriod = "Mois";
  UserEntity _currentUser = UserEntity.guest;
  List<SortieEntity> _allSorties = [];
  List<EntreeEntity> _allEntrees = [];
  Map<String, int> _categoryLimits = {};
  String _currencySymbol = "FCFA";

  @override
  void initState() {
    super.initState();
    _loadData();
    _checkPendingNotification();
    dataChangeNotifier.addListener(_loadData);
  }

  @override
  void dispose() {
    dataChangeNotifier.removeListener(_loadData);
    super.dispose();
  }

  Future<void> _checkPendingNotification() async {
    final pending = await NotificationManager.hasPendingPopup();
    if (pending && mounted) {
      await NotificationManager.setPendingPopup(false);
      if (!mounted) return;
      NotificationManager.showNotificationPopup(context);
    }
  }

  Future<void> _loadData() async {
    final user = await sl.getCurrentUserUseCase();
    final listSorties = await sl.getSortiesUseCase();
    final listEntrees = await sl.getEntreesUseCase();
    final limits = await BudgetManager.getAllLimits();
    final currency = await CurrencyManager.getCurrency();

    if (mounted) {
      setState(() {
        _currentUser = user;
        _allSorties = listSorties;
        _allEntrees = listEntrees;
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

  List<SortieEntity> get _filteredSorties {
    final now = DateTime.now();
    return _allSorties.where((s) {
      final dt = _parseDate(s.date);
      if (dt == null) return true;

      if (_selectedPeriod == "Jour") {
        return dt.year == now.year && dt.month == now.month && dt.day == now.day;
      } else if (_selectedPeriod == "Semaine") {
        final diff = now.difference(dt).inDays;
        return diff >= 0 && diff <= 7;
      } else {
        // Mois
        return dt.year == now.year && dt.month == now.month;
      }
    }).toList();
  }

  List<EntreeEntity> get _filteredEntrees {
    final now = DateTime.now();
    return _allEntrees.where((e) {
      final dt = _parseDate(e.date);
      if (dt == null) return true;

      if (_selectedPeriod == "Jour") {
        return dt.year == now.year && dt.month == now.month && dt.day == now.day;
      } else if (_selectedPeriod == "Semaine") {
        final diff = now.difference(dt).inDays;
        return diff >= 0 && diff <= 7;
      } else {
        // Mois
        return dt.year == now.year && dt.month == now.month;
      }
    }).toList();
  }

  int get _totalDepensesPeriod {
    return _filteredSorties.fold<int>(0, (sum, item) => sum + item.montant);
  }

  int get _totalRevenusPeriod {
    return _filteredEntrees.fold<int>(0, (sum, item) => sum + item.montant);
  }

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

  /// Explicit date formatting for card title
  String get _mainCardTitle {
    final now = DateTime.now();
    final dayStr = "${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}";

    if (_selectedPeriod == "Jour") {
      return "Dépenses du $dayStr";
    } else if (_selectedPeriod == "Semaine") {
      final startOfWeek = now.subtract(Duration(days: now.weekday - 1));
      final endOfWeek = startOfWeek.add(const Duration(days: 6));
      final startStr = "${startOfWeek.day.toString().padLeft(2, '0')}/${startOfWeek.month.toString().padLeft(2, '0')}";
      final endStr = "${endOfWeek.day.toString().padLeft(2, '0')}/${endOfWeek.month.toString().padLeft(2, '0')}/${endOfWeek.year}";
      return "Dépenses du $startStr au $endStr";
    } else {
      const months = [
        "Janvier", "Février", "Mars", "Avril", "Mai", "Juin",
        "Juillet", "Août", "Septembre", "Octobre", "Novembre", "Décembre"
      ];
      final monthName = months[now.month - 1];
      return "Dépenses de $monthName ${now.year}";
    }
  }

  /// Explicit short label for filter buttons
  String _getPeriodButtonText(String period) {
    final now = DateTime.now();
    if (period == "Jour") {
      return "${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}";
    } else if (period == "Semaine") {
      final startOfWeek = now.subtract(Duration(days: now.weekday - 1));
      final endOfWeek = startOfWeek.add(const Duration(days: 6));
      return "${startOfWeek.day.toString().padLeft(2, '0')}/${startOfWeek.month.toString().padLeft(2, '0')} - ${endOfWeek.day.toString().padLeft(2, '0')}/${endOfWeek.month.toString().padLeft(2, '0')}";
    } else {
      const months = [
        "Janv.", "Févr.", "Mars", "Avril", "Mai", "Juin",
        "Juil.", "Août", "Sept.", "Oct.", "Nov.", "Déc."
      ];
      return "${months[now.month - 1]} ${now.year}";
    }
  }

  /// Calculates chronological time progress ratio for X-axis truncation
  double _calculateTimeProgressRatio(String period) {
    final now = DateTime.now();
    if (period == "Jour") {
      final hourFraction = (now.hour + now.minute / 60.0) / 24.0;
      return hourFraction.clamp(0.08, 1.0);
    } else if (period == "Semaine") {
      final weekFraction = (now.weekday - 1 + (now.hour / 24.0)) / 7.0;
      return weekFraction.clamp(0.14, 1.0);
    } else {
      final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
      final monthFraction = (now.day - 1 + (now.hour / 24.0)) / daysInMonth;
      return monthFraction.clamp(0.08, 1.0);
    }
  }

  Future<void> _showSetLimitsDialog() async {
    const categories = BudgetManager.categories;
    final Map<String, TextEditingController> controllers = {};
    final Map<String, bool> enabledMap = {};

    for (var cat in categories) {
      final currentBaseLimit = _categoryLimits[cat] ?? 50000;
      final convertedVal = CurrencyManager.fromBaseFcfa(currentBaseLimit, _currencySymbol);
      final textVal = _currencySymbol == "FCFA" || _currencySymbol == "FG" || _currencySymbol == "₦"
          ? convertedVal.round().toString()
          : convertedVal.toStringAsFixed(2);
      controllers[cat] = TextEditingController(text: textVal);
      enabledMap[cat] = _categoryLimits.containsKey(cat);
    }

    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (builderContext, setDialogState) {
            final cardBg = Theme.of(dialogContext).cardColor;
            final textColor = Theme.of(dialogContext).colorScheme.onSurface;
            final subtextColor = textColor.withValues(alpha: 0.7);

            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              backgroundColor: cardBg,
              title: Row(
                children: [
                  const Icon(Icons.settings_suggest_rounded, color: AppColors.primaryGreen, size: 26),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      "Plafonds de dépenses ($_currencySymbol)",
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: textColor),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Cochez les catégories à plafonner et renseignez leurs montants :",
                      style: TextStyle(fontSize: 12, color: subtextColor),
                    ),
                    const SizedBox(height: 14),
                    ...categories.map((cat) {
                      final isChecked = enabledMap[cat] ?? false;
                      final controller = controllers[cat]!;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 12.0),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isChecked ? AppColors.primaryGreen.withValues(alpha: 0.08) : cardBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isChecked ? AppColors.primaryGreen : AppColors.border.withValues(alpha: 0.3),
                            width: isChecked ? 1.5 : 1,
                          ),
                        ),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Checkbox(
                                  value: isChecked,
                                  activeColor: AppColors.primaryGreen,
                                  onChanged: (val) {
                                    setDialogState(() {
                                      enabledMap[cat] = val ?? false;
                                    });
                                  },
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () {
                                      setDialogState(() {
                                        enabledMap[cat] = !isChecked;
                                      });
                                    },
                                    child: Text(
                                      cat,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                        color: isChecked ? textColor : subtextColor,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (isChecked) ...[
                              const SizedBox(height: 4),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8.0),
                                child: TextField(
                                  controller: controller,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  style: TextStyle(color: textColor, fontWeight: FontWeight.bold),
                                  decoration: InputDecoration(
                                    labelText: "Limite mensuelle pour $cat",
                                    suffixText: _currencySymbol,
                                    prefixIcon: const Icon(Icons.tune_rounded, color: AppColors.primaryGreen, size: 20),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    // Annuler : ferme immédiatement sans modifier la base ni notifier d'événement !
                    Navigator.pop(dialogContext);
                  },
                  child: const Text("Annuler"),
                ),
                ElevatedButton(
                  onPressed: () async {
                    int countSaved = 0;
                    for (var cat in categories) {
                      if (enabledMap[cat] == true) {
                        final inputVal = double.tryParse(controllers[cat]!.text.trim().replaceAll(RegExp(r'[^0-9.]'), '')) ?? 0.0;
                        final baseFcfaLimit = CurrencyManager.toBaseFcfa(inputVal, _currencySymbol);
                        await BudgetManager.setLimit(cat, baseFcfaLimit);
                        countSaved++;
                      } else {
                        await BudgetManager.removeLimit(cat);
                      }
                    }

                    if (dialogContext.mounted) {
                      Navigator.pop(dialogContext);
                    }

                    dataChangeNotifier.notifyDataChanged();

                    if (mounted) {
                      if (countSaved > 0) {
                        await DbDialogs.showSuccess(
                          context,
                          title: "Plafonds enregistrés !",
                          message: "$countSaved plafond(s) de budget sauvegardé(s) avec succès.",
                        );
                      } else {
                        await DbDialogs.showSuccess(
                          context,
                          title: "Plafonds mis à jour !",
                          message: "Toutes les catégories décochées ont été retirées des plafonds.",
                        );
                      }
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryGreen,
                    minimumSize: const Size(120, 44),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                  ),
                  child: const Text("Enregistrer"),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
                // 1. Header (Avatar, Greeting & Notification Bell)
                _buildTopHeader(context),

                const SizedBox(height: 20),

                // 2. Offline Sync Callout Banner if Guest
                if (_currentUser.isGuest) _buildGuestBanner(context),

                // 3. Main Emerald Card
                _buildMainExpenseCard(),

                const SizedBox(height: 24),

                // 4. Period Filter Selector Pills (Jour, Semaine, Mois)
                _buildPeriodSelector(context),

                const SizedBox(height: 20),

                // 5. Dual Line Chart Card with Dynamic Axes & Explanations
                _buildLineChartCard(context),

                const SizedBox(height: 24),

                // 6. Category Breakdown & Budget Limits
                _buildCategoryBreakdownSection(context),

                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopHeader(BuildContext context) {
    final textColor = Theme.of(context).colorScheme.onSurface;
    final subtextColor = textColor.withValues(alpha: 0.7);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: AppColors.primaryGreen.withValues(alpha: 0.15),
              child: const Text(
                "👩🏽‍💼",
                style: TextStyle(fontSize: 26),
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Bonjour ${_currentUser.pseudo} 👋",
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  "Aperçu du solde & dépenses",
                  style: TextStyle(
                    fontSize: 12,
                    color: subtextColor,
                  ),
                ),
              ],
            ),
          ],
        ),
        Container(
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.border.withValues(alpha: 0.3)),
          ),
          child: IconButton(
            icon: const Icon(Icons.notifications_active_rounded, color: AppColors.primaryGreen),
            tooltip: "Notifications & Rappel",
            onPressed: () {
              NotificationManager.showNotificationPopup(context);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildGuestBanner(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.yellowEnergy.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.yellowEnergy),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_off_rounded, color: AppColors.primaryGreen),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Mode Hors-ligne (Invité)",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                Text(
                  "Créer un compte pour sauvegarder et synchroniser vos données.",
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const LoginPage()),
              );
            },
            child: const Text(
              "Connexion",
              style: TextStyle(color: AppColors.primaryGreen, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMainExpenseCard() {
    final formattedTotal = CurrencyManager.formatConverted(_totalDepensesPeriod, _currencySymbol);
    final cardTitle = _mainCardTitle;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primaryGreen, AppColors.darkGreen],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryGreen.withValues(alpha: 0.35),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  cardTitle,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _selectedPeriod,
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            formattedTotal,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 32,
              fontWeight: FontWeight.bold,
              letterSpacing: -0.5,
            ),
          ),
          if (_currencySymbol != "FCFA") ...[
            const SizedBox(height: 2),
            const Text(
              "* Montants convertis (approximation)",
              style: TextStyle(color: AppColors.yellowEnergy, fontSize: 11, fontStyle: FontStyle.italic),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              const Icon(Icons.account_balance_wallet_outlined, color: AppColors.yellowEnergy, size: 20),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _filteredSorties.isEmpty
                      ? "Aucune dépense enregistrée sur ce filtre."
                      : "${_filteredSorties.length} transaction(s) ($cardTitle)",
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPeriodSelector(BuildContext context) {
    final periods = ["Jour", "Semaine", "Mois"];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: periods.map((period) {
            final isSelected = _selectedPeriod == period;
            return Expanded(
              child: GestureDetector(
                onTap: () {
                  setState(() {
                    _selectedPeriod = period;
                  });
                },
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.primaryGreen : Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isSelected ? AppColors.primaryGreen : AppColors.border.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    children: [
                      Text(
                        period,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: isSelected ? Colors.white : Theme.of(context).colorScheme.onSurface,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _getPeriodButtonText(period),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: isSelected ? Colors.white70 : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildLineChartCard(BuildContext context) {
    final textColor = Theme.of(context).colorScheme.onSurface;
    final timeRatio = _calculateTimeProgressRatio(_selectedPeriod);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "Graphique des flux (${_getPeriodButtonText(_selectedPeriod)})",
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: textColor,
                ),
              ),
              const Icon(Icons.show_chart_rounded, color: AppColors.primaryGreen),
            ],
          ),
          const SizedBox(height: 12),

          // Clean Legend Row
          const Row(
            children: [
              Row(
                children: [
                  Icon(Icons.circle, color: AppColors.primaryGreen, size: 10),
                  SizedBox(width: 6),
                  Text("Revenus (+)", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.primaryGreen)),
                ],
              ),
              SizedBox(width: 18),
              Row(
                children: [
                  Icon(Icons.circle, color: AppColors.accentRed, size: 10),
                  SizedBox(width: 6),
                  Text("Dépenses (-)", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.accentRed)),
                ],
              ),
            ],
          ),

          const SizedBox(height: 16),

          SizedBox(
            height: 160,
            child: CustomPaint(
              size: const Size(double.infinity, 160),
              painter: _DualLineChartPainter(
                totalIncome: _totalRevenusPeriod,
                totalExpense: _totalDepensesPeriod,
                currency: _currencySymbol,
                textColor: textColor,
                period: _selectedPeriod,
                timeProgressRatio: timeRatio,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryBreakdownSection(BuildContext context) {
    final totals = _categoryTotals;
    final textColor = Theme.of(context).colorScheme.onSurface;
    final checkedCategories = _categoryLimits.keys.toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  "Répartition & Plafonds ($_selectedPeriod)",
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                ),
              ),
              ElevatedButton.icon(
                onPressed: _showSetLimitsDialog,
                icon: const Icon(Icons.tune_rounded, size: 16),
                label: const Text("Définir", style: TextStyle(fontSize: 12)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryGreen,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  minimumSize: const Size(0, 36),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (checkedCategories.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16.0),
              child: Center(
                child: Text(
                  "Aucun plafond de catégorie activé.\nAppuyez sur 'Définir' pour cocher les catégories à afficher.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: textColor.withValues(alpha: 0.6),
                    fontSize: 13,
                  ),
                ),
              ),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: checkedCategories.map((cat) {
                final spent = totals[cat] ?? 0;
                final color = cat == "Alimentation"
                    ? AppColors.catAlimentation
                    : cat == "Transport"
                        ? AppColors.catTransport
                        : cat == "Loisirs"
                            ? AppColors.catLoisirs
                            : cat == "Santé"
                                ? AppColors.catSante
                                : cat == "Maison"
                                    ? AppColors.catMaison
                                    : AppColors.catAutre;
                return _buildBudgetProgressRow(context, cat, spent, color);
              }).toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildBudgetProgressRow(BuildContext context, String category, int spent, Color color) {
    final limit = _categoryLimits[category] ?? 50000;
    final ratio = limit > 0 ? (spent / limit).clamp(0.0, 1.0) : 0.0;
    Color barColor = AppColors.primaryGreen;
    if (spent >= limit) {
      barColor = AppColors.accentRed;
    } else if (ratio >= 0.8) {
      barColor = Colors.orange;
    }

    final textColor = Theme.of(context).colorScheme.onSurface;
    final formattedSpent = CurrencyManager.formatConverted(spent, _currencySymbol);
    final formattedLimit = CurrencyManager.formatConverted(limit, _currencySymbol);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(category, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: textColor)),
              Text("$formattedSpent / $formattedLimit", style: TextStyle(fontSize: 12, color: textColor.withValues(alpha: 0.7))),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 6,
              backgroundColor: barColor.withValues(alpha: 0.15),
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
        ],
      ),
    );
  }
}

class _DualLineChartPainter extends CustomPainter {
  final int totalIncome;
  final int totalExpense;
  final String currency;
  final Color textColor;
  final String period;
  final double timeProgressRatio;

  _DualLineChartPainter({
    required this.totalIncome,
    required this.totalExpense,
    required this.currency,
    required this.textColor,
    required this.period,
    required this.timeProgressRatio,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const double leftMargin = 38.0;
    const double bottomMargin = 22.0;

    final chartWidth = size.width - leftMargin;
    final chartHeight = size.height - bottomMargin;

    final axisPaint = Paint()
      ..color = textColor.withValues(alpha: 0.25)
      ..strokeWidth = 1.0;

    final gridPaint = Paint()
      ..color = textColor.withValues(alpha: 0.1)
      ..strokeWidth = 0.8;

    final incomePaint = Paint()
      ..color = AppColors.primaryGreen
      ..strokeWidth = 3.5
      ..style = PaintingStyle.stroke;

    final expensePaint = Paint()
      ..color = AppColors.accentRed
      ..strokeWidth = 3.5
      ..style = PaintingStyle.stroke;

    final pointPaintIncome = Paint()
      ..color = AppColors.primaryGreen
      ..style = PaintingStyle.fill;

    final pointPaintExpense = Paint()
      ..color = AppColors.accentRed
      ..style = PaintingStyle.fill;

    // 1. Draw Axes & Grid
    canvas.drawLine(const Offset(leftMargin, 0), Offset(leftMargin, chartHeight), axisPaint);
    canvas.drawLine(Offset(leftMargin, chartHeight), Offset(size.width, chartHeight), axisPaint);

    final maxVal = (totalIncome > totalExpense ? totalIncome : totalExpense).clamp(1, 1000000000);

    // Y Axis Ticks (Max, Max/2, 0)
    _drawAxisText(canvas, "0", Offset(4, chartHeight - 6), textColor);
    _drawAxisText(
      canvas,
      CurrencyManager.formatConverted((maxVal / 2).round(), currency),
      Offset(4, chartHeight * 0.5 - 6),
      textColor,
    );
    _drawAxisText(
      canvas,
      CurrencyManager.formatConverted(maxVal, currency),
      const Offset(4, 4),
      textColor,
    );

    canvas.drawLine(Offset(leftMargin, chartHeight * 0.5), Offset(size.width, chartHeight * 0.5), gridPaint);
    canvas.drawLine(const Offset(leftMargin, 0), Offset(size.width, 0), gridPaint);

    // X Axis Ticks across the full period
    List<String> xTicks = [];
    if (period == "Jour") {
      xTicks = ["00h", "08h", "16h", "24h"];
    } else if (period == "Semaine") {
      xTicks = ["Lun", "Mer", "Ven", "Dim"];
    } else {
      xTicks = ["1er", "10", "20", "30"];
    }

    final xStep = chartWidth / (xTicks.length - 1);
    for (int i = 0; i < xTicks.length; i++) {
      final xPos = leftMargin + i * xStep;
      _drawAxisText(canvas, xTicks[i], Offset(xPos - 8, chartHeight + 4), textColor);
    }

    // 2. Compute Exact Chronological End X Position based on current time!
    final currentProgressX = leftMargin + chartWidth * timeProgressRatio.clamp(0.08, 1.0);

    // Y values: 0 at origin (chartHeight), target height at currentProgressX
    final incomeRatio = totalIncome > 0 ? (totalIncome / maxVal).clamp(0.05, 1.0) : 0.0;
    final expenseRatio = totalExpense > 0 ? (totalExpense / maxVal).clamp(0.05, 1.0) : 0.0;

    final targetYIncome = chartHeight * (1.0 - 0.85 * incomeRatio);
    final targetYExpense = chartHeight * (1.0 - 0.85 * expenseRatio);

    // 3. Compute Non-Overlapping Badge Positions at currentProgressX
    final textIncome = "+${CurrencyManager.formatConverted(totalIncome, currency)}";
    final textExpense = "-${CurrencyManager.formatConverted(totalExpense, currency)}";

    final tpIncome = _layoutText(textIncome, AppColors.primaryGreen);
    final tpExpense = _layoutText(textExpense, AppColors.accentRed);

    final badgeWidthIncome = tpIncome.width + 16;
    final badgeWidthExpense = tpExpense.width + 16;

    final badgeXIncome = (currentProgressX + 6).clamp(leftMargin, size.width - badgeWidthIncome);
    final badgeXExpense = (currentProgressX + 6).clamp(leftMargin, size.width - badgeWidthExpense);

    double badgeYIncome = targetYIncome - 12;
    double badgeYExpense = targetYExpense - 12;

    const double minSpacing = 28.0;
    if ((badgeYIncome - badgeYExpense).abs() < minSpacing) {
      if (totalIncome >= totalExpense) {
        badgeYIncome = (targetYIncome - 14).clamp(0.0, chartHeight - 24.0);
        badgeYExpense = badgeYIncome + minSpacing;
      } else {
        badgeYExpense = (targetYExpense - 14).clamp(0.0, chartHeight - 24.0);
        badgeYIncome = badgeYExpense + minSpacing;
      }
    }

    badgeYIncome = badgeYIncome.clamp(0.0, chartHeight - 24.0);
    badgeYExpense = badgeYExpense.clamp(0.0, chartHeight - 24.0);

    // 4. Draw Income Straight Line from Flat Origin (leftMargin, chartHeight) up to currentProgressX
    final p1Income = Offset(leftMargin, chartHeight);
    final p3Income = Offset(currentProgressX, targetYIncome);
    canvas.drawLine(p1Income, p3Income, incomePaint);

    // 5. Draw Expense Straight Line from Flat Origin (leftMargin, chartHeight) up to currentProgressX
    final p1Expense = Offset(leftMargin, chartHeight);
    final p3Expense = Offset(currentProgressX, targetYExpense);
    canvas.drawLine(p1Expense, p3Expense, expensePaint);

    // 6. End Points & Dynamic Badges at currentProgressX
    canvas.drawCircle(p3Income, 4.5, pointPaintIncome);
    canvas.drawCircle(p3Expense, 4.5, pointPaintExpense);

    _drawBadgeAt(
      canvas: canvas,
      tp: tpIncome,
      badgeX: badgeXIncome,
      badgeY: badgeYIncome,
      badgeWidth: badgeWidthIncome,
      badgeHeight: tpIncome.height + 8,
      color: AppColors.primaryGreen,
    );

    _drawBadgeAt(
      canvas: canvas,
      tp: tpExpense,
      badgeX: badgeXExpense,
      badgeY: badgeYExpense,
      badgeWidth: badgeWidthExpense,
      badgeHeight: tpExpense.height + 8,
      color: AppColors.accentRed,
    );
  }

  void _drawAxisText(Canvas canvas, String text, Offset offset, Color color) {
    final textSpan = TextSpan(
      text: text,
      style: TextStyle(
        color: color.withValues(alpha: 0.6),
        fontSize: 9,
        fontWeight: FontWeight.bold,
      ),
    );
    final tp = TextPainter(text: textSpan, textDirection: TextDirection.ltr);
    tp.layout();
    tp.paint(canvas, offset);
  }

  TextPainter _layoutText(String text, Color color) {
    final textSpan = TextSpan(
      text: text,
      style: TextStyle(
        color: color,
        fontSize: 11,
        fontWeight: FontWeight.bold,
      ),
    );
    final tp = TextPainter(text: textSpan, textDirection: TextDirection.ltr);
    tp.layout();
    return tp;
  }

  void _drawBadgeAt({
    required Canvas canvas,
    required TextPainter tp,
    required double badgeX,
    required double badgeY,
    required double badgeWidth,
    required double badgeHeight,
    required Color color,
  }) {
    final badgeRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(badgeX, badgeY, badgeWidth, badgeHeight),
      const Radius.circular(10),
    );

    final bgPaint = Paint()
      ..color = color.withValues(alpha: 0.16)
      ..style = PaintingStyle.fill;

    final borderPaint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    canvas.drawRRect(badgeRect, bgPaint);
    canvas.drawRRect(badgeRect, borderPaint);

    tp.paint(canvas, Offset(badgeX + 8, badgeY + 4));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
