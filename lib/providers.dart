import 'package:flutter/material.dart';

import 'design.dart';
import 'features/region/world_catalog.dart';

const providerLogos = {
  'Orange Money': 'orange',
  'MTN MoMo': 'mtn',
  'Wave': 'wave',
  'Afriland First Bank': 'afriland',
  'BICEC': 'bicec',
  'Ecobank': 'ecobank',
  'General Bank of Cameroon': 'gbc',
  'UBA': 'uba',
  'SCB Cameroun': 'scb',
  'CCA Bank': 'cca',
  'Commercial Bank of Cameroon': 'cbc',
  'BGFIBank Cameroun': 'bgfi',
  'AFG Bank Cameroun': 'afg',
  'Commercial Bank Cameroun': 'cbc',
};

Widget providerMark(String name, {bool bank = false, String? countryCode}) {
  if (name.startsWith(FinancialProvider.cryptoName) ||
      WorldCatalog.instance.providerNamed(name)?.kind == 'crypto') {
    return const IconPlate(Icons.currency_bitcoin);
  }
  final logo =
      providerLogos[name] ??
      WorldCatalog.instance.providerNamed(name, countryCode: countryCode)?.logo;
  if (logo != null) {
    return Container(
      width: 48,
      height: 48,
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(14),
        color: Colors.white,
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(
        'assets/providers/$logo.png',
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
        errorBuilder: (context, error, stackTrace) => Icon(
          bank ? Icons.account_balance_outlined : Icons.payments_outlined,
          color: emerald,
        ),
      ),
    );
  }
  return IconPlate(
    bank || name == 'Banque'
        ? Icons.account_balance_outlined
        : Icons.payments_outlined,
  );
}
