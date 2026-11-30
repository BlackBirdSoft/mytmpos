# Module 2 — Authentification MyTMPOS

## Connexion et session

Après la configuration du serveur, connectez-vous avec le nom d’utilisateur et
le mot de passe TicketMarchand. Le serveur rattache la session à l’entreprise
du compte, vérifie que l’entreprise et l’utilisateur sont actifs et que la
connexion est autorisée. L’application reçoit les autorisations, les
emplacements permis et l’état de l’abonnement ; elle ne choisit jamais
l’entreprise elle-même.

Le jeton d’accès dure 15 minutes. Le jeton de renouvellement, renouvelé à
chaque usage, dure 30 jours. Ils sont enregistrés dans le stockage sécurisé de
l’appareil ; TicketMarchand ne stocke que leurs empreintes SHA-256. La
déconnexion révoque la session distante lorsque le réseau est accessible et
efface localement les secrets de session et le code PIN.

Un code PIN local à 6 chiffres est requis après la première connexion. Son
empreinte est dérivée avec PBKDF2-HMAC-SHA-256 (100 000 itérations). Après cinq
échecs, le déverrouillage local est suspendu pendant une minute. La biométrie
est facultative et le verrouillage automatique intervient après cinq minutes
d’inactivité ou lorsque l’application passe en arrière-plan.

## Appareils autorisés

Un nouvel appareil est autorisé automatiquement après une connexion valide.
Il n’y a actuellement aucune limite de nombre. Chaque utilisateur peut voir et
révoquer ses propres appareils ; le propriétaire de l’entreprise et ses
administrateurs peuvent gérer tous les appareils de l’entreprise. La révocation
invalide les sessions et les jetons de renouvellement associés.

L’identifiant est propre à l’installation de l’application, pas une preuve
matérielle. Une réinstallation génère un nouvel identifiant et nécessite les
identifiants TicketMarchand.

## Hors ligne et données métier

La session hors ligne reste accessible par PIN jusqu’à 30 jours après la
dernière validation du serveur. Après ce délai, une reconnexion est requise.
Un abonnement expiré laisse l’utilisateur se connecter, mais les
fonctionnalités qui en dépendent doivent être refusées par les futures routes
métier du serveur.

Le module 2 ne crée pas encore de stockage local de ventes. L’expiration,
la déconnexion et la révocation effacent uniquement les secrets
d’authentification ; elles ne suppriment aucune donnée locale métier. La future
file de ventes devra être séparée du stockage d’authentification et conservée
jusqu’à confirmation de synchronisation ou réinitialisation explicite.

## Transport et installation

HTTPS est obligatoire pour un serveur public. HTTP est accepté uniquement pour
localhost, les domaines `.test` et les adresses IP privées/locales. Les
identifiants transmis en HTTP ne sont pas chiffrés ; sur un réseau local,
utilisez uniquement un réseau de confiance.

## Module 3 — Profil et emplacements

L’écran « Profil et accès » présente les coordonnées de l’utilisateur, les
informations de l’entreprise, l’abonnement, les permissions et les
emplacements renvoyés par le serveur. Le changement d’emplacement appelle
`POST /api/mytmpos/auth/locations/select`, qui vérifie à nouveau les droits.
Le choix est enregistré séparément de la session, pour l’utilisateur,
l’entreprise et le serveur concernés. Un changement exige une connexion ;
hors ligne, l’emplacement déjà choisi reste disponible.

Voir le contrat détaillé dans
[`mytmpos-module-3-company-users-locations.md`](../../../docs/mytmpos-module-3-company-users-locations.md).

Pour activer l’API, sauvegardez la base TicketMarchand et appliquez la migration
décrite dans [`mytmpos-module-2-authentication.md`](../../../docs/mytmpos-module-2-authentication.md).
L’application nécessite Android 7.0 (API 24) ou plus pour les dépendances
actuelles de stockage sécurisé et d’authentification biométrique.

Vérifications Flutter depuis ce dossier :

```powershell
flutter pub get
flutter analyze
flutter test
```
