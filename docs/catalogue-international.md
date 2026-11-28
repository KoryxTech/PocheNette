# Catalogue international PocheNette

Édition du 26 novembre 2026.

## Couverture embarquée

- 249 pays et territoires issus des codes Unicode CLDR correspondant aux codes ISO numériques actuels.
- 153 devises ayant cours dans ces territoires à la date de cette édition. Les fractions monétaires viennent de CLDR.
- 314 références de banques, services Mobile Money et portefeuilles numériques dans 227 pays et territoires, ainsi que le portefeuille de suivi « Crypto (USDT/USDC) » proposé dans les 249 pays et territoires.
- 240 références disposent d’un logo ou d’une icône embarquée. Les autres utilisent une icône de catégorie.
- Espèces, autre banque et portefeuille personnalisé sont disponibles dans tous les pays.

Les références ne constituent pas une liste exhaustive des établissements de chaque marché. Chaque entrée conserve son site officiel et ses sources. Les sources des groupes décrivent parfois leur présence institutionnelle. L’éligibilité d’un produit particulier dépend de l’établissement et de sa filiale locale. Le catalogue sert à identifier un portefeuille suivi manuellement dans PocheNette. Une entrée ne crée aucune connexion au prestataire.

## Données et sources

`assets/catalog/countries.json` contient les codes pays, les noms français, anglais, espagnols, portugais, arabes et swahilis, les devises en cours et les langues référencées par CLDR.

`assets/catalog/currencies.json` contient les codes et le nombre de décimales. Les montants sont enregistrés en unités mineures entières. Les anciennes données XAF gardent leurs valeurs, sans changement d’échelle.

`assets/catalog/provenance.json` conserve les révisions Git et empreintes SHA-256 des sources Unicode utilisées. Le texte Unicode est embarqué dans `assets/catalog/licenses/unicode.txt` et accessible dans les licences de l’application.

`assets/catalog/providers.json` contient un identifiant stable, un nom, une catégorie, des codes pays, le site officiel et les sources par service. `cataloguedAt` indique la date de constitution de l’entrée. Cette date ne signifie pas qu’une ouverture de compte a été testée. Les icônes récupérées conservent leur URL d’origine et leur empreinte. Les logos déjà présents dans le projet gardent les sources du README.

Principales sources consultées pour les groupes et services internationaux

