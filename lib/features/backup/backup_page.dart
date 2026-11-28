import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../l10n/l10n.dart';
import 'personal_backup.dart';
import 'drive_backups.dart';
import 'package:google_sign_in/google_sign_in.dart';

class BackupPage extends StatefulWidget {
  const BackupPage({
    super.key,
    required this.backup,
    required this.snapshot,
    required this.restore,
  });
  final PersonalBackup backup;
  final Map<String, dynamic> Function() snapshot;
  final Future<void> Function(Map<String, dynamic>) restore;
  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  Map<String, dynamic> status = {};
  bool busy = true;
  bool loadingCopies = false;
  bool _running = false;
  List<DriveBackup> copies = [];
  final recoveryController = TextEditingController();
  String? error;
  @override
  void initState() {
    super.initState();
    widget.backup.health.addListener(updateHealth);
    refresh().then((_) {
      if (mounted && status['provider'] == 'drive') loadCopies();
    });
  }

  void updateHealth() {
    if (mounted) setState(() => status = widget.backup.health.value);
  }

  @override
  void dispose() {
    widget.backup.health.removeListener(updateHealth);
    recoveryController.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    try {
      status = await widget.backup.status();
    } catch (_) {
      error = 'La sauvegarde est indisponible sur cet appareil.';
    }
    if (mounted) setState(() => busy = _running);
  }

  Future<void> run(Future<void> Function() action) async {
    _running = true;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (failure) {
      error = switch (failure) {
        FormatException() => failure.message,
        DriveBackupException(code: 'not-configured') =>
          'Google Drive n’est pas encore activé dans cette version.',
        DriveBackupException(code: 'authorization-required') =>
          'Reconnecte Google Drive pour protéger tes données.',
        DriveBackupException(code: 'not-found') =>
          'Cette sauvegarde a été supprimée. Actualise la liste.',
        GoogleSignInException(code: GoogleSignInExceptionCode.canceled) => null,
        _ =>
          'Impossible de terminer la sauvegarde. Vérifie le dossier et la connexion.',
      };
    } finally {
      _running = false;
      await refresh();
    }
  }

  Future<void> loadCopies() async {
    setState(() => loadingCopies = true);
    try {
      final result = await widget.backup.listDriveBackups();
      if (mounted) setState(() => copies = result);
    } catch (failure) {
      if (mounted) {
        setState(
          () => error =
              failure is DriveBackupException &&
                  failure.code == 'authorization-required'
              ? 'Reconnecte Google Drive pour protéger tes données.'
              : 'Impossible de charger les sauvegardes. Vérifie la connexion.',
        );
      }
    } finally {
      if (mounted) setState(() => loadingCopies = false);
    }
  }

  Future<void> connectDrive() => run(() async {
    if (!await widget.backup.connectDrive()) return;
    copies = [];
    await refresh();
    if (mounted) await loadCopies();
  });

  bool get emptyBudget => [
    'wallets',
    'operations',
    'charges',
    'debts',
    'goals',
  ].every((key) => (widget.snapshot()[key] as List? ?? const []).isEmpty);

  String copyTitle(DriveBackup copy) => DateFormat.yMMMd(
    context.l10n.locale.languageCode,
  ).add_Hm().format(copy.createdAt.toLocal());

  Future<bool> showRecovery() async {
    final key = await widget.backup.recoveryKey();
    if (!mounted) return false;
    var confirmed = false;
    return await showDialog<bool>(
          context: context,
          builder: (context) => StatefulBuilder(
            builder: (context, update) => AlertDialog(
              title: Text(context.l10n.t('Code de récupération')),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      context.l10n.t(
                        'Conserve ce code ailleurs que sur ce téléphone. Il est indispensable pour déchiffrer tes sauvegardes.',
                      ),
                    ),
                    const SizedBox(height: 16),
                    SelectableText(key, textDirection: TextDirection.ltr),
                    TextButton.icon(
                      onPressed: () =>
                          Clipboard.setData(ClipboardData(text: key)),
                      icon: const Icon(Icons.copy),
                      label: Text(context.l10n.t('Copier')),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: confirmed,
                      onChanged: (value) =>
                          update(() => confirmed = value ?? false),
                      title: Text(
                        context.l10n.t(
                          'J’ai conservé mon code de récupération.',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: Text(context.l10n.t('Annuler')),
                ),
                FilledButton(
                  onPressed: confirmed
                      ? () => Navigator.pop(context, true)
                      : null,
                  child: Text(context.l10n.t('Continuer')),
                ),
              ],
            ),
          ),
        ) ??
        false;
  }

