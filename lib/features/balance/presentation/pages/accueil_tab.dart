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


// ============================================================
// GESTION ET VALIDATION DES DATES
// ============================================================

DateTime? _parseDate(String raw) {
  final s = raw.trim();

  final fr = RegExp(
    r'^(\d{1,2})/(\d{1,2})/(\d{4})(.*)$',
  ).firstMatch(s);

  final iso = fr == null
      ? s
      : '${fr[3]}-${fr[2]!.padLeft(2, "0")}-'
      '${fr[1]!.padLeft(2, "0")}${fr[4]}';

  final m = RegExp(
    r'^(\d{4})-(\d\d)-(\d\d)(?:[ T]([01]\d|2[0-3]):[0-5]\d(?::[0-5]\d(?:[.,]\d+)?)?(?: ?(?:[zZ]|[+-](?:[01]\d|2[0-3]):?[0-5]\d))?)?$',
  ).firstMatch(iso);

  if (m == null) return null;

  final day = int.parse(m[3]!);
  final month = int.parse(m[2]!);
  final year = int.parse(m[1]!);

  if (month < 1 ||
      month > 12 ||
      day < 1 ||
      day > DateTime.utc(year, month + 1, 0).day) {
    return null;
  }

  return DateTime.tryParse(iso)?.toLocal();
}


// ============================================================
// CALCUL DE LA POSITION DANS LE GRAPHIQUE
// ============================================================

int? _slot(DateTime date, DateTime now, String period) {
  if (period == 'Mois') {
    return date.year == now.year && date.month == now.month
        ? date.day - 1
        : null;
  }

  final delta = DateTime.utc(
    date.year,
    date.month,
    date.day,
  ).difference(
    DateTime.utc(now.year, now.month, now.day),
  ).inDays;

  if (period == 'Jour') {
    return delta == 0 ? date.hour : null;
  }

  final index = delta + now.weekday - 1;

  return index >= 0 && index < 7 ? index : null;
}


// ============================================================
// VALIDATION DES MONTANTS
// ============================================================

double? _amount(String input) {
  final s = input.trim();

  if (!RegExp(r'^\d+(?:[,.]\d{1,2})?$').hasMatch(s)) {
    return null;
  }

  final value = double.tryParse(s.replaceAll(',', '.'));

  return value != null && value.isFinite && value > 0
      ? value
      : null;
}


// ============================================================
// PAGE D'ACCUEIL
// ============================================================

class AccueilTab extends StatefulWidget {
  const AccueilTab({super.key});

  @override
  State<AccueilTab> createState() => _AccueilTabState();
}

class _AccueilTabState extends State<AccueilTab> {
  String _selectedPeriod = 'Mois';

  UserEntity _currentUser = UserEntity.guest;

  List<SortieEntity> _allSorties = [];
  List<EntreeEntity> _allEntrees = [];

  Map<String, int> _categoryLimits = {};

  String _currencySymbol = 'FCFA';

  int _request = 0;
  String? _error;

  late DateTime _now;

  late List<int> _income;
  late List<int> _expenses;

  late Map<String, int> _categoryTotals;

  int _count = 0;
  int _invalid = 0;

  int _unknownIn = 0;
  int _unknownOut = 0;

  bool _dailySummary = false;

  int get _totalDepensesPeriod {
    return _unknownOut +
        _expenses.fold<int>(0, (a, b) => a + b);
  }

  int get _totalRevenusPeriod {
    return _unknownIn +
        _income.fold<int>(0, (a, b) => a + b);
  }


  // ==========================================================
  // INITIALISATION
  // ==========================================================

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


  // ==========================================================
  // NOTIFICATIONS
  // ==========================================================

  Future<void> _checkPendingNotification() async {
    final pending =
    await NotificationManager.hasPendingPopup();

    if (pending && mounted) {
      await NotificationManager.setPendingPopup(false);

      if (!mounted) return;

      NotificationManager.showNotificationPopup(context);
    }
  }


  // ==========================================================
  // CHARGEMENT DES DONNÉES
  // ==========================================================

  Future<void> _loadData() async {
    final id = ++_request;

    try {
      final user = await sl.getCurrentUserUseCase();

      final listSorties = await sl.getSortiesUseCase();

      final listEntrees = await sl.getEntreesUseCase();

      final limits = await BudgetManager.getAllLimits();

      final currency = await CurrencyManager.getCurrency();

      if (!mounted || id != _request) return;

      setState(() {
        _error = null;

        _currentUser = user;
        _allSorties = listSorties;
        _allEntrees = listEntrees;
        _categoryLimits = limits;
        _currencySymbol = currency;
      });
    } catch (e) {
      if (!mounted || id != _request) return;

      setState(() {
        _error =
        'Chargement impossible. Tirez vers le bas pour réessayer.';
      });
    }
  }


