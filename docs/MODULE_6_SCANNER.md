# Module 6 — Scanner de codes-barres

Le catalogue comporte une action de scan qui ouvre la caméra arrière. Le
scanner reconnaît EAN-13, EAN-8, UPC-A, UPC-E, Code 128 et QR Code, puis lance
automatiquement une recherche exacte dans le catalogue. Le flash peut être
activé depuis l’écran de scan lorsqu’il est disponible.

Un code inconnu est signalé sans interrompre le scan. Le champ manuel permet de
rechercher un code saisi ou lu par un lecteur Bluetooth qui fonctionne en mode
clavier HID ; le champ doit être sélectionné et le lecteur doit envoyer Entrée
à la fin du code.

La recherche est limitée aux SKU des produits et aux SKU des variantes, car
TicketMarchand ne fournit pas encore de champ code-barres distinct à l’API du
catalogue. Hors connexion, les codes présents dans le dernier catalogue mis en
cache peuvent être trouvés ; autrement, l’écran affiche l’erreur de connexion.

Sur Android, l’autorisation caméra est demandée par le système. Si elle est
refusée, activez-la dans les paramètres de l’application ou utilisez la saisie
manuelle. Les tests Flutter valident la recherche exacte ; l’accès caméra et
le flash doivent également être vérifiés sur un téléphone réel.
