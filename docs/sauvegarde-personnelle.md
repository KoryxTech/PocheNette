# Sauvegarde personnelle de PocheNette

La sauvegarde Android ↔ iPhone utilise le dossier privé `appDataFolder` du Google Drive de l’utilisateur. Aucun compte PocheNette, serveur applicatif ou base de données PocheNette n’est nécessaire. Un compte Google et le code de récupération suffisent sur les deux plateformes. L’adresse du compte est affichée pour éviter de chercher ses copies dans un autre Drive.

## Chiffrement et récupération

Les données sont chiffrées sur le téléphone avec AES-256-GCM, une clé aléatoire de 256 bits et un nonce unique par chiffrement. Le code de récupération représente cette clé. Il doit être conservé ailleurs que sur le téléphone. PocheNette ne peut pas le récupérer. Une mauvaise clé ou un fichier modifié provoque un échec d’authentification avant restauration.

Le code reste dans Android Keystore avec des préférences chiffrées ou dans le trousseau iOS avec l’accessibilité `AfterFirstUnlockThisDeviceOnly`. Les anciens secrets locaux sont migrés au premier accès réussi. Le PIN et les réglages biométriques ne sont pas exportés dans la sauvegarde personnelle.

Le format `.pnbackup` est commun aux deux plateformes. La liste Drive affiche la date, la taille et la plateforme de chaque copie. La restauration au premier lancement ou depuis les réglages demande le code, vérifie le fichier puis affiche le nombre de portefeuilles et d’opérations avant de demander confirmation du remplacement. Les versions de schéma inconnues, devises non reconnues et structures invalides sont refusées. Une installation vide qui découvre des sauvegardes existantes invite à restaurer avant d’activer ses propres sauvegardes.

## Sauvegarde automatique et incidents

Après chaque modification enregistrée, une copie chiffrée est préparée dans le stockage privé et une publication est demandée. Android WorkManager et iOS BGProcessingTask demandent aussi une publication quotidienne. L’heure et l’exécution dépendent du système, de la batterie et de la connexion ; iOS ne garantit pas une exécution après fermeture forcée. Une sauvegarde manuelle immédiate et une reprise à la réouverture sont disponibles. Une panne de sauvegarde ne bloque pas l’enregistrement des opérations.

La publication Drive relit le fichier distant et vérifie sa taille et son SHA-256 avant d’annoncer la réussite. Les sept versions récentes de chaque installation sont conservées ; un nouveau téléphone ne supprime pas l’historique d’un ancien. L’identifiant de publication inclut le compte pour éviter de considérer une copie d’un autre compte comme déjà publiée. Un avertissement apparaît si l’autorisation doit être renouvelée, si la sauvegarde échoue ou si la dernière copie automatique est trop ancienne.

Seule la portée `https://www.googleapis.com/auth/drive.appdata` est demandée pour les fichiers. L’app ne parcourt pas les documents personnels de Drive. Les jetons d’accès ne sont pas enregistrés par le transport ; les SDK Google gèrent le renouvellement. Une tâche en arrière-plan ne déclenche pas de dialogue de connexion. L’utilisateur peut déconnecter le compte dans l’application ou révoquer son autorisation chez Google.

## Compatibilité avec les exports existants

L’export et l’import chiffrés par le sélecteur système restent disponibles, ainsi que la sauvegarde dans un dossier compatible fourni par iCloud Drive ou un fournisseur Android. La réussite d’une copie dans un dossier confirme l’écriture locale chez le fournisseur, pas la fin de sa synchronisation distante. Un dossier local seul ne protège pas contre la perte du téléphone. Les anciens `.pnbackup` restent lisibles.

## Configuration et validation

Le projet dédié est `pochenette-cloud-2026`. L’API Google Drive est activée et l’audience OAuth est en production depuis le 26 novembre 2026. Les sept clients (Web, iOS et cinq signatures Android) sont créés. `google-cloud-configuration.json` conserve leurs références publiques et leurs empreintes. Les identifiants OAuth publics Web et iOS sont dans `assets/config/google_drive.json`. Le schéma d’URL iOS doit être l’identifiant iOS inversé. Tous les clients appartiennent au même projet pour utiliser le même espace privé Drive. Chaque certificat Android distribué par Google Play doit avoir son client OAuth, en plus de la signature de développement et de la signature locale de production. La clé d’importation seule ne suffit pas pour les installations Play.

Les 44 tests Dart couvrent notamment le chiffrement, une clé incorrecte, les altérations, les schémas et montants invalides, la pagination Drive, le refus d’accès et le parcours de restauration Android/iOS avec confirmation. L’analyse Flutter et les compilations Android de développement et iOS sur simulateur passent. La version Android 1.1.2 (5) a été installée et lancée sur téléphone le 28 novembre 2026. La connexion Google réelle, une sauvegarde distante puis une restauration sur l’autre plateforme, et les tâches de fond doivent encore être validées sur appareils avant diffusion. Les traductions ajoutées restent à relire par des locuteurs natifs.

Sources techniques : [dossier privé Drive](https://developers.google.com/workspace/drive/api/guides/appdata), [autorisation Android](https://developer.android.com/identity/authorization), [Google Sign-In iOS](https://developers.google.com/identity/sign-in/ios/start-integrating).

Le complément de politique de confidentialité à publier avant diffusion est préparé dans `confidentialite-sauvegarde.md`. Le build Android vérifié porte la version 1.1.2 (5). Le dernier build iOS vérifié reste la version 1.1.0 (3) sur simulateur. Aucun nouvel envoi aux stores n’a été réalisé pour ces changements.
