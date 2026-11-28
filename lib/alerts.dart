import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'l10n/l10n.dart';

final notifications = FlutterLocalNotificationsPlugin();

bool notificationsReady = false;

Future<void> setupNotifications({bool requestPermission = false}) async {
  try {
    if (!notificationsReady) {
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwin = DarwinInitializationSettings();
      await notifications.initialize(
        const InitializationSettings(android: android, iOS: darwin),
      );
      notificationsReady = true;
    }
    if (!requestPermission) return;
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      await notifications
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    } else {
      await notifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
    }
  } catch (_) {
    // Plugin absent en tests / plateformes non supportées.
  }
}

String _groupFcfa(int amount) => amount.toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => ' ',
);

Future<void> notifyThreshold(
  int amount, {
  L10n? l10n,
  String Function(int)? formatMoney,
}) async {
  try {
    final copy = l10n ?? const L10n(Locale('fr'));
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'thresholds',
        copy.t('Seuils de solde'),
        channelDescription: copy.t(
          'Alertes quand le solde passe sous ton seuil',
        ),
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: const DarwinNotificationDetails(),
    );
    final body = copy.format('Ton solde total est sous {amount}.', {
      'amount': formatMoney?.call(amount) ?? '${_groupFcfa(amount)} FCFA',
    });
    await notifications.show(41, copy.t('Solde bas'), body, details);
  } catch (_) {}
}

Future<void> notifyChargeDue(
  String name,
  int amount, {
  L10n? l10n,
  String Function(int)? formatMoney,
}) async {
  try {
    final copy = l10n ?? const L10n(Locale('fr'));
    final label = l10n?.t(name) ?? name;
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'charges',
        copy.t('Échéances'),
        channelDescription: copy.t('Rappels de charges à régler'),
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
      iOS: const DarwinNotificationDetails(),
    );
    await notifications.show(
      42,
      copy.t('Échéance du jour'),
      '$label · ${formatMoney?.call(amount) ?? '${_groupFcfa(amount)} FCFA'}',
      details,
    );
  } catch (_) {}
}

Future<void> notifyDebtDue({
  required String person,
  required int amount,
  required bool isReceivable,
  L10n? l10n,
  String Function(int)? formatMoney,
}) async {
  try {
    final copy = l10n ?? const L10n(Locale('fr'));
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'debts',
        copy.t('Dettes et créances'),
        channelDescription: copy.t('Rappels de dettes et créances à échéance'),
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
      iOS: const DarwinNotificationDetails(),
    );
    final title = isReceivable
        ? copy.t('Créance à encaisser')
        : copy.t('Dette à rembourser');
    final verb = isReceivable ? copy.t('dû par') : copy.t('dû à');
    await notifications.show(
      isReceivable ? 44 : 43,
      title,
      '$verb $person · ${formatMoney?.call(amount) ?? '${_groupFcfa(amount)} FCFA'}',
      details,
    );
  } catch (_) {}
}

class ThresholdBanner extends StatelessWidget {
  const ThresholdBanner({
    super.key,
    required this.total,
    required this.threshold,
  });

  final int total;
  final int threshold;

  @override
  Widget build(BuildContext context) {
    if (total >= threshold) return const SizedBox.shrink();
    final l10n = context.l10n;
    return Card(
      color: const Color(0xffffe4e8),
      child: ListTile(
        leading: const Icon(
          Icons.warning_amber_rounded,
          color: Color(0xffd81c50),
        ),
        title: Text(
          l10n.t('Solde sous ton seuil'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text(
          l10n.format('Total {total} FCFA · seuil {threshold} FCFA', {
            'total': _groupFcfa(total),
            'threshold': _groupFcfa(threshold),
          }),
        ),
      ),
    );
  }
}
