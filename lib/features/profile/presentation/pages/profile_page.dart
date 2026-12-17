import 'package:flutter/material.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/theme_manager.dart';
import '../../../../core/util/budget_manager.dart';
import '../../../../core/util/currency_manager.dart';
import '../../../../core/util/notification_manager.dart';
import '../../../../core/util/security_manager.dart';
import '../../../auth/domain/entities/user_entity.dart';
import '../../../auth/presentation/pages/login_page.dart';
import '../../../auth/presentation/pages/onboarding_page.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  UserEntity _user = UserEntity.guest;
  bool notificationsEnabled = true;
  bool pinSecurityEnabled = false;
  String _currentCurrency = "FCFA";

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final user = await sl.getCurrentUserUseCase();
    final notifState = await NotificationManager.isEnabled();
    final currency = await CurrencyManager.getCurrency();
    final isPin = await SecurityManager.isPinEnabled();

    if (mounted) {
      setState(() {
        _user = user;
        notificationsEnabled = notifState;
        _currentCurrency = currency;
        pinSecurityEnabled = isPin;
      });
    }
  }

  Future<void> _togglePinSecurity(bool val) async {
    if (val) {
      final success = await SecurityManager.showPinDialog(
        context: context,
        title: "Configuration Code PIN",
        isSetup: true,
      );
      if (mounted && success) {
        setState(() => pinSecurityEnabled = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Code PIN activé avec succès !"),
            backgroundColor: AppColors.primaryGreen,
          ),
        );
      }
    } else {
      final success = await SecurityManager.showPinDialog(
        context: context,
        title: "Désactiver le Code PIN",
        isSetup: false,
      );
      if (mounted && success) {
        await SecurityManager.disablePin();
        if (mounted) {
          setState(() => pinSecurityEnabled = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Code PIN désactivé !"),
              backgroundColor: AppColors.primaryGreen,
            ),
          );
        }
      }
    }
  }

  Future<void> _showThemeSelectorDialog() async {
    final current = themeManager.themeMode;
    final cardBg = Theme.of(context).cardColor;
    final textColor = Theme.of(context).colorScheme.onSurface;

    await showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          backgroundColor: cardBg,
          title: Text("Thème d'affichage", style: TextStyle(color: textColor)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text("Thème Clair ☀️", style: TextStyle(color: textColor)),
                trailing: current == ThemeMode.light ? const Icon(Icons.check_circle, color: AppColors.primaryGreen) : null,
                onTap: () {
                  themeManager.setThemeMode(ThemeMode.light);
                  Navigator.pop(context);
                },
              ),
              ListTile(
                title: Text("Thème Sombre 🌙", style: TextStyle(color: textColor)),
                trailing: current == ThemeMode.dark ? const Icon(Icons.check_circle, color: AppColors.primaryGreen) : null,
                onTap: () {
                  themeManager.setThemeMode(ThemeMode.dark);
                  Navigator.pop(context);
                },
              ),
              ListTile(
                title: Text("Système (Automatique) 📱", style: TextStyle(color: textColor)),
                trailing: current == ThemeMode.system ? const Icon(Icons.check_circle, color: AppColors.primaryGreen) : null,
                onTap: () {
                  themeManager.setThemeMode(ThemeMode.system);
                  Navigator.pop(context);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showCurrencySelectorDialog() async {
    String selected = _currentCurrency;
    final cardBg = Theme.of(context).cardColor;
    final textColor = Theme.of(context).colorScheme.onSurface;

    await showDialog(
      context: context,
      builder: (dialogParentContext) {
        return StatefulBuilder(
          builder: (dialogContext, setStateDialog) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              backgroundColor: cardBg,
              title: Text("Devise de l'application", style: TextStyle(color: textColor)),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: CurrencyManager.availableCurrencies.map((c) {
                    final isSelected = selected == c["symbol"];
                    return ListTile(
                      title: Text("${c["name"]} (${c["symbol"]})", style: TextStyle(color: textColor)),
                      trailing: isSelected ? const Icon(Icons.check_circle, color: AppColors.primaryGreen) : null,
                      onTap: () {
                        setStateDialog(() {
                          selected = c["symbol"]!;
                        });
                      },
                    );
                  }).toList(),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text("Annuler"),
                ),
                ElevatedButton(
                  onPressed: () async {
                    if (selected == _currentCurrency) {
                      Navigator.pop(dialogContext);
                      return;
                    }

                    // Show Warning Confirmation Alert Box
                    final bool? confirmChange = await showDialog<bool>(
                      context: context,
                      builder: (context) {
                        return AlertDialog(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                          title: const Row(
                            children: [
                              Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 28),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  "Avertissement de Conversion",
                                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.orange),
                                ),
                              ),
                            ],
                          ),
                          content: Text(
                            "Attention ! Changer la devise en '$selected' convertira automatiquement l'ensemble de vos montants affichés. Cela pourrait engendrer de légères variances d'arrondi sur les nouvelles valeurs des prix (conversion approximative).",
                            style: const TextStyle(fontSize: 13, height: 1.4),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: const Text("Annuler"),
                            ),
                            ElevatedButton(
                              onPressed: () => Navigator.pop(context, true),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryGreen,
                                minimumSize: const Size(120, 42),
                              ),
                              child: const Text("Confirmer"),
                            ),
                          ],
                        );
                      },
                    );

                    if (confirmChange == true) {
                      await CurrencyManager.setCurrency(selected);
                      if (dialogContext.mounted) {
                        Navigator.pop(dialogContext);
                      }
                      if (mounted) {
                        setState(() {
                          _currentCurrency = selected;
                        });
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text("Devise convertie en $selected (Approximation) !"),
                            backgroundColor: AppColors.primaryGreen,
                          ),
                        );
                      }
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryGreen,
                    minimumSize: const Size(100, 44),
                  ),
                  child: const Text("Changer"),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _showBudgetLimitsDialog() async {
    final limits = await BudgetManager.getAllLimits();
    final controllers = <String, TextEditingController>{};

    for (var entry in limits.entries) {
      controllers[entry.key] = TextEditingController(text: entry.value.toString());
    }

    if (!mounted) return;

    final cardBg = Theme.of(context).cardColor;
    final textColor = Theme.of(context).colorScheme.onSurface;

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          backgroundColor: cardBg,
          title: Text("Limites de dépenses par catégorie", style: TextStyle(color: textColor)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: controllers.entries.map((entry) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12.0),
                  child: TextField(
                    controller: entry.value,
                    keyboardType: TextInputType.number,
                    style: TextStyle(color: textColor),
                    decoration: InputDecoration(
                      labelText: "${entry.key} ($_currentCurrency)",
                      suffixText: _currentCurrency,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text("Annuler"),
            ),
            ElevatedButton(
              onPressed: () async {
                for (var entry in controllers.entries) {
                  final val = int.tryParse(entry.value.text.trim()) ?? 30000;
                  await BudgetManager.setLimit(entry.key, val);
                }
                if (dialogContext.mounted) {
                  Navigator.pop(dialogContext);
                }
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text("Limites de budget mises à jour !"),
                      backgroundColor: AppColors.primaryGreen,
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
                minimumSize: const Size(100, 44),
              ),
              child: const Text("Enregistrer"),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cardBg = Theme.of(context).cardColor;
    final textColor = Theme.of(context).colorScheme.onSurface;
    final subtextColor = textColor.withValues(alpha: 0.7);

    return Scaffold(
      appBar: AppBar(
        title: const Text("Paramètres"),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 12.0),
          child: Column(
            children: [
              // 1. User Info Header Box
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.border.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: AppColors.primaryGreen.withValues(alpha: 0.15),
                      child: const Text("👩🏽‍💼", style: TextStyle(fontSize: 28)),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _user.pseudo,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: textColor,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _user.email,
                            style: TextStyle(fontSize: 12, color: subtextColor),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: _user.isGuest
                                  ? AppColors.yellowEnergy.withValues(alpha: 0.2)
                                  : AppColors.primaryGreen.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _user.isGuest ? "Mode Hors-ligne (Invité)" : "Compte Synchronisé",
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: _user.isGuest ? Colors.amber[900] : AppColors.primaryGreen,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // 2. Settings Menu List
              Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.border.withValues(alpha: 0.3)),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: Column(
                    children: [
                      ListTile(
                        leading: Icon(Icons.notifications_active_rounded, color: textColor),
                        title: Text("Rappel quotidien (20:00)", style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: textColor)),
                        subtitle: Text("Rappel pour renseigner vos dépenses", style: TextStyle(fontSize: 11, color: subtextColor)),
                        trailing: Switch(
                          value: notificationsEnabled,
                          activeThumbColor: AppColors.primaryGreen,
                          onChanged: (val) async {
                            setState(() => notificationsEnabled = val);
                            await NotificationManager.setEnabled(val);
                          },
                        ),
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),

                      ListTile(
                        leading: Icon(Icons.lock_outline_rounded, color: textColor),
                        title: Text("Sécurité Code PIN", style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: textColor)),
                        subtitle: Text("Exiger un code PIN à l'accès", style: TextStyle(fontSize: 11, color: subtextColor)),
                        trailing: Switch(
                          value: pinSecurityEnabled,
                          activeThumbColor: AppColors.primaryGreen,
                          onChanged: _togglePinSecurity,
                        ),
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),

                      _buildSettingsTile(
                        context: context,
                        icon: Icons.monetization_on_outlined,
                        title: "Devise de l'application",
                        trailingText: _currentCurrency,
                        onTap: _showCurrencySelectorDialog,
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),

                      _buildSettingsTile(
                        context: context,
                        icon: Icons.tune_rounded,
                        title: "Limites de dépenses par catégorie",
                        onTap: _showBudgetLimitsDialog,
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),

                      _buildSettingsTile(
                        context: context,
                        icon: Icons.contrast_rounded,
                        title: "Thème",
                        trailingText: themeManager.themeMode == ThemeMode.dark
                            ? "Sombre 🌙"
                            : themeManager.themeMode == ThemeMode.light
                                ? "Clair ☀️"
                                : "Système 📱",
                        onTap: _showThemeSelectorDialog,
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),

                      _buildSettingsTile(
                        context: context,
                        icon: Icons.info_outline_rounded,
                        title: "À propos de Dépensia",
                        onTap: () {
                          showDialog(
                            context: context,
                            builder: (context) {
                              final textColor = Theme.of(context).colorScheme.onSurface;
                              final cardBg = Theme.of(context).cardColor;
                              return AlertDialog(
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                                backgroundColor: cardBg,
                                title: Row(
                                  children: [
                                    const Text("💰", style: TextStyle(fontSize: 32)),
                                    const SizedBox(width: 12),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text("Dépensia", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color: textColor)),
                                        Text("Version 1.0.0", style: TextStyle(fontSize: 12, color: textColor.withValues(alpha: 0.6))),
                                      ],
                                    ),
                                  ],
                                ),
                                content: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      "Dépensia est votre allié financier au quotidien. Gérez vos dépenses, vos revenus et vos objectifs d'épargne en toute sécurité et hors-ligne.",
                                      style: TextStyle(fontSize: 13, height: 1.4, color: textColor),
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      "By NTMG • © 2026 Dépensia",
                                      style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: textColor.withValues(alpha: 0.6)),
                                    ),
                                  ],
                                ),
                                actions: [
                                  ElevatedButton(
                                    onPressed: () => Navigator.pop(context),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.primaryGreen,
                                      minimumSize: const Size(100, 42),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(21)),
                                    ),
                                    child: const Text("Fermer"),
                                  ),
                                ],
                              );
                            },
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 24),

              // 3. Login / Logout Action Button
              if (_user.isGuest)
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => const LoginPage()),
                    );
                  },
                  icon: const Icon(Icons.sync_rounded),
                  label: const Text("Créer un compte / Se connecter"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryGreen,
                    minimumSize: const Size(double.infinity, 54),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(27),
                    ),
                  ),
                )
              else
                OutlinedButton.icon(
                  onPressed: () async {
                    final navigator = Navigator.of(context);
                    await sl.logoutUseCase();
                    if (mounted) {
                      navigator.pushAndRemoveUntil(
                        MaterialPageRoute(builder: (context) => const OnboardingPage()),
                        (route) => false,
                      );
                    }
                  },
                  icon: const Icon(Icons.logout_rounded, color: AppColors.accentRed),
                  label: const Text("Se déconnecter", style: TextStyle(color: AppColors.accentRed)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppColors.accentRed),
                    minimumSize: const Size(double.infinity, 54),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(27),
                    ),
                  ),
                ),

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSettingsTile({
    required BuildContext context,
    required IconData icon,
    required String title,
    String? trailingText,
    required VoidCallback onTap,
  }) {
    final textColor = Theme.of(context).colorScheme.onSurface;
    final subtextColor = textColor.withValues(alpha: 0.7);

    return Material(
      color: Colors.transparent,
      child: ListTile(
        leading: Icon(icon, color: textColor),
        title: Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: textColor)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (trailingText != null)
              Text(trailingText, style: const TextStyle(color: AppColors.primaryGreen, fontSize: 13, fontWeight: FontWeight.bold)),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, color: subtextColor),
          ],
        ),
        onTap: onTap,
      ),
    );
  }
}
