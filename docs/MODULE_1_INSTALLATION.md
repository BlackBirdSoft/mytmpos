# Module 1 — Installation et configuration

## Parcours

Au premier démarrage, MyTMPOS présente l’application, enregistre l’adresse
TicketMarchand saisie, teste la disponibilité de son API, puis enregistre les
préférences d’affichage. Une connexion échouée ne supprime jamais l’adresse
enregistrée. Les préférences sont restaurées au redémarrage.

L’écran **Diagnostic de MyTMPOS** vérifie l’adresse, la connectivité déclarée
par le système, la réponse Laravel, le contrat API, le stockage local et la
version de l’application. Les détails techniques du diagnostic ne contiennent
ni identifiants, ni en-têtes HTTP, ni données commerciales.

## Adresses serveur

Les adresses `http://` et `https://` sont acceptées, avec un nom DNS, `localhost`
ou une adresse IP, ainsi qu’un port facultatif. Pour Laragon, l’adresse de
développement indiquée est `http://ticketmarchand.test:8088`. Un téléphone ne
résout pas nécessairement ce nom local : utiliser au besoin l’adresse IP locale
du PC et vérifier que le téléphone et le PC sont sur le même réseau.

Android autorise le trafic HTTP parce que les installations locales et certaines
installations de commerce l’exigent. HTTP n’est pas chiffré : préférer HTTPS
pour tout serveur distant. Les contrôles HTTPS gardent la validation normale du
certificat ; l’application ne désactive ni ne contourne cette validation.

## Préférences et stockage

Le dépôt `SharedPreferencesAppSettingsRepository` enregistre une configuration
versionnée et distincte des futures données commerciales. La langue initiale
est le français. Les devises, dates, séparateurs et formatteurs sont des
préférences d’affichage mobile ; ils ne changent pas les paramètres commerciaux
du serveur.

Les futures bases métier SQLite et files d’opérations hors ligne ne sont pas
créées dans ce module. Le reset complet ne touche donc actuellement qu’aux
paramètres gérés par MyTMPOS. `LocalBusinessDataResetCoordinator` doit être
relié au futur dépôt SQLite et à sa file de synchronisation. Il doit détecter
les opérations non synchronisées et supprimer les données locales métier
autorisées avant la suppression des préférences. Si des opérations sont en
attente, le reset est refusé. `NoBusinessDataYetResetCoordinator` n’est valide
que tant qu’aucun stockage métier local n’existe.

## Contrat Laravel

Les endpoints publics et sans authentification sont strictement limités aux
contrôles d’installation :

- `GET /api/mytmpos/health` — réponse minimale `{"status":"ok"}`.
- `GET /api/mytmpos/compatibility` — identifiant du contrat, versions minimales,
  capacités des modules 1 et 2 et avertissements éventuels.

Ils ne lisent pas la base de données et n’exposent aucune donnée métier ou
utilisateur. Le détail du contrat est dans
[`docs/mytmpos-module-1-api.md`](../../../docs/mytmpos-module-1-api.md) du projet
Laravel. Une fois le serveur configuré, MyTMPOS ouvre le parcours de connexion.
L’API et les politiques du Module 2 sont décrites dans
[`MODULE_2_AUTHENTICATION.md`](MODULE_2_AUTHENTICATION.md).

## Tests

Depuis ce dossier :

```powershell
flutter pub get
flutter analyze
flutter test
```

Dans le projet Laravel, exécuter le test ciblé :

```powershell
php artisan test tests/Feature/MyTMPOSInstallationApiTest.php
```

Pour tester depuis un téléphone, configurer l’adresse IP locale du PC et
autoriser le port Laragon dans le pare-feu local si nécessaire. Les contrôles
client ont des tests unitaires avec transport simulé ; les tests Laravel
vérifient séparément les vraies routes et leurs réponses JSON. Un test réseau
réel dépend du serveur Laragon en cours d’exécution.
