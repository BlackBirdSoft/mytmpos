# Module 7 — Point de vente

## Utilisation

Après connexion, **Point de vente** est l’écran d’accueil. Ouvrez la caisse si
elle est fermée. La navigation **Paniers / Produits / Vente** sépare les
opérations : créez plusieurs paniers, reprenez ou supprimez un panier suspendu,
cherchez dans le catalogue local SQLite, puis finalisez la vente. Les paniers
suspendus sont conservés sur cet appareil et isolés par utilisateur, entreprise
et emplacement. Dès qu’une connexion est disponible, les brouillons locaux sont
synchronisés avec TicketMarchand et les brouillons, devis et ventes suspendues
du serveur apparaissent dans la même liste. Le bouton d’ajout de panier reste
disponible dans la barre d’actions.

Dans **Produits**, recherchez par nom ou SKU, filtrez par catégorie et marque,
consultez les favoris et les produits récemment vendus, ou ouvrez le scanner
caméra. Un résultat ouvre la fiche de sélection avant ajout : variante, quantité,
stock et lot. La fiche affiche les promotions connues du catalogue; TicketMarchand
reste la source d’autorité pour les prix et les promotions lors du devis.
Le scanner caméra reconnaît EAN-13, EAN-8, UPC, Code 128 et QR Code, avec flash
si le matériel le permet. La saisie manuelle et les lecteurs Bluetooth HID sont
également disponibles.

Dans **Vente**, associez un client, saisissez les remises autorisées, taxes,
frais et notes, puis répartissez le règlement entre plusieurs moyens de
paiement. Les lignes restent modifiables depuis leur fiche : variante, quantité,
remise, prix selon permission, lot et numéros de série.
Les produits avec lots proposent le choix d’un lot disponible ou l’allocation
automatique FIFO de TicketMarchand. Pour les produits sérialisés, saisissez un
IMEI ou numéro de série par unité; le serveur vérifie le nombre de valeurs et
les doublons dans le panier.

Les prix et totaux affichés avant validation sont soit des estimations locales,
soit un devis calculé par TicketMarchand. La validation recalcule les conditions
côté serveur. Si le total change, l’application demande une confirmation avant
de soumettre la vente. Le reçu n’est affiché qu’après confirmation du serveur.

## Ventes hors connexion

Une vente créée hors connexion est conservée dans le stockage sécurisé local et
reste explicitement **en attente** : elle n’est pas présentée comme une vente
confirmée et ne modifie pas les données serveur. MyTMPOS tente de la synchroniser
au retour du réseau et propose également une action manuelle de synchronisation.

Avant de l’envoyer, l’application demande un nouveau devis. Si le total diffère
du montant enregistré, la vente reste en attente. Chargez-la dans le panier,
vérifiez les conditions actualisées et confirmez à nouveau. Chaque tentative
réutilise le même UUID afin qu’une réponse réseau perdue ne crée pas une seconde
vente. La demande et son UUID sont sauvegardés avant l’envoi. Si la réponse est
incertaine, MyTMPOS conserve la demande originale et interdit sa modification
jusqu’à ce que le serveur confirme son état.

## Session de caisse

La caisse peut être ouverte depuis le POS en renseignant le fond initial, puis
clôturée avec le montant compté, le nombre de reçus carte, le nombre de chèques
et une note facultative. Les opérations exigent une connexion et les permissions
TicketMarchand appropriées. La clôture est bloquée tant que des ventes mobiles
sont en attente de synchronisation.

## Backend et règles métier

Les routes authentifiées sont :

- `GET /api/mytmpos/pos/options`
- `POST /api/mytmpos/pos/register/open`
- `POST /api/mytmpos/pos/register/close`
- `POST /api/mytmpos/pos/quote`
- `GET /api/mytmpos/pos/transactions?location_id={id}&kind=draft|quotation|suspended`
- `GET /api/mytmpos/pos/transactions/{id}`
- `POST /api/mytmpos/pos/drafts` (`kind` et `request_uuid` uniques)
- `PUT /api/mytmpos/pos/drafts/{id}` (modifier l’opération et son `kind`)
- `POST /api/mytmpos/pos/drafts/{id}/finalize` (total attendu et paiements)
- `DELETE /api/mytmpos/pos/drafts/{id}`
- `POST /api/mytmpos/pos/sales`

Le devis et la validation utilisent les produits, prix, promotions, taxes,
remises, droits, abonnement et stock du serveur. La validation finale est
recalculée dans une transaction et la vente passe par le traitement TicketMarchand
qui écrit dans les tables partagées des ventes, lignes, paiements et stocks.
Les ventes web et MyTMPOS sont donc visibles dans les mêmes opérations.

Appliquez les migrations POS depuis la racine TicketMarchand :

```powershell
php artisan migrate --path=database/migrations/2026_12_01_000002_create_product_serial_registry_table.php
```

Le serveur vérifie à nouveau les permissions, l’abonnement, le stock, le lot et
les conditions au moment de la validation. Chaque numéro de série est conservé
dans la note de ligne et dans un registre partagé TicketMarchand. Ce registre
normalise les valeurs sans tenir compte de la casse et impose l’unicité par
entreprise, pour les ventes web comme mobiles. Les notes MyTMPOS déjà présentes
sont importées lors de la migration.

## Synchronisation des opérations

- La liste des paniers se synchronise au démarrage, au retour au premier plan,
  lors du retour du réseau et après une modification locale. Les appels de liste
  sont paginés; les détails complets sont renvoyés dans chaque page pour éviter
  une requête par panier.
- Un panier hors connexion conserve son contenu chiffré sur l’appareil. Les
  paniers ayant une transaction serveur sont modifiés ou supprimés sur le
  serveur; une vente finalisée à partir d’un brouillon ou d’une vente suspendue
  utilise l’identifiant serveur de cette opération. La validation demeure
  idempotente et les erreurs réseau laissent l’opération en attente pour une
  nouvelle tentative.
- Les données de catalogue sont nécessaires pour reprendre et modifier une
  opération serveur. Si un produit ou un lot manque dans SQLite, l’application
  signale l’erreur sans supprimer ni modifier l’opération distante.
- L’accès aux opérations reste limité par les permissions TicketMarchand,
  l’entreprise, l’emplacement et, selon les permissions, le propriétaire.

## Limites actuelles

- Les réglages web tels que les tables/service restaurant, les balances, les
  détails de carte, les dénominations d’espèces et l’impression intégrée ne sont
  pas fournis par les routes POS mobiles actuelles.
- Le POS web demande un numéro par unité pour les produits sérialisés.
- Un numéro reste réservé tant que la vente correspondante existe; un retour ne
  le rend pas automatiquement disponible à la revente.

Ces limites n’empêchent pas les produits ordinaires, variantes, quantités
décimales autorisées, paiements multiples et paiements partiels ou à crédit
(avec un client nominatif) d’utiliser le flux de vente partagé.
