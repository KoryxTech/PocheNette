import '../region/world_catalog.dart';

/// Expand legacy token providers into the common category without merging funds.
/// Wallet IDs, token units and transaction references stay unchanged.
void normalizeCryptoWallets(
  List<Map<String, dynamic>> wallets,
  List<Map<String, dynamic>> charges,
) {
  const name = FinancialProvider.cryptoName;
  const legacy = {'USDT', 'USDC'};
  final crypto = wallets
      .where(
        (row) => legacy.contains(row['provider']) || row['provider'] == name,
      )
      .toList();
  for (final wallet in crypto) {
    if (!legacy.contains(wallet['provider'])) continue;
    final previous = (wallet['bank'] ?? wallet['provider']) as String;
    final base = crypto.length == 1
        ? name
        : '$name · ${wallet['currencyCode']}';
    var label = base;
    var suffix = 1;
    while (wallets.any(
      (other) =>
          !identical(other, wallet) &&
          (other['bank'] ?? other['provider']) == label,
    )) {
      label = '$base (${++suffix})';
    }
    wallet['provider'] = name;
    wallet['providerId'] = 'crypto';
    if (label == name) {
      wallet.remove('bank');
    } else {
      wallet['bank'] = label;
    }
    for (final charge in charges) {
      if (charge['wallet'] == previous) charge['wallet'] = label;
    }
  }
}