- [PayPal](https://developer.paypal.com/payouts/supported-features)
- [Wise](https://wise.com/help/articles/2813542/where-do-i-need-to-live-to-hold-money-with-wise)
- [Unicode CLDR](https://github.com/unicode-org/cldr-json)
- [MTN MoMo](https://momo.mtn.com/receiving-countries/)
- [Orange](https://www.orange.com/en/our-group/our-international-presence/africa-and-middle-east)
- [Airtel](https://www.airtel.africa/mobile-money)
- [Ecobank](https://ecobank.com/group/about-us)
- [HSBC](https://www.hsbc.com/who-we-are/our-markets)
- [Standard Chartered](https://www.sc.com/en/our-locations/)
- [Santander](https://www.santander.com/en/about-us/our-model)
- [BNP Paribas](https://group.bnpparibas/en/group/our-businesses-and-expertise/commercial-personal-banking-services)
- [N26](https://support.n26.com/en-eu/account-and-personal-details/opening-an-account/can-i-open-an-n26-account-in-my-country)
- [Revolut](https://help.revolut.com/help/profile-and-plan/profile-plan/verifying-identity/what-countries-are-supported/)

## Comportement livré

Au premier lancement, le pays est suggéré depuis la région du téléphone. L’utilisateur confirme son pays, sa langue parmi les six langues proposées et sa devise. Les listes de banques et de services dépendent du pays sélectionné. Le pays reste modifiable dans les réglages.

Chaque portefeuille conserve sa devise et ses montants en unités mineures. Les charges, dettes et objectifs ont aussi leur devise. La devise principale sert à présenter les totaux ; elle peut changer sans réécrire les montants natifs. Les taux de référence Frankfurter sont mis en cache et peuvent être remplacés par un taux manuel. Les opérations enregistrent leur valeur de présentation au moment de la saisie. Les totaux sans taux disponible affichent une valeur indisponible et invitent à renseigner le taux.

Un transfert entre devises conserve le montant envoyé, le montant réellement reçu et les frais dans la devise source. Les versements d’épargne conservent le montant réservé dans la devise du portefeuille et le crédit dans la devise de l’objectif. Les anciennes données XAF sont migrées sans changement d’échelle. Le transfert local vers une ancienne application est refusé si les données ne sont pas intégralement camerounaises en XAF.

La lecture automatique des reçus reste limitée au Cameroun en XAF, aux formats Orange Money et MTN MoMo existants. Les autres services sont saisis manuellement. Le catalogue ne promet aucune intégration bancaire ou SMS supplémentaire.

Le jeu de démo est déplacé dans `tool/fixtures/demo_seed.dart`, hors du graphe de dépendances de l’application. Le bouton de chargement a été retiré.

## Mise à jour

`python3 tool/update_world_catalog.py` reconstruit les pays et devises depuis CLDR et enregistre les révisions sources. Adapter la date `AS_OF` lors d’une nouvelle édition.

`python3 tool/update_provider_logos.py` recherche des icônes sur les sites officiels des entrées qui n’en possèdent pas encore. Ce script nécessite Pillow. Inspecter les images avant publication. Les marques restent la propriété de leurs titulaires.

La sauvegarde personnelle est décrite dans `sauvegarde-personnelle.md`. Les traductions supplémentaires ont une première version automatique à relire avant publication. La disponibilité sur les stores et la validation sur téléphones physiques restent des étapes de livraison distinctes.

## Portefeuilles crypto — 28 novembre 2026

La création d’un portefeuille propose uniquement les devises locales du pays choisi, plus USDT et USDC. Un territoire sans devise locale définie propose USD par défaut. Les réglages de devise principale et de taux conservent les listes adaptées à leur fonction.

USDT et USDC sont des actifs de suivi manuel. Les quantités utilisent six décimales, sans modifier les unités des devises existantes. Le solde natif s’affiche en premier, suivi d’une estimation dans la devise principale. Les totaux restent dans la devise principale et sont marqués « ≈ » lorsqu’ils incluent des cryptos. Aucun achat, dépôt, conservation de clés blockchain ni transaction sur une blockchain n’est effectué.

Les cours USD par token proviennent de CoinGecko (`tether` et `usd-coin`) ; la conversion vers la devise principale utilise les taux fiat existants. La source et la date sont visibles dans le portefeuille. Les cours sont conservés hors connexion et un taux manuel reste prioritaire. Une valeur manquante est signalée ; la parité de 1 USD n’est pas imposée. Le cours est demandé à la création et, pour les portefeuilles concernés, à l’ouverture ou au retour dans l’app si le cours date de plus de quinze minutes. L’actualisation manuelle reste disponible. Les taux de référence et le cours affiché ne garantissent pas le prix réellement obtenu après frais.

Les sauvegardes contenant des actifs crypto utilisent le schéma 4. Les anciens schémas restent lisibles. Le transfert local de ces sauvegardes utilise le protocole 3 et refuse les protocoles plus anciens avant l’envoi du contenu afin d’éviter une mauvaise interprétation des unités.

Le choix du type de portefeuille contient une seule entrée « Crypto (USDT/USDC) ». À sa création, l’utilisateur choisit USDT ou USDC pour son unique solde. Les anciennes entrées USDT/USDC sont normalisées vers cette catégorie ; si deux comptes existent déjà, ils sont conservés séparément et distingués par leur devise. Leurs identifiants, quantités, opérations et affectations de charges sont préservés. Aucune addition de quantités USDT et USDC n’est effectuée.
