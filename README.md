# mytmpos

Application mobile MyTMPOS de caisse et gestion commerciale.

Consulte [la documentation du Module 1](docs/MODULE_1_INSTALLATION.md) pour
configurer l’adresse TicketMarchand, les préférences régionales, les diagnostics
et la réinitialisation locale.

Consulte [la documentation du Module 6](docs/MODULE_6_SCANNER.md) pour
l’utilisation du scanner caméra, la recherche par code et les lecteurs
Bluetooth compatibles.

Consulte [la documentation du Module 7](docs/MODULE_7_POS.md) pour utiliser le
point de vente, synchroniser les ventes en attente et préparer le backend.

## Compilation Android par GitHub Actions

Le workflow `Android Debug APK` se lance à chaque push sur `main`, pour chaque
pull request vers `main`, ou manuellement depuis l’onglet **Actions**. Il
installe les dépendances, analyse et teste le projet, puis compile un APK Debug.

Après une exécution réussie, télécharge l’artefact **MyTMPOS-APK-Debug** depuis
la page de cette exécution (**Actions** → exécution → **Artifacts**). Il est
conservé pendant 30 jours. Décompresse l’archive ZIP pour obtenir
`app-debug.apk`, transfère-le sur le téléphone Android et ouvre-le pour
l’installer. Si Android le demande, autorise temporairement l’application
Fichiers à installer des applications inconnues. Si une ancienne version de
test refuse la mise à jour, désinstalle-la d’abord. Cet APK Debug est destiné
aux essais, pas à Google Play.