  // ==========================================================
  // PRÉPARATION DES DONNÉES
  // ==========================================================

  void _prepare() {
    _now = DateTime.now();

    final n = _selectedPeriod == 'Jour'
        ? 24
        : _selectedPeriod == 'Semaine'
        ? 7
        : DateTime(
      _now.year,
      _now.month + 1,
      0,
    ).day;

    _income = List<int>.filled(n, 0);
    _expenses = List<int>.filled(n, 0);

    _categoryTotals = {};

    _count = 0;
    _invalid = 0;

    _dailySummary = false;

    _unknownIn = 0;
    _unknownOut = 0;

    void record(
        String raw,
        int amount,
        String? message,
        ) {
      final date = _parseDate(raw);

      if (date == null) {
        _invalid++;
        return;
      }

      // Les plafonds restent toujours mensuels.

      if (message != null &&
          _slot(date, _now, 'Mois') != null) {
        final category = BudgetManager.categories.firstWhere(
              (cat) =>
          cat != 'Autre' &&
              message.toLowerCase().contains(
                cat.toLowerCase(),
              ),
          orElse: () => 'Autre',
        );

        _categoryTotals[category] =
            (_categoryTotals[category] ?? 0) + amount;
      }

      final index = _slot(
        date,
        _now,
        _selectedPeriod,
      );

      if (index == null) return;

      // Les opérations sans heure restent dans les totaux.
      // Elles ne sont pas placées artificiellement à minuit.

      if (_selectedPeriod == 'Jour' &&
          !raw.contains(':')) {
        _dailySummary = true;

        if (message == null) {
          _unknownIn += amount;
        } else {
          _unknownOut += amount;
          _count++;
        }

        return;
      }

      if (message == null) {
        _income[index] += amount;
      } else {
        _expenses[index] += amount;
        _count++;
      }
    }

    for (final entree in _allEntrees) {
      record(
        entree.date,
        entree.montant,
        null,
      );
    }

    for (final sortie in _allSorties) {
      record(
        sortie.date,
        sortie.montant,
        sortie.message,
      );
    }
  }


  // ==========================================================
  // FORMATAGE DES DATES
  // ==========================================================

  String _twoDigits(int value) {
    return value.toString().padLeft(2, '0');
  }

  String _shortDate(DateTime date) {
    return '${_twoDigits(date.day)}/${_twoDigits(date.month)}';
  }

  String _fullDate(DateTime date) {
    return '${_shortDate(date)}/${date.year}';
  }

  DateTime get _startOfWeek {
    return DateTime(
      _now.year,
      _now.month,
      _now.day - _now.weekday + 1,
    );
  }

  DateTime get _endOfWeek {
    return DateTime(
      _now.year,
      _now.month,
      _now.day - _now.weekday + 7,
    );
  }

  String get _mainCardTitle {
    if (_selectedPeriod == 'Jour') {
      return 'Dépenses du ${_fullDate(_now)}';
    }

    if (_selectedPeriod == 'Semaine') {
      return 'Dépenses du ${_shortDate(_startOfWeek)} '
          'au ${_fullDate(_endOfWeek)}';
    }

    const months = [
      'Janvier',
      'Février',
      'Mars',
      'Avril',
      'Mai',
      'Juin',
      'Juillet',
      'Août',
      'Septembre',
      'Octobre',
      'Novembre',
      'Décembre',
    ];

    return 'Dépenses de ${months[_now.month - 1]} ${_now.year}';
  }

  String _getPeriodButtonText(String period) {
    if (period == 'Jour') {
      return _fullDate(_now);
    }

    if (period == 'Semaine') {
      return '${_shortDate(_startOfWeek)} - '
          '${_shortDate(_endOfWeek)}';
    }

    const months = [
      'Janv.',
      'Févr.',
      'Mars',
      'Avril',
      'Mai',
      'Juin',
      'Juil.',
      'Août',
      'Sept.',
      'Oct.',
      'Nov.',
      'Déc.',
    ];

    return '${months[_now.month - 1]} ${_now.year}';
  }

  String _formatMoney(int value) {
    return CurrencyManager.formatConverted(
      value,
      _currencySymbol,
    );
  }


  // ==========================================================
  // CONFIGURATION DES PLAFONDS
  // ==========================================================

