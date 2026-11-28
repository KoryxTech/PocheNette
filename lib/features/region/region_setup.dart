import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import 'world_catalog.dart';

Future<CountryProfile?> chooseCountry(BuildContext context, String current) {
  return showModalBottomSheet<CountryProfile>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _CountryPicker(current: current),
  );
}

class _CountryPicker extends StatefulWidget {
  const _CountryPicker({required this.current});
  final String current;
  @override
  State<_CountryPicker> createState() => _CountryPickerState();
}

class _CountryPickerState extends State<_CountryPicker> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final language = l10n.locale.languageCode;
    String searchKey(String value) {
      const accents = 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿ';
      const plain = 'aaaaaaceeeeiiiinooooouuuuyy';
      var result = value.toLowerCase();
      for (var i = 0; i < accents.length; i++) {
        result = result.replaceAll(accents[i], plain[i]);
      }
      return result;
    }

    final countries = WorldCatalog.instance.countries.where((country) {
      final searchable =
          '${country.code} ${country.names.values.join(' ')} ${country.currencies.join(' ')}'
              .toLowerCase();
      return searchKey(searchable).contains(searchKey(query.trim()));
    }).toList()..sort((a, b) => a.name(language).compareTo(b.name(language)));
    return FractionallySizedBox(
      heightFactor: .9,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              decoration: InputDecoration(
                labelText: l10n.t('Rechercher un pays'),
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: (value) => setState(() => query = value),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: countries.length,
              itemBuilder: (context, index) {
                final country = countries[index];
                return ListTile(
                  leading: Text(
                    country.flag,
                    style: const TextStyle(fontSize: 26),
                  ),
                  title: Text(country.name(language)),
                  subtitle: Text(
                    '${country.code} · ${country.currencies.join(', ')}',
                  ),
                  trailing: country.code == widget.current
                      ? const Icon(Icons.check)
                      : null,
                  onTap: () => Navigator.pop(context, country),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class RegionSetupScreen extends StatefulWidget {
  const RegionSetupScreen({
    super.key,
    required this.countryCode,
    required this.currencyCode,
    required this.onDone,
    this.onRestore,
  });
  final VoidCallback? onRestore;
  final String countryCode;
  final String currencyCode;
  final Future<void> Function(String country, String currency, String language)
  onDone;
  @override
  State<RegionSetupScreen> createState() => _RegionSetupScreenState();
}

class _RegionSetupScreenState extends State<RegionSetupScreen> {
  late String countryCode = widget.countryCode;
  late String currencyCode = widget.currencyCode;
  String? language;
  bool saving = false;
  String? error;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final catalog = WorldCatalog.instance;
    final country = catalog.country(countryCode);
    final selectedLanguage = language ?? l10n.locale.languageCode;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('Bienvenue dans PocheNette'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              l10n.t('Ton pays et ta devise'),
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 24),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Text(country.flag, style: const TextStyle(fontSize: 28)),
              title: Text(l10n.t('Pays de résidence')),
              subtitle: Text(country.name(selectedLanguage)),
              trailing: const Icon(Icons.chevron_right),
              onTap: saving
                  ? null
                  : () async {
                      final selected = await chooseCountry(
                        context,
                        countryCode,
                      );
                      if (selected == null || !mounted) return;
                      setState(() {
                        countryCode = selected.code;
                        currencyCode = selected.currencies.firstOrNull ?? 'USD';
                      });
                    },
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: selectedLanguage,
              decoration: InputDecoration(labelText: l10n.t('Langue')),
              items: [
                for (final locale in L10n.supported)
                  DropdownMenuItem(
                    value: locale.languageCode,
                    child: Text(l10n.languageLabel(locale.languageCode)),
                  ),
              ],
              onChanged: saving
                  ? null
                  : (value) => setState(() => language = value),
            ),
            const SizedBox(height: 20),
            DropdownButtonFormField<String>(
              key: ValueKey(currencyCode),
              initialValue: currencyCode,
              decoration: InputDecoration(
                labelText: l10n.t('Devise principale'),
              ),
              items: catalog.currencies
                  .map(
                    (currency) => DropdownMenuItem(
                      value: currency.code,
                      child: Text(currency.code),
                    ),
                  )
                  .toList(),
              onChanged: saving
                  ? null
                  : (value) => setState(() => currencyCode = value!),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.t(
                'Les banques et services proposés dépendent du pays choisi.',
              ),
            ),
            const SizedBox(height: 28),
            if (widget.onRestore != null)
              TextButton.icon(
                onPressed: saving ? null : widget.onRestore,
                icon: const Icon(Icons.restore),
                label: Text(l10n.t('Restaurer une sauvegarde')),
              ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      setState(() {
                        saving = true;
                        error = null;
                      });
                      try {
                        await widget.onDone(
                          countryCode,
                          currencyCode,
                          selectedLanguage,
                        );
                      } catch (_) {
                        if (mounted) {
                          setState(
                            () => error = l10n.t(
                              'Impossible de sauvegarder les réglages. Réessaie.',
                            ),
                          );
                        }
                      } finally {
                        if (mounted) setState(() => saving = false);
                      }
                    },
              child: Text(l10n.t('Continuer')),
            ),
          ],
        ),
      ),
    );
  }
}
