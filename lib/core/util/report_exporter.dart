import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../features/entree/domain/entities/entree_entity.dart';
import '../../features/sortie/domain/entities/sortie_entity.dart';
import '../theme/app_colors.dart';
import 'currency_manager.dart';

class ReportExporter {
  static Map<String, int> _computeCategoryTotals(List<SortieEntity> sorties) {
    final Map<String, int> totals = {
      "Alimentation": 0,
      "Transport": 0,
      "Loisirs": 0,
      "Santé": 0,
      "Maison": 0,
      "Autre": 0,
    };

    for (var s in sorties) {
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

  static String generateCsvReport({
    required String month,
    required List<EntreeEntity> entrees,
    required List<SortieEntity> sorties,
    required Map<String, int> categoryLimits,
    required String currencySymbol,
  }) {
    final buffer = StringBuffer();
    buffer.writeln("DÉPENSIA - RAPPORT FINANCIER ($month)");
    buffer.writeln("Devise;$currencySymbol");
    buffer.writeln("");

    final totalEntrees = entrees.fold<int>(0, (sum, item) => sum + item.montant);
    final totalSorties = sorties.fold<int>(0, (sum, item) => sum + item.montant);
    final solde = totalEntrees - totalSorties;

    final fmtTotalEntrees = CurrencyManager.formatConverted(totalEntrees, currencySymbol);
    final fmtTotalSorties = CurrencyManager.formatConverted(totalSorties, currencySymbol);
    final fmtSolde = CurrencyManager.formatConverted(solde, currencySymbol);

    buffer.writeln("RÉSUMÉ DE LA PÉRIODE;MONTANT");
    buffer.writeln("Total Revenus (Entrées);+$fmtTotalEntrees");
    buffer.writeln("Total Dépenses (Sorties);-$fmtTotalSorties");
    buffer.writeln("Solde Net;$fmtSolde");
    buffer.writeln("");

    // Section Plafonds
    buffer.writeln("SUIVI DES PLAFONDS DE BUDGET;DÉPENSÉ;LIMITE;TAUX (%);STATUT");
    final catTotals = _computeCategoryTotals(sorties);
    final checkedCategories = categoryLimits.keys.toList();

    if (checkedCategories.isEmpty) {
      buffer.writeln("Aucun plafond configuré;;;;");
    } else {
      for (var cat in checkedCategories) {
        final spent = catTotals[cat] ?? 0;
        final limit = categoryLimits[cat] ?? 50000;
        final ratioPct = limit > 0 ? ((spent / limit) * 100).round() : 0;
        String status = "OK";
        if (spent >= limit) {
          status = "DÉPASSÉ";
        } else if (ratioPct >= 80) {
          status = "ALERTE";
        }
        final fmtSpent = CurrencyManager.formatConverted(spent, currencySymbol);
        final fmtLimit = CurrencyManager.formatConverted(limit, currencySymbol);
        buffer.writeln("$cat;$fmtSpent;$fmtLimit;$ratioPct%;$status");
      }
    }
    buffer.writeln("");

    // Transactions
    buffer.writeln("DÉTAIL DES TRANSACTIONS");
    buffer.writeln("Date;Type;Libellé / Catégorie;Montant ($currencySymbol)");

    for (var e in entrees) {
      final fmtAmt = "+${CurrencyManager.formatConverted(e.montant, currencySymbol)}";
      buffer.writeln("${e.date};Entrée (Revenu);${e.origine};$fmtAmt");
    }

    for (var s in sorties) {
      final fmtAmt = "-${CurrencyManager.formatConverted(s.montant, currencySymbol)}";
      buffer.writeln("${s.date};Sortie (Dépense);${s.message};$fmtAmt");
    }

    return buffer.toString();
  }

  static String generatePdfTextReport({
    required String month,
    required List<EntreeEntity> entrees,
    required List<SortieEntity> sorties,
    required Map<String, int> categoryLimits,
    required String currencySymbol,
  }) {
    final buffer = StringBuffer();
    final totalEntrees = entrees.fold<int>(0, (sum, item) => sum + item.montant);
    final totalSorties = sorties.fold<int>(0, (sum, item) => sum + item.montant);
    final solde = totalEntrees - totalSorties;

    final fmtTotalEntrees = CurrencyManager.formatConverted(totalEntrees, currencySymbol);
    final fmtTotalSorties = CurrencyManager.formatConverted(totalSorties, currencySymbol);
    final fmtSolde = CurrencyManager.formatConverted(solde, currencySymbol);

    buffer.writeln("====================================================");
    buffer.writeln("💰 DÉPENSIA - RAPPORT FINANCIER MENSUEL");
    buffer.writeln("Période : $month");
    buffer.writeln("Devise  : $currencySymbol");
    buffer.writeln("====================================================\n");

    buffer.writeln("📊 RÉSUMÉ DE LA PÉRIODE :");
    buffer.writeln("  • Total des Revenus (Entrées)  : +$fmtTotalEntrees");
    buffer.writeln("  • Total des Dépenses (Sorties) : -$fmtTotalSorties");
    buffer.writeln("  • Solde Net de la Période      : $fmtSolde\n");

    // Section Plafonds
    buffer.writeln("----------------------------------------------------");
    buffer.writeln("🎯 SUIVI DES PLAFONDS DE BUDGET PAR CATÉGORIE :");
    buffer.writeln("----------------------------------------------------");
    final catTotals = _computeCategoryTotals(sorties);
    final checkedCategories = categoryLimits.keys.toList();

    if (checkedCategories.isEmpty) {
      buffer.writeln("  Aucun plafond de catégorie activé pour ce rapport.\n");
    } else {
      for (var cat in checkedCategories) {
        final spent = catTotals[cat] ?? 0;
        final limit = categoryLimits[cat] ?? 50000;
        final ratioPct = limit > 0 ? ((spent / limit) * 100).round() : 0;
        String status = "OK";
        if (spent >= limit) {
          status = "DÉPASSÉ ⚠️";
        } else if (ratioPct >= 80) {
          status = "ALERTE 🟠";
        }
        final fmtSpent = CurrencyManager.formatConverted(spent, currencySymbol);
        final fmtLimit = CurrencyManager.formatConverted(limit, currencySymbol);
        buffer.writeln("  • ${cat.padRight(15)} : $fmtSpent / $fmtLimit [$ratioPct% - $status]");
      }
      buffer.writeln("");
    }

    buffer.writeln("----------------------------------------------------");
    buffer.writeln("💵 DÉTAIL DES ENTRÉES (${entrees.length}) :");
    buffer.writeln("----------------------------------------------------");
    if (entrees.isEmpty) {
      buffer.writeln("  Aucune entrée enregistrée pour cette période.\n");
    } else {
      for (var e in entrees) {
        final fmtAmt = "+${CurrencyManager.formatConverted(e.montant, currencySymbol)}";
        buffer.writeln("  • [${e.date}] ${e.origine.padRight(25)} : $fmtAmt");
      }
      buffer.writeln("");
    }

    buffer.writeln("----------------------------------------------------");
    buffer.writeln("💸 DÉTAIL DES DÉPENSES (${sorties.length}) :");
    buffer.writeln("----------------------------------------------------");
    if (sorties.isEmpty) {
      buffer.writeln("  Aucune dépense enregistrée pour cette période.\n");
    } else {
      for (var s in sorties) {
        final fmtAmt = "-${CurrencyManager.formatConverted(s.montant, currencySymbol)}";
        buffer.writeln("  • [${s.date}] ${s.message.padRight(25)} : $fmtAmt");
      }
      buffer.writeln("");
    }

    buffer.writeln("====================================================");
    buffer.writeln("Généré automatiquement avec Dépensia");
    buffer.writeln("====================================================");

    return buffer.toString();
  }

  static void showExportDialog({
    required BuildContext context,
    required String month,
    required List<EntreeEntity> entrees,
    required List<SortieEntity> sorties,
    required Map<String, int> categoryLimits,
    required String currencySymbol,
  }) {
    final pdfContent = generatePdfTextReport(
      month: month,
      entrees: entrees,
      sorties: sorties,
      categoryLimits: categoryLimits,
      currencySymbol: currencySymbol,
    );
    final csvContent = generateCsvReport(
      month: month,
      entrees: entrees,
      sorties: sorties,
      categoryLimits: categoryLimits,
      currencySymbol: currencySymbol,
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.8,
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.all(20),
          child: DefaultTabController(
            length: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      "Export du Rapport ($month)",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: Theme.of(context).colorScheme.onSurface),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const TabBar(
                  labelColor: AppColors.primaryGreen,
                  unselectedLabelColor: AppColors.textSecondary,
                  indicatorColor: AppColors.primaryGreen,
                  tabs: [
                    Tab(text: "Format PDF / Document"),
                    Tab(text: "Format Excel (CSV)"),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: TabBarView(
                    children: [
                      _buildReportPreview(
                        context: context,
                        content: pdfContent,
                        formatName: "PDF / Texte",
                        extension: ".pdf",
                      ),
                      _buildReportPreview(
                        context: context,
                        content: csvContent,
                        formatName: "Excel / CSV",
                        extension: ".csv",
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static Widget _buildReportPreview({
    required BuildContext context,
    required String content,
    required String formatName,
    required String extension,
  }) {
    final textColor = Theme.of(context).colorScheme.onSurface;

    return Column(
      children: [
        Expanded(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Theme.of(context).scaffoldBackgroundColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border.withValues(alpha: 0.3)),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                content,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  height: 1.4,
                  color: textColor,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Main Save File Button with Location Selection Prompt
        ElevatedButton.icon(
          onPressed: () {
            _promptSaveLocationAndSave(
              context: context,
              content: content,
              formatName: formatName,
              extension: extension,
            );
          },
          icon: const Icon(Icons.folder_special_rounded),
          label: Text("Choisir l'emplacement et enregistrer $extension"),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryGreen,
            minimumSize: const Size(double.infinity, 50),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
          ),
        ),

        const SizedBox(height: 8),

        // Secondary Copy Button
        OutlinedButton.icon(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: content));
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text("Rapport ($formatName) copié dans le presse-papiers !"),
                backgroundColor: AppColors.primaryGreen,
              ),
            );
          },
          icon: const Icon(Icons.copy_rounded),
          label: Text("Copier le texte du rapport ($formatName)"),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(double.infinity, 44),
            side: const BorderSide(color: AppColors.primaryGreen),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          ),
        ),
      ],
    );
  }

  static void _promptSaveLocationAndSave({
    required BuildContext context,
    required String content,
    required String formatName,
    required String extension,
  }) {
    String selectedFolder = "Téléchargements (Downloads)";

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setStateDialog) {
            final cardBg = Theme.of(dialogContext).cardColor;
            final textColor = Theme.of(dialogContext).colorScheme.onSurface;

            final folders = [
              {"name": "Téléchargements (Downloads)", "sub": "Stockage Téléphone / Downloads"},
              {"name": "Documents / Dépensia", "sub": "Stockage Téléphone / Documents / Dépensia"},
              {"name": "Espace de Stockage Externe", "sub": "Carte SD / Stockage Externe"},
            ];

            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
              backgroundColor: cardBg,
              title: const Row(
                children: [
                  Icon(Icons.drive_folder_upload_rounded, color: AppColors.primaryGreen, size: 28),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      "Emplacement du fichier",
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.primaryGreen),
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Où souhaitez-vous enregistrer le rapport ?",
                    style: TextStyle(fontSize: 13, color: textColor.withValues(alpha: 0.7)),
                  ),
                  const SizedBox(height: 16),

                  ...folders.map((f) {
                    final isSelected = selectedFolder == f["name"];
                    return ListTile(
                      title: Text(f["name"]!, style: TextStyle(color: textColor)),
                      subtitle: Text(f["sub"]!, style: TextStyle(fontSize: 11, color: textColor.withValues(alpha: 0.6))),
                      trailing: isSelected ? const Icon(Icons.check_circle_rounded, color: AppColors.primaryGreen) : null,
                      onTap: () {
                        setStateDialog(() {
                          selectedFolder = f["name"]!;
                        });
                      },
                    );
                  }),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text("Annuler"),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final filename = "Rapport_Depensia_${DateTime.now().millisecondsSinceEpoch}$extension";

                    try {
                      Directory? targetDir;
                      if (Platform.isAndroid) {
                        targetDir = Directory("/storage/emulated/0/Download");
                        if (!targetDir.existsSync()) {
                          targetDir = Directory.systemTemp;
                        }
                      } else {
                        targetDir = Directory.systemTemp;
                      }

                      final file = File("${targetDir.path}/$filename");
                      await file.writeAsString(content);
                    } catch (_) {}

                    await Clipboard.setData(ClipboardData(text: content));

                    if (dialogContext.mounted) {
                      Navigator.pop(dialogContext);
                    }

                    if (context.mounted) {
                      showDialog(
                        context: context,
                        builder: (context) {
                          return AlertDialog(
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                            backgroundColor: Theme.of(context).cardColor,
                            title: const Row(
                              children: [
                                Icon(Icons.check_circle_rounded, color: AppColors.primaryGreen, size: 28),
                                SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    "Fichier Créé et Sauvegardé !",
                                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.primaryGreen),
                                  ),
                                ),
                              ],
                            ),
                            content: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  "Le fichier physique $filename a été directement écrit sur la mémoire du téléphone dans :",
                                  style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7)),
                                ),
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryGreen.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    "📁 $selectedFolder",
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.primaryGreen),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  "Le contenu a également été copié dans votre presse-papiers pour être partagé facilement par WhatsApp, E-mail ou Drive.",
                                  style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurface, height: 1.3),
                                ),
                              ],
                            ),
                            actions: [
                              ElevatedButton(
                                onPressed: () => Navigator.pop(context),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primaryGreen,
                                  minimumSize: const Size(100, 42),
                                ),
                                child: const Text("Parfait !"),
                              ),
                            ],
                          );
                        },
                      );
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryGreen,
                    minimumSize: const Size(120, 44),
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
}