  Future<void> restore([DriveBackup? copy]) async {
    final controller = recoveryController;
    controller.clear();
    final key = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.t('Restaurer une sauvegarde')),
        content: TextField(
          controller: controller,
          textDirection: TextDirection.ltr,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: context.l10n.t('Code de récupération'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.t('Annuler')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: Text(
              context.l10n.t(copy == null ? 'Choisir le fichier' : 'Continuer'),
            ),
          ),
        ],
      ),
    );
    if (key == null || !mounted) return;
    await run(() async {
      final snapshot = copy == null
          ? await widget.backup.readBackup(key)
          : await widget.backup.readDriveBackup(copy, key);
      if (snapshot == null || !mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(context.l10n.t('Remplacer les données actuelles ?')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.l10n.t(
                  'Le fichier a été déchiffré et vérifié. La restauration remplacera les données de ce téléphone.',
                ),
              ),
              const SizedBox(height: 12),
              if (copy != null) Text(copyTitle(copy)),
              Text(
                context.l10n.format(
                  '{wallets} portefeuilles · {operations} opérations · {currency}',
                  {
                    'wallets': (snapshot['wallets'] as List).length,
                    'operations': (snapshot['operations'] as List).length,
                    'currency': snapshot['currencyCode'] as String? ?? 'XAF',
                  },
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.l10n.t('Annuler')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.l10n.t('Restaurer')),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      await widget.backup.restoreVerified(snapshot, key, widget.restore);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.t('Données restaurées.'))),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final automatic = status['automatic'] == true;
    final last = status['lastCopyAt'] as String?;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('Sauvegarde personnelle'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            l10n.t(
              'Tes sauvegardes sont chiffrées sur le téléphone. PocheNette ne reçoit aucune donnée.',
            ),
          ),
          const SizedBox(height: 12),
          Text(
            l10n.t(
              'Pour passer d’Android à iPhone ou inversement, utilise le même compte Google et ton code de récupération.',
            ),
          ),
          const SizedBox(height: 16),
          ListTile(
            leading: const Icon(Icons.cloud_outlined),
            title: const Text('Google Drive'),
            subtitle: Text(
              status['provider'] == 'drive'
                  ? status['driveEmail'] as String? ?? ''
                  : l10n.t('Sauvegarde et restauration Android ↔ iPhone'),
            ),
            trailing: status['provider'] == 'drive'
                ? const Icon(Icons.check_circle_outline)
                : const Icon(Icons.chevron_right),
            onTap: busy || loadingCopies ? null : connectDrive,
          ),
          if (status['provider'] == 'drive') ...[
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              children: [
                TextButton.icon(
                  onPressed: busy || loadingCopies ? null : loadCopies,
                  icon: const Icon(Icons.refresh),
                  label: Text(l10n.t('Actualiser les sauvegardes')),
                ),
                TextButton(
                  onPressed: busy || loadingCopies
                      ? null
                      : () => run(() async {
                          await widget.backup.disconnectDrive();
                          copies = [];
                        }),
                  child: Text(l10n.t('Déconnecter')),
                ),
              ],
            ),
            if (loadingCopies) const LinearProgressIndicator(),
            if (!loadingCopies && copies.isEmpty)
              Text(l10n.t('Aucune sauvegarde trouvée sur ce compte Google.')),
            if (copies.isNotEmpty) ...[
              Text(
                l10n.t('Sauvegardes disponibles'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final copy in copies.take(20))
                ListTile(
                  leading: Icon(
                    copy.platform == 'ios'
                        ? Icons.phone_iphone
                        : Icons.phone_android,
                  ),
                  title: Text(copyTitle(copy)),
                  subtitle: Text(
                    '${copy.platform == 'ios'
                        ? 'iPhone'
                        : copy.platform == 'android'
                        ? 'Android'
                        : l10n.t('Autre appareil')} · ${(copy.size / 1024).ceil()} Ko',
                  ),
                  trailing: const Icon(Icons.restore),
                  onTap: busy || loadingCopies ? null : () => restore(copy),
                ),
            ],
          ],
          if (status['provider'] == 'drive' && copies.isNotEmpty && emptyBudget)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                l10n.t(
                  'Une sauvegarde existe. Restaure-la avant d’activer la sauvegarde de ce téléphone.',
                ),
              ),
            ),
          ExpansionTile(
            title: Text(l10n.t('Autres options de sauvegarde')),
            children: [
              ListTile(
                leading: const Icon(Icons.folder_outlined),
                title: Text(
                  l10n.t('Dossier iCloud Drive ou autre fournisseur'),
                ),
                subtitle: Text(
                  status['provider'] == 'drive'
                      ? l10n.t('Google Drive est sélectionné')
                      : status['folderName'] as String? ??
                            l10n.t('Choisir un dossier cloud'),
                ),
                onTap: busy
                    ? null
                    : () => run(() async {
                        await widget.backup.chooseFolder();
                        copies = [];
                      }),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  l10n.t(
                    'Choisis un dossier synchronisé dans le cloud. Un dossier uniquement sur ce téléphone ne permet pas de récupérer les données si tu le perds.',
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: busy
                    ? null
                    : () => run(() async {
                        if (await showRecovery()) {
                          await widget.backup.export(widget.snapshot());
                        }
                      }),
                icon: const Icon(Icons.file_upload_outlined),
                label: Text(l10n.t('Exporter un fichier chiffré')),
              ),
              OutlinedButton.icon(
                onPressed: busy ? null : () => restore(),
                icon: const Icon(Icons.folder_open_outlined),
                label: Text(l10n.t('Restaurer depuis un fichier')),
              ),
            ],
          ),
          SwitchListTile(
            title: Text(l10n.t('Sauvegarde automatique quotidienne')),
            subtitle: Text(
              l10n.t(
                'Après tes modifications et en arrière-plan selon les possibilités du téléphone. Google Drive conserve 7 copies par appareil.',
              ),
            ),
            value: automatic,
            onChanged:
                busy ||
                    loadingCopies ||
                    status['provider'] == 'drive' &&
                        copies.isNotEmpty &&
                        emptyBudget
                ? null
                : (enabled) => run(() async {
                    if (enabled) {
                      if (status['provider'] != 'drive' &&
                          status['folderName'] == null) {
                        if (!await widget.backup.connectDrive()) return;
                        await refresh();
                        await loadCopies();
                        if (copies.isNotEmpty && emptyBudget) return;
                      }
                      if (!await showRecovery()) return;
                    }
                    await widget.backup.setAutomatic(enabled);
                    if (enabled) {
                      await widget.backup.save(widget.snapshot());
                      if (status['provider'] == 'drive') await loadCopies();
                    }
                  }),
          ),
          if (last != null)
            ListTile(
              title: Text(l10n.t('Dernière copie enregistrée')),
              subtitle: Text(
                DateTime.tryParse(last) == null
                    ? last
                    : DateFormat.yMMMd(
                        l10n.locale.languageCode,
                      ).add_Hm().format(DateTime.parse(last).toLocal()),
              ),
            ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed:
                busy ||
                    loadingCopies ||
                    status['provider'] != 'drive' &&
                        status['folderName'] == null ||
                    status['provider'] == 'drive' &&
                        copies.isNotEmpty &&
                        emptyBudget
                ? null
                : () => run(() async {
                    if (await showRecovery()) {
                      await widget.backup.save(widget.snapshot());
                      if (status['provider'] == 'drive') await loadCopies();
                    }
                  }),
            icon: const Icon(Icons.backup_outlined),
            label: Text(l10n.t('Sauvegarder maintenant')),
          ),
          if (busy) const LinearProgressIndicator(),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                l10n.t(error!),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (status['lastError'] is String)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                l10n.t(
                  PersonalBackup.issue(status) ??
                      'La sauvegarde a échoué. Tes données sont toujours sur ce téléphone.',
                ),
              ),
            ),
        ],
      ),
    );
  }
}