  Future<void> _showSetLimitsDialog() async {
    const categories = BudgetManager.categories;

    final currency = _currencySymbol;

    final initial = <String, String>{};

    final controllers = <String, TextEditingController>{};

    final enabledMap = <String, bool>{};

    bool saving = false;

    String? error;

    for (final category in categories) {
      final currentBaseLimit =
          _categoryLimits[category] ?? 50000;

      final convertedValue = CurrencyManager.fromBaseFcfa(
        currentBaseLimit,
        currency,
      );

      final textValue = currency == 'FCFA' ||
          currency == 'FG' ||
          currency == '₦'
          ? convertedValue.round().toString()
          : convertedValue.toStringAsFixed(2);

      initial[category] = textValue;

      controllers[category] = TextEditingController(
        text: textValue,
      );

      enabledMap[category] =
          _categoryLimits.containsKey(category);
    }

    final route = DialogRoute<void>(
      context: context,
      barrierDismissible: false,

      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (builderContext, setDialogState) {
            final theme = Theme.of(dialogContext);

            final cardBg = theme.cardColor;

            final textColor = theme.colorScheme.onSurface;

            final subtextColor = textColor.withValues(
              alpha: 0.7,
            );

            Future<void> saveLimits() async {
              if (saving) return;

              final values = <String, int>{};

              // Vérification de tous les champs avant écriture.

              for (final category in categories) {
                if (enabledMap[category] != true) {
                  continue;
                }

                final raw =
                controllers[category]!.text.trim();

                final old = _categoryLimits[category];

                if (old != null &&
                    old > 0 &&
                    raw == initial[category]) {
                  values[category] = old;
                  continue;
                }

                final amount = _amount(raw);

                final base = amount == null
                    ? 0
                    : CurrencyManager.toBaseFcfa(
                  amount,
                  currency,
                );

                if (base <= 0) {
                  setDialogState(() {
                    error =
                    'Montant invalide ou trop petit pour $category.';
                  });

                  return;
                }

                values[category] = base;
              }

              setDialogState(() {
                saving = true;
                error = null;
              });

              try {
                for (final category in categories) {
                  final value = values[category];

                  if (value == null) {
                    await BudgetManager.removeLimit(
                      category,
                    );
                  } else {
                    await BudgetManager.setLimit(
                      category,
                      value,
                    );
                  }
                }
              } catch (e) {
                dataChangeNotifier.notifyDataChanged();

                if (builderContext.mounted) {
                  setDialogState(() {
                    saving = false;

                    error =
                    'Sauvegarde incomplète. Vérifiez les plafonds '
                        'et réessayez.';
                  });
                }

                return;
              }

              if (dialogContext.mounted) {
                Navigator.pop(dialogContext);
              }

              dataChangeNotifier.notifyDataChanged();

              if (!mounted) return;

              if (values.isNotEmpty) {
                await DbDialogs.showSuccess(
                  context,
                  title: 'Plafonds enregistrés !',
                  message:
                  '${values.length} plafond(s) enregistré(s) avec succès.',
                );
              } else {
                await DbDialogs.showSuccess(
                  context,
                  title: 'Plafonds mis à jour !',
                  message:
                  'Tous les plafonds ont été désactivés.',
                );
              }
            }

            return PopScope(
              canPop: !saving,

              child: AbsorbPointer(
                absorbing: saving,

                child: AlertDialog(
                  backgroundColor: cardBg,

                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),

                  title: Row(
                    children: [
                      const Icon(
                        Icons.settings_suggest_rounded,
                        color: AppColors.primaryGreen,
                        size: 26,
                      ),

                      const SizedBox(width: 8),

                      Expanded(
                        child: Text(
                          'Plafonds de dépenses ($currency)',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: textColor,
                          ),
                        ),
                      ),
                    ],
                  ),

                  content: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,

                      crossAxisAlignment:
                      CrossAxisAlignment.start,

                      children: [
                        Text(
                          'Sélectionnez les catégories et indiquez '
                              'leurs plafonds mensuels.',
                          style: TextStyle(
                            fontSize: 12,
                            color: subtextColor,
                          ),
                        ),

                        const SizedBox(height: 10),

                        ...categories.map((category) {
                          final isChecked =
                              enabledMap[category] ?? false;

                          return Container(
                            margin: const EdgeInsets.only(
                              bottom: 8,
                            ),

                            padding: const EdgeInsets.all(8),

                            decoration: BoxDecoration(
                              color: isChecked
                                  ? AppColors.primaryGreen
                                  .withValues(alpha: 0.08)
                                  : cardBg,

                              borderRadius:
                              BorderRadius.circular(14),

                              border: Border.all(
                                color: isChecked
                                    ? AppColors.primaryGreen
                                    : AppColors.border
                                    .withValues(alpha: 0.3),

                                width: isChecked ? 1.5 : 1,
                              ),
                            ),

                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Checkbox(
                                      value: isChecked,

                                      activeColor:
                                      AppColors.primaryGreen,

                                      onChanged: (value) {
                                        setDialogState(() {
                                          enabledMap[category] =
                                              value ?? false;
                                        });
                                      },
                                    ),

                                    Expanded(
                                      child: GestureDetector(
                                        onTap: () {
                                          setDialogState(() {
                                            enabledMap[category] =
                                            !isChecked;
                                          });
                                        },

                                        child: Text(
                                          category,
                                          style: TextStyle(
                                            fontSize: 14,

                                            fontWeight:
                                            FontWeight.bold,

                                            color: isChecked
                                                ? textColor
                                                : subtextColor,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),

                                if (isChecked)
                                  Padding(
                                    padding:
                                    const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 4,
                                    ),

                                    child: TextField(
                                      controller:
                                      controllers[category],

                                      keyboardType:
                                      const TextInputType
                                          .numberWithOptions(
                                        decimal: true,
                                      ),

                                      style: TextStyle(
                                        color: textColor,
                                        fontWeight: FontWeight.bold,
                                      ),

                                      decoration: InputDecoration(
                                        labelText:
                                        'Limite mensuelle',

                                        suffixText: currency,

                                        prefixIcon: const Icon(
                                          Icons.tune_rounded,
                                          color:
                                          AppColors.primaryGreen,
                                          size: 20,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        }),

                        if (error != null)
                          Text(
                            error!,
                            style: TextStyle(
                              color: theme.colorScheme.error,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),

                  actions: [
                    TextButton(
                      onPressed: () {
                        Navigator.pop(dialogContext);
                      },

                      child: const Text('Annuler'),
                    ),

                    ElevatedButton(
                      onPressed: saveLimits,

                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryGreen,
                        foregroundColor: Colors.white,

                        minimumSize: const Size(120, 44),

                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(22),
                        ),
                      ),

                      child: saving
                          ? const SizedBox(
                        width: 20,
                        height: 20,

                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                          : const Text('Enregistrer'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    try {
      await Navigator.of(
        context,
        rootNavigator: true,
      ).push(route);

      await route.completed;
    } finally {
      for (final controller in controllers.values) {
        controller.dispose();
      }
    }
  }


  // ==========================================================
  // INTERFACE PRINCIPALE
  // ==========================================================

  @override
  Widget build(BuildContext context) {
    _prepare();

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadData,

          color: AppColors.primaryGreen,

          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),

            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 6,
            ),

            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: [
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),

                    child: Text(
                      _error!,
                      style: const TextStyle(
                        color: AppColors.accentRed,
                        fontSize: 12,
                      ),
                    ),
                  ),

                if (_invalid > 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),

                    child: Text(
                      '$_invalid opération(s) exclue(s) pour date invalide.',
                      style: const TextStyle(
                        color: Colors.orange,
                        fontSize: 11,
                      ),
                    ),
                  ),

                _buildTopHeader(context),

                const SizedBox(height: 8),

                if (_currentUser.isGuest)
                  _buildGuestBanner(context),

                _buildMainExpenseCard(),

                const SizedBox(height: 8),

                _buildPeriodSelector(context),

                const SizedBox(height: 8),

                _buildChartCard(context),

                const SizedBox(height: 8),

                _buildCategoryBreakdownSection(context),

                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }


  // ==========================================================
  // EN-TÊTE
  // ==========================================================

  Widget _buildTopHeader(BuildContext context) {
    final textColor =
        Theme.of(context).colorScheme.onSurface;

    final subtextColor = textColor.withValues(
      alpha: 0.7,
    );

    return Row(
      children: [
        CircleAvatar(
          radius: 22,

          backgroundColor:
          AppColors.primaryGreen.withValues(alpha: 0.15),

          child: const Text(
            '👩🏽‍💼',
            style: TextStyle(fontSize: 24),
          ),
        ),

        const SizedBox(width: 10),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,

            children: [
              Text(
                'Bonjour ${_currentUser.pseudo} 👋',

                maxLines: 1,

                overflow: TextOverflow.ellipsis,

                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: textColor,
                ),
              ),

              const SizedBox(height: 2),

              Text(
                'Aperçu du solde & dépenses',

                style: TextStyle(
                  fontSize: 12,
                  color: subtextColor,
                ),
              ),
            ],
          ),
        ),

        Container(
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,

            shape: BoxShape.circle,

            border: Border.all(
              color: AppColors.border.withValues(alpha: 0.3),
            ),
          ),

          child: IconButton(
            icon: const Icon(
              Icons.notifications_active_rounded,
              color: AppColors.primaryGreen,
            ),

            tooltip: 'Notifications & Rappel',

            onPressed: () {
              NotificationManager.showNotificationPopup(
                context,
              );
            },
          ),
        ),
      ],
    );
  }


  // ==========================================================
  // BANNIÈRE INVITÉ
  // ==========================================================

  Widget _buildGuestBanner(BuildContext context) {
    final textColor =
        Theme.of(context).colorScheme.onSurface;

    return Container(
      margin: const EdgeInsets.only(bottom: 6),

      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 6,
      ),

      decoration: BoxDecoration(
        color: AppColors.yellowEnergy.withValues(
          alpha: 0.15,
        ),

        borderRadius: BorderRadius.circular(16),

        border: Border.all(
          color: AppColors.yellowEnergy,
        ),
      ),

      child: Row(
        children: [
          const Icon(
            Icons.cloud_off_rounded,
            color: AppColors.primaryGreen,
            size: 22,
          ),

          const SizedBox(width: 8),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: [
                Text(
                  'Mode Hors-ligne (Invité)',

                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: textColor,
                  ),
                ),

                Text(
                  'Créez un compte pour sauvegarder vos données.',

                  style: TextStyle(
                    fontSize: 11,
                    color: textColor.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),

          TextButton(
            onPressed: () {
              Navigator.push(
                context,

                MaterialPageRoute(
                  builder: (context) => const LoginPage(),
                ),
              );
            },

            child: const Text(
              'Connexion',

              style: TextStyle(
                color: AppColors.primaryGreen,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }


  // ==========================================================
  // CARTE PRINCIPALE DES DÉPENSES
  // ==========================================================

  Widget _buildMainExpenseCard() {
    final formattedTotal =
    _formatMoney(_totalDepensesPeriod);

    final formattedIncome =
    _formatMoney(_totalRevenusPeriod);

    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(12),

      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            AppColors.primaryGreen,
            AppColors.darkGreen,
          ],

          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),

        borderRadius: BorderRadius.circular(22),

        boxShadow: [
          BoxShadow(
            color: AppColors.primaryGreen.withValues(
              alpha: 0.25,
            ),

            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _mainCardTitle,

                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),

              const SizedBox(width: 6),

              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),

                decoration: BoxDecoration(
                  color: Colors.white.withValues(
                    alpha: 0.2,
                  ),

                  borderRadius: BorderRadius.circular(12),
                ),

                child: Text(
                  _selectedPeriod,

                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 6),

          FittedBox(
            fit: BoxFit.scaleDown,

            alignment: Alignment.centerLeft,

            child: Text(
              formattedTotal,

              style: const TextStyle(
                color: Colors.white,
                fontSize: 32,
                fontWeight: FontWeight.bold,
                letterSpacing: -0.5,
              ),
            ),
          ),

          if (_currencySymbol != 'FCFA') ...[
            const SizedBox(height: 2),

            const Text(
              '* Montants convertis (approximation)',

              style: TextStyle(
                color: AppColors.yellowEnergy,
                fontSize: 11,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],

          const SizedBox(height: 6),

          Row(
            children: [
              const Icon(
                Icons.account_balance_wallet_outlined,
                color: AppColors.yellowEnergy,
                size: 18,
              ),

              const SizedBox(width: 6),

              Expanded(
                child: Text(
                  '$_count dépense(s) • Revenus +$formattedIncome',

                  style: TextStyle(
                    color: Colors.white.withValues(
                      alpha: 0.9,
                    ),

                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }


  // ==========================================================
  // SÉLECTEUR JOUR / SEMAINE / MOIS
  // ==========================================================

  Widget _buildPeriodSelector(BuildContext context) {
    const periods = [
      'Jour',
      'Semaine',
      'Mois',
    ];

    final textColor =
        Theme.of(context).colorScheme.onSurface;

    return Row(
      children: periods.map((period) {
        final isSelected = _selectedPeriod == period;

        return Expanded(
          child: GestureDetector(
            onTap: () {
              if (_selectedPeriod == period) return;

              setState(() {
                _selectedPeriod = period;
              });
            },

            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),

              margin: const EdgeInsets.symmetric(
                horizontal: 3,
              ),

              padding: const EdgeInsets.symmetric(
                horizontal: 4,
                vertical: 7,
              ),

              decoration: BoxDecoration(
                color: isSelected
                    ? AppColors.primaryGreen
                    : Theme.of(context).cardColor,

                borderRadius: BorderRadius.circular(18),

                border: Border.all(
                  color: isSelected
                      ? AppColors.primaryGreen
                      : AppColors.border.withValues(
                    alpha: 0.3,
                  ),
                ),
              ),

              child: Column(
                children: [
                  Text(
                    period,

                    textAlign: TextAlign.center,

                    style: TextStyle(
                      color: isSelected
                          ? Colors.white
                          : textColor,

                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),

                  const SizedBox(height: 2),

                  FittedBox(
                    fit: BoxFit.scaleDown,

                    child: Text(
                      _getPeriodButtonText(period),

                      textAlign: TextAlign.center,

                      style: TextStyle(
                        color: isSelected
                            ? Colors.white70
                            : textColor.withValues(
                          alpha: 0.6,
                        ),

                        fontSize: 10,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }


  // ==========================================================
  // CARTE DU GRAPHIQUE
  // ==========================================================

  Widget _buildChartCard(BuildContext context) {
    final textColor =
        Theme.of(context).colorScheme.onSurface;

    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(12),

      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,

        borderRadius: BorderRadius.circular(20),

        border: Border.all(
          color: AppColors.border.withValues(
            alpha: 0.3,
          ),
        ),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Graphique des flux '
                      '(${_getPeriodButtonText(_selectedPeriod)})',

                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: textColor,
                  ),
                ),
              ),

              const Icon(
                Icons.bar_chart_rounded,
                color: AppColors.primaryGreen,
                size: 22,
              ),
            ],
          ),

          const SizedBox(height: 6),

          const Wrap(
            spacing: 18,
            runSpacing: 4,

            children: [
              Row(
                mainAxisSize: MainAxisSize.min,

                children: [
                  Icon(
                    Icons.circle,
                    color: AppColors.primaryGreen,
                    size: 10,
                  ),

                  SizedBox(width: 6),

                  Text(
                    'Revenus (+)',

                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryGreen,
                    ),
                  ),
                ],
              ),

              Row(
                mainAxisSize: MainAxisSize.min,

                children: [
                  Icon(
                    Icons.circle,
                    color: AppColors.accentRed,
                    size: 10,
                  ),

                  SizedBox(width: 6),

                  Text(
                    'Dépenses (-)',

                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.accentRed,
                    ),
                  ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 6),

          _buildBars(),
        ],
      ),
    );
  }


  // ==========================================================
  // GRAPHIQUE EN BARRES
  // ==========================================================

  Widget _buildBars() {
    final largest = [
      ..._income,
      ..._expenses,
    ].fold<int>(
      0,
          (a, b) => a > b.abs() ? a : b.abs(),
    );

    final peak = largest == 0 ? 4 : largest;

    final signed = [
      ..._income,
      ..._expenses,
    ].any((value) => value < 0);


    // --------------------------------------------------------
    // LIBELLÉS DE L'AXE X
    // --------------------------------------------------------

    String label(int index) {
      if (_selectedPeriod == 'Jour') {
        return '${index}h';
      }

      if (_selectedPeriod == 'Semaine') {
        const days = [
          'Lun',
          'Mar',
          'Mer',
          'Jeu',
          'Ven',
          'Sam',
          'Dim',
        ];

        return days[index];
      }

      return '${index + 1}';
    }


    // --------------------------------------------------------
    // GRADUATIONS DE L'AXE Y
    // --------------------------------------------------------

    final divisions = peak >= 4 ? 4 : peak;

    final step = (peak + divisions - 1) ~/ divisions;

    final maxValue = step * divisions;

    final ticks = signed
        ? [maxValue, 0, -maxValue]
        : [
      for (int i = divisions; i >= 0; i--)
        i * step,
    ];

    const height = 100.0;

    final zero = signed ? height / 2 : height;

    final ink = Theme.of(context).colorScheme.onSurface;

    double y(int value) {
      return zero - zero * value / maxValue;
    }


    // --------------------------------------------------------
    // CONSTRUCTION D'UNE BARRE
    // --------------------------------------------------------

    Widget bar(
        int value,
        Color color,
        double barWidth,
        ) {
      final barHeight = zero * value.abs() / maxValue;

      return SizedBox(
        width: barWidth,
        height: height,

        child: Stack(
          children: [
            if (value != 0)
              Positioned(
                top: value < 0 ? zero : y(value),

                height: barHeight,

                left: 0,
                right: 0,

                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,

                    borderRadius: BorderRadius.circular(1.5),
                  ),
                ),
              ),
          ],
        ),
      );
    }


    // --------------------------------------------------------
    // AFFICHAGE DU GRAPHIQUE
    // --------------------------------------------------------

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,

      children: [
        if (_dailySummary)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),

            child: Text(
              'Sans heure • Revenus ${_formatMoney(_unknownIn)}'
                  ' · Dépenses ${_formatMoney(_unknownOut)}',

              style: TextStyle(
                fontSize: 10,
                color: ink.withValues(alpha: 0.7),
              ),
            ),
          )
        else if (largest == 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),

            child: Text(
              'Aucun flux sur cette période.',

              style: TextStyle(
                fontSize: 11,
                color: ink.withValues(alpha: 0.65),
              ),
            ),
          ),

        LayoutBuilder(
          builder: (context, box) {

            // Largeur réservée aux montants de l'axe Y.

            final axisWidth = (box.maxWidth * 0.26)
                .clamp(50.0, 94.0)
                .toDouble();

            final availableWidth =
                box.maxWidth - axisWidth;

            if (availableWidth <= 0) {
              return const SizedBox.shrink();
            }

            // Nombre total de colonnes.
            //
            // Jour     = 24 heures
            // Semaine  = 7 jours
            // Mois     = 28, 29, 30 ou 31 jours

            final n = _income.length;

            final slotWidth = availableWidth / n;

            // Largeur automatique.
            // Toutes les barres tiennent dans l'écran.

            final barWidth = (slotWidth * 0.36)
                .clamp(0.0, 8.0)
                .toDouble();


            // ------------------------------------------------
            // REPÈRES DE L'AXE X
            // ------------------------------------------------

            final List<int> marks;

            if (_selectedPeriod == 'Jour') {
              marks = [
                0,
                4,
                8,
                12,
                16,
                20,
                23,
              ];
            } else if (_selectedPeriod == 'Semaine') {
              marks = List<int>.generate(
                7,
                    (index) => index,
              );
            } else {
              marks = [
                0,
                4,
                9,
                14,
                19,
                24,
                n - 1,
              ];
            }


            // ------------------------------------------------
            // POSITIONNEMENT DES LIBELLÉS
            // ------------------------------------------------

            final labelWidth =
            (availableWidth / marks.length)
                .clamp(0.0, 32.0)
                .toDouble();

            final positions = <double>[];

            for (int j = 0; j < marks.length; j++) {
              final x =
                  (marks[j] + 0.5) * slotWidth -
                      labelWidth / 2;

              final min = j == 0
                  ? 0.0
                  : positions.last + labelWidth;

              final max = availableWidth -
                  (marks.length - j) * labelWidth;

              positions.add(
                max <= min
                    ? min
                    : x.clamp(min, max).toDouble(),
              );
            }


            // ------------------------------------------------
            // DESSIN DES AXES ET DES BARRES
            // ------------------------------------------------

            return Padding(
              padding: const EdgeInsets.only(top: 8),

              child: Row(
                crossAxisAlignment:
                CrossAxisAlignment.start,

                children: [

                  // ==========================================
                  // AXE Y : VALEURS MONÉTAIRES
                  // ==========================================

                  SizedBox(
                    width: axisWidth,
                    height: height + 10,

                    child: Stack(
                      clipBehavior: Clip.none,

                      children: [
                        for (final value in ticks)
                          Positioned(
                            top: y(value) - 8,

                            right: 6,
                            left: 0,

                            height: 16,

                            child: FittedBox(
                              alignment:
                              Alignment.centerRight,

                              fit: BoxFit.scaleDown,

                              child: Text(
                                value == 0
                                    ? '0'
                                    : _formatMoney(value),

                                style: TextStyle(
                                  fontSize: 11,

                                  fontWeight:
                                  FontWeight.w500,

                                  color: ink.withValues(
                                    alpha: 0.75,
                                  ),
                                ),
                              ),
                            ),
                          ),

                        // Ligne verticale de l'axe Y.

                        Positioned(
                          right: 0,
                          top: 0,

                          height: height,
                          width: 1,

                          child: ColoredBox(
                            color: ink.withValues(
                              alpha: 0.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),


                  // ==========================================
                  // ZONE DES BARRES
                  // ==========================================

                  Expanded(
                    child: Stack(
                      children: [

                        // Lignes horizontales de la grille.

                        for (final value in ticks)
                          Positioned(
                            top: y(value),

                            left: 0,
                            right: 0,

                            height: 1,

                            child: ColoredBox(
                              color: ink.withValues(
                                alpha: value == 0
                                    ? 0.45
                                    : 0.13,
                              ),
                            ),
                          ),

                        Column(
                          children: [

                            // =================================
                            // BARRES REVENUS ET DÉPENSES
                            // =================================

                            Row(
                              children: [
                                for (int i = 0; i < n; i++)
                                  Expanded(
                                    child: Tooltip(
                                      triggerMode:
                                      TooltipTriggerMode.tap,

                                      showDuration:
                                      const Duration(
                                        seconds: 3,
                                      ),

                                      message:
                                      '${label(i)}\n'
                                          'Revenus : ${_formatMoney(_income[i])}\n'
                                          'Dépenses : ${_formatMoney(_expenses[i])}',

                                      child: ColoredBox(
                                        color:
                                        Colors.transparent,

                                        child: Row(
                                          mainAxisAlignment:
                                          MainAxisAlignment
                                              .center,

                                          children: [

                                            // Barre des revenus.

                                            bar(
                                              _income[i],
                                              AppColors.primaryGreen,
                                              barWidth,
                                            ),

                                            SizedBox(
                                              width:
                                              barWidth * 0.25,
                                            ),

                                            // Barre des dépenses.

                                            bar(
                                              _expenses[i],
                                              AppColors.accentRed,
                                              barWidth,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),


                            // =================================
                            // AXE X
                            // =================================

                            SizedBox(
                              height: 21,

                              child: Stack(
                                children: [

                                  // Petites graduations.

                                  for (final index in marks)
                                    Positioned(
                                      left:
                                      (index + 0.5) *
                                          slotWidth -
                                          0.5,

                                      top: 0,

                                      width: 1,
                                      height: 4,

                                      child: ColoredBox(
                                        color: ink.withValues(
                                          alpha: 0.55,
                                        ),
                                      ),
                                    ),

                                  // Heures ou jours.

                                  for (
                                  int j = 0;
                                  j < marks.length;
                                  j++
                                  )
                                    Positioned(
                                      left: positions[j],

                                      top: 5,

                                      width: labelWidth,
                                      height: 16,

                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,

                                        child: Text(
                                          label(marks[j]),

                                          style: TextStyle(
                                            fontSize: 11,

                                            fontWeight:
                                            FontWeight.w500,

                                            color:
                                            ink.withValues(
                                              alpha: 0.75,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }


  // ==========================================================
  // SECTION DES PLAFONDS MENSUELS
  // ==========================================================

  Widget _buildCategoryBreakdownSection(
      BuildContext context,
      ) {
    final textColor =
        Theme.of(context).colorScheme.onSurface;

    final checkedCategories =
    _categoryLimits.keys.toList();

    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(12),

      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,

        borderRadius: BorderRadius.circular(20),

        border: Border.all(
          color: AppColors.border.withValues(
            alpha: 0.3,
          ),
        ),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Plafonds du mois en cours',

                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                ),
              ),

              const SizedBox(width: 6),

              ElevatedButton.icon(
                onPressed: _showSetLimitsDialog,

                icon: const Icon(
                  Icons.tune_rounded,
                  size: 16,
                ),

                label: const Text(
                  'Définir',
                  style: TextStyle(fontSize: 12),
                ),

                style: ElevatedButton.styleFrom(
                  backgroundColor:
                  AppColors.primaryGreen,

                  foregroundColor: Colors.white,

                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),

                  minimumSize: const Size(0, 36),

                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 6),

          if (checkedCategories.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(
                vertical: 6,
              ),

              child: Center(
                child: Text(
                  'Aucun plafond activé.\n'
                      'Appuyez sur « Définir » pour ajouter vos plafonds.',

                  textAlign: TextAlign.center,

                  style: TextStyle(
                    color: textColor.withValues(
                      alpha: 0.6,
                    ),

                    fontSize: 12,
                  ),
                ),
              ),
            )
          else
            ...checkedCategories.map((category) {
              final spent =
                  _categoryTotals[category] ?? 0;

              return _buildBudgetProgressRow(
                context,
                category,
                spent,
              );
            }),
        ],
      ),
    );
  }


  // ==========================================================
  // BARRES DE PROGRESSION DES PLAFONDS
  // ==========================================================

  Widget _buildBudgetProgressRow(
      BuildContext context,
      String category,
      int spent,
      ) {
    final limit = _categoryLimits[category] ?? 50000;

    final ratio = limit > 0
        ? (spent / limit).clamp(0.0, 1.0).toDouble()
        : 0.0;

    Color barColor = AppColors.primaryGreen;

    if (spent >= limit) {
      barColor = AppColors.accentRed;
    } else if (ratio >= 0.8) {
      barColor = Colors.orange;
    }

    final textColor =
        Theme.of(context).colorScheme.onSurface;

    final formattedSpent = _formatMoney(spent);

    final formattedLimit = _formatMoney(limit);

    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: 4,
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          SizedBox(
            width: double.infinity,

            child: Wrap(
              spacing: 8,
              runSpacing: 2,

              alignment: WrapAlignment.spaceBetween,

              children: [
                Text(
                  category,

                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: textColor,
                  ),
                ),

                Text(
                  '$formattedSpent / $formattedLimit',

                  style: TextStyle(
                    fontSize: 12,

                    color: spent >= limit
                        ? AppColors.accentRed
                        : textColor.withValues(
                      alpha: 0.7,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 5),

          ClipRRect(
            borderRadius: BorderRadius.circular(4),

            child: LinearProgressIndicator(
              value: ratio,

              minHeight: 6,

              backgroundColor: barColor.withValues(
                alpha: 0.15,
              ),

              valueColor:
              AlwaysStoppedAnimation<Color>(
                barColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}