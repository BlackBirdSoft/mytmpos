# Module 7 — Point de vente

## Utilisation

Depuis le tableau de bord, ouvrez **Point de vente**. Recherchez un produit par
nom ou SKU, ou utilisez le scanner pour le retrouver par code-barres. Choisissez
la variante, ajustez la quantité, puis ouvrez l’onglet **Panier** pour associer
un client, saisir les remises autorisées, taxes, frais et notes, et répartir le
règlement entre plusieurs moyens de paiement.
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

## Limites actuelles

- Le POS web demande un numéro par unité pour les produits sérialisés.
- Un numéro reste réservé tant que la vente correspondante existe; un retour ne
  le rend pas automatiquement disponible à la revente.

Ces limites n’empêchent pas les produits ordinaires, variantes, quantités
décimales autorisées, paiements multiples et paiements partiels ou à crédit
(avec un client nominatif) d’utiliser le flux de vente partagé.
