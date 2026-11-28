import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// UI copy. French source strings are keys; English is looked up.
/// Stored data keys (types, categories, providers) stay French.
class L10n {
  const L10n(this.locale);

  final Locale locale;

  static const supported = <Locale>[
    Locale('fr'),
    Locale('en'),
    Locale('es'),
    Locale('pt'),
    Locale('ar'),
    Locale('sw'),
  ];

  static final Map<String, Map<String, String>> translations = {};

  bool get isEnglish => locale.languageCode == 'en';

  static L10n of(BuildContext context) {
    final value = Localizations.of<L10n>(context, L10n);
    assert(value != null, 'L10n not found in context');
    return value!;
  }

  /// Translate a French UI/source string for display.
  String t(String source) {
    if (locale.languageCode == 'fr') return source;
    return translations[locale.languageCode]?[source] ?? _en[source] ?? source;
  }

  String format(String source, Map<String, Object> values) {
    var result = t(source);
    for (final entry in values.entries) {
      result = result.replaceAll('{${entry.key}}', entry.value.toString());
    }
    return result;
  }

  String month(int monthIndex1to12) {
    const fr = [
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
    return t(fr[monthIndex1to12 - 1]);
  }

  List<String> get periods => [
    t('Jour'),
    t('Semaine'),
    t('Mois'),
    t('Année'),
    t('Tous'),
  ];

  List<String> get navLabels => [
    t('Accueil'),
    t('Poches'),
    t('Charges'),
    t('Épargne'),
    t('Réglages'),
  ];

  List<String> get tabTitles => [
    t('Accueil'),
    t('Portefeuilles'),
    t('Charges'),
    t('Épargne'),
    t('Réglages'),
  ];

  List<String> get weekdayLetters => switch (locale.languageCode) {
    'en' => const ['S', 'M', 'T', 'W', 'T', 'F', 'S'],
    'es' => const ['D', 'L', 'M', 'X', 'J', 'V', 'S'],
    'pt' => const ['D', 'S', 'T', 'Q', 'Q', 'S', 'S'],
    'ar' => const ['ح', 'ن', 'ث', 'ر', 'خ', 'ج', 'س'],
    'sw' => const ['Jp', 'Jt', 'Jn', 'Jt', 'Al', 'Ij', 'Jm'],
    _ => const ['D', 'L', 'M', 'M', 'J', 'V', 'S'],
  };

  String languageName(String code) => switch (code) {
    'fr' => 'Français',
    'en' => 'English',
    'es' => 'Español',
    'pt' => 'Português',
    'ar' => 'العربية',
    'sw' => 'Kiswahili',
    _ => code,
  };

  String languageFlag(String code) => switch (code) {
    'fr' => '🇫🇷',
    'en' => '🇬🇧',
    'es' => '🇪🇸',
    'pt' => '🇵🇹',
    'ar' => '🇸🇦',
    'sw' => '🇹🇿',
    _ => '🌐',
  };
  String languageLabel(String code) =>
      '${languageFlag(code)} ${languageName(code)}';

  static const Map<String, String> _en = {
    'Choisis le type de portefeuille et ton établissement, puis saisis le solde dans la devise de ton budget.':
        'Choose your wallet type and provider, then enter the balance in your budget currency.',
    'Au Cameroun, en XAF sur Android, active les reçus Orange Money et MTN MoMo dans Réglages. Pour les autres services, saisis tes opérations.':
        'In Cameroon, with XAF on Android, enable Orange Money and MTN MoMo receipts in Settings. Enter transactions manually for other services.',
    'La lecture des reçus Orange Money et MTN MoMo est disponible au Cameroun, en XAF sur Android. Elle se configure dans Réglages.':
        'Orange Money and MTN MoMo receipt reading is available in Cameroon, with XAF on Android. Enable it in Settings.',
    'Bienvenue dans PocheNette': 'Welcome to PocheNette',
    'Ton pays et ta devise': 'Your country and currency',
    'Pays de résidence': 'Country of residence',
    'Rechercher un pays': 'Search countries',
    'Les banques et services proposés dépendent du pays choisi.':
        'Suggested banks and payment services depend on your country.',
    'Impossible de sauvegarder les réglages. Réessaie.':
        'Could not save your settings. Try again.',
    'Montant invalide pour cette devise': 'Invalid amount for this currency',
    'Autre portefeuille': 'Other wallet',
    'Nom du portefeuille': 'Wallet name',
    'Saisir le nom du service': 'Enter the service name',
    'Saisie manuelle': 'Manual entry',
    'La lecture des reçus est disponible pour le Cameroun en XAF.':
        'Receipt reading is available for Cameroon in XAF.',
    'La devise des données existantes est conservée. Le changement de pays adapte les services proposés.':
        'Your existing data keeps its currency. Changing country updates the suggested services.',
    'Retrouve tes espèces, comptes bancaires et services de paiement dans un budget adapté à ton pays.':
        'Track cash, bank accounts and payment services in a budget tailored to your country.',

    'Portefeuille source': 'Source wallet',
    'Source non renseignée': 'Source not recorded',
    'Épargne automatique': 'Automatic savings',
    'Configurer l’épargne automatique': 'Set up automatic savings',
    'Objectif atteint': 'Goal reached',
    'Pourcentage du revenu': 'Percentage of income',
    'À chaque revenu de cette catégorie, la part est réservée dans le portefeuille crédité. Saisis 0 pour désactiver.':
        'For each income entry in this category, a share is reserved in the receiving wallet. Enter 0 to turn it off.',
    'Entre un pourcentage entre 0 et 100.':
        'Enter a percentage between 0 and 100.',
    'Crée un portefeuille avant de verser de l’argent.':
        'Create a wallet before adding a deposit.',
    'Le montant dépasse ce qu’il reste à épargner.':
        'The amount exceeds what remains to save.',
    'Le solde disponible de ce portefeuille est insuffisant.':
        'This wallet has insufficient available funds.',
    'Supprimer cet objectif libère les montants réservés dans les portefeuilles sources.':
        'Deleting this goal releases the amounts reserved in the source wallets.',
    'Loyer perçu': 'Rental income',
    'Ouvre la carte, choisis le portefeuille source et saisis le montant à réserver.':
        'Open the card, choose the source wallet, and enter the amount to set aside.',
    'Configure l’épargne automatique': 'Set up automatic savings',
    'Choisis une catégorie de revenu et le pourcentage à mettre de côté à chaque entrée, jusqu’à la cible.':
        'Choose an income category and the percentage to set aside from each entry until you reach the goal.',
    'Total mis de côté': 'Total saved',
    'Objectif total': 'Combined target',
    'Crée un projet pour commencer à mettre de côté.':
        'Create a goal to start setting money aside.',
    'Cible': 'Target',
    'à épargner': 'left to save',
    'Historique des versements': 'Deposit history',
    'Aucun versement': 'No deposits yet',
    'Objectif': 'Goal',
    'Source': 'Source',
    'Inconnu': 'Unknown',
    'Abonnement sport': 'Gym membership',
    'Accueil': 'Home',
    'Accès aux SMS refusé. La saisie manuelle reste disponible.':
        'SMS access denied. Manual entry remains available.',
    'Acompte': 'Advance',
    'Acompte / avance': 'Advance / deposit',
    'Ajouter dette / créance': 'Add debt / receivable',
    'Ajoute ce que tu dois ou ce qu’on te doit. À l’échéance, valide le paiement ou l’encaissement et choisis le portefeuille : le solde se met à jour automatiquement.':
        'Add what you owe or what you are owed. When due, confirm payment or receipt and pick the wallet: the balance updates automatically.',
    'Aucune créance': 'No receivable',
    'Aucune créance ouverte': 'No open receivable',
    'Aucune dette': 'No debt',
    'Aucune dette ouverte': 'No open debt',
    'À encaisser': 'To collect',
    'À rembourser': 'To repay',
    'En attente': 'Pending',
    'Encaisser': 'Collect',
    'En retard': 'Overdue',
    'Payer': 'Pay',
    'Réglé': 'Settled',
    'Actif': 'On',
    'Active d’abord un code PIN.': 'Enable a PIN first.',
    'Active la lecture des reçus Mobile Money si tu veux. Tout reste sur cet appareil : pas de compte, pas d’abonnement.':
        'Optionally read Mobile Money receipts. Everything stays on this device: no account, no subscription.',
    'Active la lecture des SMS dans Réglages pour mettre à jour tes soldes Mobile Money à partir des nouveaux reçus reconnus.':
        'Enable SMS reading in Settings to update Mobile Money balances from newly recognized receipts.',
    'Active la lecture et accepte la demande Android. PocheNette lit les nouveaux reçus des portefeuilles Mobile Money déjà créés.':
        'Enable reading and accept the Android prompt. PocheNette reads new receipts for Mobile Money wallets you already created.',
    'Actualise avec les reçus': 'Refresh with receipts',
    'Actualiser les soldes': 'Refresh balances',
    'Adapte tes catégories': 'Tune your categories',
    'Agriculture': 'Farming',
    'Agriculture / vente': 'Farming / sales',
    'Ajoute tes espèces, un compte bancaire ou un compte Mobile Money.':
        'Add cash, a bank account or a Mobile Money account.',
    'Ajoute un abonnement ou une échéance pour l’inclure dans ton budget.':
        'Add a subscription or due date to include it in your budget.',
    'Ajoute un portefeuille': 'Add a wallet',
    'Ajoute un versement': 'Add a deposit',
    'Ajoute une charge pour la voir ici.': 'Add a bill to see it here.',
    'Ajoute une échéance': 'Add a due date',
    'Ajouter la dépense': 'Add expense',
    'Ajouter le revenu': 'Add income',
    'Ajouter un portefeuille': 'Add a wallet',
    'Ajouter un versement': 'Add a deposit',
    'Ajouter une catégorie': 'Add a category',
    'Ajouter une charge': 'Add a bill',
    'Alerte sous': 'Alert under',
    'Alertes': 'Alerts',
    'Alertes quand le solde passe sous ton seuil':
        'Alerts when balance goes under your threshold',
    'Anciennement Banque Atlantique Cameroun':
        'Formerly Banque Atlantique Cameroun',
    'Anciennement Société Générale Cameroun':
        'Formerly Société Générale Cameroun',
    'Annuelle': 'Yearly',
    'Annuler': 'Cancel',
    'Année': 'Year',
    'Août': 'August',
    'Argent liquide': 'Cash on hand',
    'Ass. auto': 'Car ins.',
    'Ass. moto': 'Bike ins.',
    'Assurance moto': 'Motorbike insurance',
    'Assurance véhicule': 'Car insurance',
    'Aucun code USSD configuré.': 'No USSD code configured.',
    'Aucun nouveau reçu reconnu.': 'No new receipt recognized.',
    'Aucun objectif d’épargne': 'No savings goals',
    'Aucun portefeuille': 'No wallets',
    'Aucun verrouillage pour l’instant': 'No lock yet',
    'Aucune biométrie configurée sur cet appareil.':
        'No biometrics set up on this device.',
    'Aucune charge prévue': 'No bills scheduled',
    'Aucune opération': 'No transactions',
    'Autorise la lecture des SMS dans les réglages Android.':
        'Allow SMS access in Android settings.',
    'Autorise les SMS': 'Allow SMS',
    'Autre': 'Other',
    'Autre banque': 'Other bank',
    'Autre charge': 'Other bill',
    'Autre dépense': 'Other expense',
    'Autre revenu': 'Other income',
    'Autres': 'Other',
    'Avril': 'April',
    'Banque': 'Bank',
    'Biométrie': 'Biometrics',
    'Biométrie activée.': 'Biometrics enabled.',
    'Biométrie annulée — utilise ton code':
        'Biometrics canceled — use your PIN',
    'Biométrie désactivée.': 'Biometrics disabled.',
    'Biométrie non validée.': 'Biometrics not verified.',
    'biométrie on': 'biometrics on',
    'Business': 'Business',
    'Business / vente': 'Business / sales',
    'Cadeau': 'Gift',
    'Cadeau reçu': 'Gift received',
    'Cadeaux': 'Gifts',
    'Calendrier des échéances': 'Due-date calendar',
    'Canal+': 'Canal+',
    'Canal+ / TV': 'Canal+ / TV',
    'Carburant': 'Fuel',
    'Catégorie': 'Category',
    'Catégories': 'Categories',
    'Catégories suivies': 'Tracked categories',
    'Ce mois-ci': 'This month',
    'Ce nom est déjà utilisé. Choisis un autre nom.':
        'This name is already used. Choose another.',
    'Ce que l’on te doit reste hors solde jusqu’à encaissement.':
        'What you are owed stays out of balance until collected.',
    'Centralise Orange Money, MTN MoMo, Wave, espèces et banques. Suis ton solde total en FCFA sans quitter ton téléphone.':
        'Bring together Orange Money, MTN MoMo, Wave, cash and banks. Track your total balance in FCFA without leaving your phone.',
    'Champ requis': 'Required field',
    'Changer le code PIN': 'Change PIN',
    'Charger': 'Load',
    'Charger le jeu de démo': 'Load demo data',
    'Cela remplace portefeuilles, opérations, charges, dettes et épargne par un exemple complet.':
        'This replaces wallets, transactions, bills, debts and savings with a full sample.',
    'Charges': 'Bills',
    'Charges à régler ce mois-ci': 'Bills due this month',
    'Choisir la date d’échéance': 'Choose the due date',
    'Choisir la prochaine échéance': 'Choose the next due date',
    'Choisir ta banque · Saisie manuelle': 'Choose your bank · Manual entry',
    'Choisir une banque': 'Choose a bank',
    'Choisis 4 chiffres pour protéger PocheNette.':
        'Choose 4 digits to protect PocheNette.',
    'Choisis deux portefeuilles différents.': 'Choose two different wallets.',
    'Choisis le type de portefeuille. Pour un compte bancaire, sélectionne ta banque, puis saisis le solde actuel en FCFA.':
        'Choose the wallet type. For a bank account, pick your bank, then enter the current balance in FCFA.',
    'Choisis une période': 'Pick a period',
    'Cible en FCFA': 'Target in FCFA',
    'Code': 'Code',
    'Code actuel': 'Current PIN',
    'Code incorrect': 'Incorrect PIN',
    'Code incorrect.': 'Incorrect PIN.',
    'Code mis à jour.': 'PIN updated.',
    'Code PIN actif': 'PIN enabled',
    'Code USSD': 'USSD code',
    'Codes USSD': 'USSD codes',
    'Commencer': 'Get started',
    'Composer': 'Dial',
    'Compris': 'Got it',
    'Compte bancaire': 'Bank account',
    'Comptes et budget': 'Accounts & budget',
    'Configurer PocheNette': 'Set up PocheNette',
    'Confirme ton code': 'Confirm your PIN',
    'Confirme ton code pour retirer la protection.':
        'Confirm your PIN to remove protection.',
    'Consulte son historique': 'Open its history',
    'Continuer': 'Continue',
    'Cotisation tontine': 'Tontine contribution',
    'Crédit': 'Credit',
    'Crédit téléphone': 'Phone credit',
    'Créance (on me doit)': 'Receivable (owed to me)',
    'Créance encaissée — solde actualisé.':
        'Receivable collected — balance updated.',
    'Créances (on me doit)': 'Receivables (owed to me)',
    'Créances à recevoir': 'Receivables due',
    'Créances en attente': 'Pending receivables',
    'Crée ton code': 'Create your PIN',
    'Crée un projet et note tes versements au fil du temps.':
        'Create a project and log deposits over time.',
    'Cérémonie': 'Ceremony',
    'Cérémonie / deuil': 'Ceremony / funeral',
    'Date': 'Date',
    'de charges à régler': 'in bills due',
    'Depuis': 'From',
    'Dernières opérations': 'Recent transactions',
    'Dettes (je dois)': 'Debts (I owe)',
    'Dette (je dois)': 'Debt (I owe)',
    'Dette remboursée — solde actualisé.': 'Debt repaid — balance updated.',
    'Devise principale': 'Main currency',
    'Domestique': 'House help',
    'Domestique / boy': 'House help',
    'Donne un nom au projet et indique le montant à atteindre.':
        'Name the project and set the amount to reach.',
    'Données sur cet appareil': 'Data on this device',
    'Décembre': 'December',
    'Définir un code PIN': 'Set a PIN',
    'Déjà ajoutée': 'Already added',
    'Dépense': 'Expense',
    'dépenses': 'expenses',
    'Déplace de l’argent entre tes poches.': 'Move money between your pockets.',
    'Désactiver le verrouillage': 'Disable lock',
    'Désactivé': 'Disabled',
    'Détails': 'Details',
    'Déverrouille PocheNette avec ta biométrie':
        'Unlock PocheNette with biometrics',
    'Eau': 'Water',
    'Eau (Camwater)': 'Water (Camwater)',
    'Eau Camwater': 'Camwater',
    'Effacer': 'Delete',
    'Empreinte ou visage': 'Fingerprint or face',
    'ENEO': 'ENEO',
    'English': 'English',
    'Encaissement créance': 'Receivable collection',
    'Encaisser la créance': 'Collect receivable',
    'Enregistre ce que tu dois pour le réserver dans ton disponible.':
        'Record what you owe to reserve it from available funds.',
    'Enregistre un mouvement': 'Log a movement',
    'Enregistrer': 'Save',
    'Entre ton code pour continuer': 'Enter your PIN to continue',
    'Entre ton code pour continuer.': 'Enter your PIN to continue.',
    'Entre un montant supérieur à zéro.': 'Enter an amount greater than zero.',
    'Entre un objectif supérieur à zéro.': 'Enter a goal greater than zero.',
    'Entrées': 'In',
    'Espèces': 'Cash',
    'Ex. tontine, maquis, salaire…': 'e.g. tontine, maquis, salary…',
    'Famille': 'Family',
    'Fermer': 'Close',
    'Fibre': 'Fiber',
    'Fixe une cible': 'Set a target',
    'Frais de scolarité': 'School fees',
    'Franc CFA d’Afrique centrale': 'Central African CFA franc',
    'Français': 'French',
    'Freelance': 'Freelance',
    'Freelance / prestation': 'Freelance / service',
    'Fréquence': 'Frequency',
    'Février': 'February',
    'Gardien': 'Guard',
    'Gardiennage': 'Security guard',
    'Guide rapide': 'Quick guide',
    'Gère dettes et créances': 'Manage debts and receivables',
    'Gérer l’échéance': 'Manage due date',
    'Habillage': 'Clothing',
    'Historique': 'History',
    'Il faut au moins deux portefeuilles pour un transfert.':
        'You need at least two wallets for a transfer.',
    'Impossible de charger les données.': 'Could not load data.',
    'Indique le nom de la personne.': 'Enter the person’s name.',
    'Jeu de démo': 'Demo data',
    'Jeu de démo chargé.': 'Demo data loaded.',
    'Impossible d’activer la lecture des SMS.': 'Could not enable SMS reading.',
    'Impossible d’enregistrer la modification.': 'Could not save the change.',
    'Impossible d’enregistrer le code.': 'Could not save the PIN.',
    'Impossible d’enregistrer le nouveau code.': 'Could not save the new PIN.',
    'Impossible d’ouvrir le composeur.': 'Could not open the dialer.',
    'Indisponible sur iOS. Utilise la saisie manuelle des soldes.':
        'Unavailable on iOS. Enter balances manually.',
    'Internet': 'Internet',
    'Internet / data': 'Internet / data',
    'Internet / fibre': 'Internet / fiber',
    'Janvier': 'January',
    'Jour': 'Day',
    'Juillet': 'July',
    'Juin': 'June',
    'La lecture des SMS a échoué.': 'SMS reading failed.',
    'La lecture SMS n’est pas disponible sur iOS. Utilise la saisie manuelle.':
        'SMS reading is not available on iOS. Use manual entry.',
    'La roue répartit les dépenses par catégorie. Touche une catégorie pour filtrer l’historique.':
        'The ring splits expenses by category. Tap a category to filter history.',
    'Langue': 'Language',
    'Langue de l’application': 'App language',
    'Le portefeuille et ses opérations liées seront retirés de PocheNette.':
        'The wallet and its linked transactions will be removed from PocheNette.',
    'Lecture automatique des SMS': 'Automatic SMS reading',
    'Lecture des reçus…': 'Reading receipts…',
    'Les catégories apparaîtront ici.': 'Categories will appear here.',
    'Les codes ne correspondent pas.': 'PINs do not match.',
    'Les transactions de la période apparaîtront ici.':
        'Transactions for this period will appear here.',
    'Lire ton tableau de bord': 'Read your dashboard',
    'Lis le reste du mois': 'Read what’s left this month',
    'Lis le solde disponible': 'Read your available balance',
    'Le montant sera débité de ce portefeuille.':
        'The amount will be debited from this wallet.',
    'Le solde réellement disponible retire les charges du mois et les dettes ouvertes. Les créances restent hors solde tant que tu ne les as pas encaissées.':
        'Available balance subtracts this month’s bills and open debts. Receivables stay out of balance until you collect them.',
    'Les fonds seront ajoutés à ce portefeuille.':
        'Funds will be added to this wallet.',
    'Loyer': 'Rent',
    'Loyer, ENEO, Camwater, tontine…': 'Rent, ENEO, Camwater, tontine…',
    'Mai': 'May',
    'Maquis': 'Maquis',
    'Maquis / restaurant': 'Maquis / restaurant',
    'Marché': 'Market',
    'Marché / courses': 'Market / groceries',
    'Marché, transport, factures…': 'Market, transport, bills…',
    'Marque-la comme réglée': 'Mark it paid',
    'Marquer comme payé': 'Mark as paid',
    'Marquer comme perçu': 'Mark as received',
    'Marquer comme réglée': 'Mark as settled',
    'Modifier': 'Edit',
    'Modifier l’obligation': 'Edit obligation',
    'Mars': 'March',
    'Mensuelle': 'Monthly',
    'Mes objectifs': 'My goals',
    'Mes portefeuilles': 'My wallets',
    'Mise à jour par SMS': 'Update via SMS',
    'Mobile Money · Reçus SMS': 'Mobile Money · SMS receipts',
    'Mobile Money · Saisie manuelle': 'Mobile Money · Manual entry',
    'Modifie une charge': 'Edit a bill',
    'Modifier la charge': 'Edit bill',
    'Mois': 'Month',
    'Montant en FCFA': 'Amount in FCFA',
    'Montant entier requis': 'Whole amount required',
    'Nom': 'Name',
    'Nom de la banque': 'Bank name',
    'Non': 'No',
    'Non affecté': 'Unassigned',
    'Non défini': 'Not set',
    'non comptées dans le disponible': 'not counted in available balance',
    'non réalisées jusqu’à encaissement': 'unrealized until collected',
    'Notifications locales': 'Local notifications',
    'Nouveau portefeuille': 'New wallet',
    'Nouveau revenu': 'New income',
    'Nouveau transfert': 'New transfer',
    'Nouvelle dette / créance': 'New debt / receivable',
    'Nouvel objectif': 'New goal',
    'Oui': 'Yes',
    'Nouvelle charge': 'New bill',
    'Nouvelle dépense': 'New expense',
    'Novembre': 'November',
    'Objectif supprimé.': 'Goal deleted.',
    'Octobre': 'October',
    'Off': 'Off',
    'Opération': 'Transaction',
    'Orange Money, MTN MoMo, espèces ou banque.':
        'Orange Money, MTN MoMo, cash or bank.',
    'Ouvre Catégories pour ajouter un poste à utiliser lors de la saisie des transactions.':
        'Open Categories to add an item for transaction entry.',
    'Ouvre le menu de la charge. Une charge récurrente passe à sa prochaine échéance. Saisis le paiement dans tes transactions si aucun reçu ne l’a enregistré.':
        'Open the bill menu. A recurring bill moves to its next due date. Log the payment in transactions if no receipt captured it.',
    'Pas encore de dépenses': 'No expenses yet',
    'Passer': 'Skip',
    'PocheNette demande l’accès à la boîte SMS pour reconnaître les reçus Orange Money et MTN MoMo, enregistrer les opérations reconnues et actualiser les soldes. Le traitement et les données restent sur ce téléphone. Tu peux désactiver la lecture à tout moment.':
        'PocheNette asks for SMS inbox access to recognize Orange Money and MTN MoMo receipts, save recognized transactions and refresh balances. Processing and data stay on this phone. You can turn reading off anytime.',
    'PocheNette soustrait les charges à régler du total de tes portefeuilles. Le total des soldes reste affiché dans la roue.':
        'PocheNette subtracts bills due from your wallets total. Total balances stay shown in the ring.',
    'Poches': 'Pockets',
    'Personne': 'Person',
    'Portefeuille': 'Wallet',
    'Portefeuille de paiement': 'Payment wallet',
    'Portefeuille de réception': 'Receiving wallet',
    'Portefeuille supprimé.': 'Wallet deleted.',
    'portefeuille(s) · FCFA': 'wallet(s) · FCFA',
    'Portefeuilles': 'Wallets',
    'Prochaines échéances': 'Upcoming bills',
    'Projet': 'Project',
    'Protection de l’app': 'App protection',
    'Protège PocheNette': 'Protect PocheNette',
    'Prévoir tes charges': 'Plan your bills',
    'Qui te doit, ou à qui tu dois — avec date d’échéance.':
        'Who owes you, or whom you owe — with a due date.',
    'Rappel': 'Reminder',
    'Rappel à l’échéance': 'Remind on due date',
    'Rappels de charges à régler': 'Reminders for bills due',
    'Rappels d’échéances et alertes de seuil.':
        'Due-date reminders and balance threshold alerts.',
    'Rembours.': 'Refund',
    'Remboursement': 'Refund',
    'Remboursement dette': 'Debt repayment',
    'Rembourser la dette': 'Repay debt',
    'Renseigne le montant, la date et la fréquence. Les charges à régler d’ici la fin du mois réduisent le reste affiché sur l’accueil.':
        'Enter amount, date and frequency. Bills due by month-end reduce the remaining amount on Home.',
    'Reste après les charges du mois': 'Left after this month’s bills',
    'Revenu': 'Income',
    'revenus': 'income',
    'Reçu': 'Receipt',
    'Reçu SMS Mobile Money': 'Mobile Money SMS receipt',
    'Reçus Orange Money et MTN MoMo. Traitement sur ce téléphone.':
        'Orange Money and MTN MoMo receipts. Processed on this phone.',
    'Réglages': 'Settings',
    'Répartition des dépenses': 'Expense breakdown',
    'Répartition du mois': 'This month’s breakdown',
    'Saisir le nom de ta banque': 'Enter your bank name',
    'Saisis le même code une seconde fois.': 'Enter the same PIN again.',
    'Saisis ton code à 4 chiffres.': 'Enter your 4-digit PIN.',
    'Salaire': 'Salary',
    'Salaire, tontine, business…': 'Salary, tontine, business…',
    'Santé': 'Health',
    'Santé / pharmacie': 'Health / pharmacy',
    'Scolarité': 'School fees',
    'Semaine': 'Week',
    'Semaine en cours': 'This week',
    'Septembre': 'September',
    'seuil': 'threshold',
    'Seuil de solde': 'Balance threshold',
    'Seuil d’alerte': 'Alert threshold',
    'Seuils de solde': 'Balance thresholds',
    'SMS optionnels, données locales': 'Optional SMS, local data',
    'Solde actualisé': 'Balance updated',
    'Solde bas': 'Low balance',
    'Solde de tes portefeuilles': 'Your wallets balance',
    'Solde du portefeuille': 'Wallet balance',
    'Solde initial en FCFA': 'Opening balance in FCFA',
    'Solde insuffisant': 'Insufficient balance',
    'Solde réellement disponible': 'Truly available balance',
    'Solde sous ton seuil': 'Balance under your threshold',
    'Solde total': 'Total balance',
    'Soldes, historique et réglages sont stockés localement.':
        'Balances, history and settings are stored locally.',
    'Sorties': 'Out',
    'Sport': 'Sport',
    'Statistiques': 'Statistics',
    'Statistiques avancées': 'Advanced stats',
    'Suivre tes portefeuilles': 'Track your wallets',
    'Suivre un projet d’épargne': 'Track a savings project',
    'Supprimer': 'Delete',
    'Supprimer ce portefeuille': 'Delete this wallet',
    'Supprimer la charge': 'Delete bill',
    'Supprimer l’objectif': 'Delete goal',
    'Synchronisation Mobile Money': 'Mobile Money sync',
    'Syndic': 'Condo',
    'Syndic / copropriété': 'Condo fees',
    'Sécurité': 'Security',
    'Tes poches, en un coup d’œil': 'Your pockets at a glance',
    'Tes liquidités ne couvrent pas les charges et dettes prévues.':
        'Your cash does not cover planned bills and debts.',
    'Tes soldes ne couvrent pas les charges du mois.':
        'Your balances do not cover this month’s bills.',
    'Ton solde total est sous': 'Your total balance is under',
    'Tontine': 'Tontine',
    'Tontine (cotisation)': 'Tontine (contribution)',
    'Tontine (réception)': 'Tontine (payout)',
    'Total': 'Total',
    'Touche sa carte pour corriger le montant, la fréquence ou la date.':
        'Tap its card to fix amount, frequency or date.',
    'Touche une carte pour voir son solde et les opérations enregistrées.':
        'Tap a card to see its balance and recorded transactions.',
    'Tous': 'All',
    'Toutes les opérations': 'All transactions',
    'Transaction': 'Transaction',
    'Transfert': 'Transfer',
    'Transfert famille': 'Family transfer',
    'Transport': 'Transport',
    'Transport (taxi, okada)': 'Transport (taxi, okada)',
    'Tu pourras activer un code PIN et la biométrie dans Réglages. Gratuit, privé, à ton rythme.':
        'You can enable a PIN and biometrics in Settings. Free, private, at your pace.',
    'Type': 'Type',
    'Type de charge': 'Bill type',
    'Unique': 'One-time',
    'Valider l’encaissement': 'Confirm collection',
    'Valider le paiement': 'Confirm payment',
    'Utilise Actualiser les soldes pour rechercher des reçus reconnus. Les données sont traitées et stockées sur le téléphone.':
        'Use Refresh balances to look for recognized receipts. Data is processed and stored on the phone.',
    'Utilise Dépense ou Revenu. La double flèche sert à déplacer de l’argent entre tes portefeuilles.':
        'Use Expense or Income. The double arrow moves money between wallets.',
    'Verrouillage activé.': 'Lock enabled.',
    'Verrouillage désactivé.': 'Lock disabled.',
    'Vers': 'To',
    'Voir le mois en cours': 'View current month',
    'Vérifie la synchronisation': 'Check sync',
    'Vérifier les nouveaux SMS Mobile Money.':
        'Check for new Mobile Money SMS.',
    'Échéance du jour': 'Due today',
    'Échéances': 'Due dates',
    'Échéances du mois': 'Due this month',
    'Aucune échéance': 'No due dates',
    'Électricité (ENEO)': 'Electricity (ENEO)',
    'Électricité ENEO': 'ENEO electricity',
    'Épargne': 'Savings',
    'Épargne en projet': 'Savings in progress',
  };
}

class L10nDelegate extends LocalizationsDelegate<L10n> {
  const L10nDelegate();

  @override
  bool isSupported(Locale locale) =>
      L10n.supported.any((item) => item.languageCode == locale.languageCode);

  @override
  Future<L10n> load(Locale locale) async {
    if (locale.languageCode != 'fr' &&
        !L10n.translations.containsKey(locale.languageCode)) {
      final text = await rootBundle.loadString(
        'assets/l10n/${locale.languageCode}.json',
      );
      L10n.translations[locale.languageCode] = Map<String, String>.from(
        jsonDecode(text) as Map,
      );
    }
    return L10n(locale);
  }

  @override
  bool shouldReload(covariant LocalizationsDelegate<L10n> old) => false;
}

extension L10nContext on BuildContext {
  L10n get l10n => L10n.of(this);
  String tr(String source) => L10n.of(this).t(source);
}
