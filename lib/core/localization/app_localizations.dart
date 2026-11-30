import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

class AppLocalizations {
  const AppLocalizations(this.locale);

  final Locale locale;

  static const supportedLocales = [Locale('fr')];

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static AppLocalizations of(BuildContext context) =>
      Localizations.of<AppLocalizations>(context, AppLocalizations)!;

  String text(String key) =>
      _messages[locale.languageCode]?[key] ?? _messages['fr']![key] ?? key;

  static const Map<String, Map<String, String>> _messages = {
    'fr': {
      'appName': 'MyTMPOS',
      'welcomeTitle': 'La gestion de votre commerce',
      'welcomeTagline': 'en toute simplicité.',
      'welcomeDescription': 'Configurez votre serveur TicketMarchand et vérifiez que tout est prêt.',
      'brandCategory': 'GESTION DE COMMERCE',
      'brandCardTitle': 'Pensé pour votre activité',
      'brandCardDescription':
          'Vos essentiels, dans une interface simple et soignée.',
      'welcomeSpace': 'Bienvenue dans votre espace MyTMPOS',
      'getStarted': 'Commencer la configuration',
      'serverSetup': 'Adresse du serveur',
      'serverUrl': 'Adresse de TicketMarchand',
      'serverUrlHint': 'https://mondomaine.com',
      'serverUrlHelp':
          'Saisissez l’adresse complète communiquée par votre responsable.',
      'invalidUrl': 'Saisissez une adresse HTTP ou HTTPS valide.',
      'saveAndTest': 'Enregistrer et vérifier',
      'checking': 'Vérification en cours…',
      'continue': 'Continuer',
      'serverAccessible': 'Le serveur répond.',
      'serverNotAccessible': 'Le serveur ne répond pas pour le moment.',
      'noNetwork': 'Aucune connexion réseau détectée.',
      'dnsFailure': 'Le nom du serveur est introuvable.',
      'requestTimeout': 'Le délai de réponse est dépassé.',
      'httpFailure': 'Le serveur a répondu avec une erreur HTTP.',
      'serverFailure': 'Le serveur rencontre un problème.',
      'certificateFailure': 'Le certificat HTTPS du serveur est invalide.',
      'apiCompatible': 'API compatible avec MyTMPOS.',
      'apiCompatibleWarnings': 'API compatible avec des avertissements.',
      'apiIncompatible': 'Cette API n’est pas compatible avec MyTMPOS.',
      'apiNotChecked': 'Compatibilité non vérifiée.',
      'apiCheckImpossible': 'Impossible de vérifier la compatibilité.',
      'regionalSettings': 'Préférences d’affichage',
      'language': 'Langue',
      'french': 'Français',
      'currency': 'Devise d’affichage',
      'currencyDisplayOnly': 'Cette préférence concerne l’affichage mobile, pas la devise commerciale du serveur.',
      'currencyXaf': 'Franc CFA (XAF)',
      'currencyEur': 'Euro (EUR)',
      'currencyUsd': 'Dollar américain (USD)',
      'dateFormat': 'Format des dates',
      'decimalSeparator': 'Séparateur décimal',
      'thousandsSeparator': 'Séparateur des milliers',
      'separatorComma': 'Virgule (,)',
      'separatorDot': 'Point (.)',
      'separatorSpace': 'Espace',
      'finish': 'Terminer',
      'diagnostics': 'Diagnostic de MyTMPOS',
      'runDiagnostics': 'Relancer le diagnostic',
      'settings': 'Paramètres',
      'serverConfiguration': 'Configuration du serveur',
      'network': 'Connexion réseau',
      'serverAvailability': 'Disponibilité du serveur',
      'apiCompatibility': 'Compatibilité de l’API',
      'localStorage': 'Stockage local',
      'appVersion': 'Version de MyTMPOS',
      'technicalInformation': 'Détail technique',
      'operational': 'Opérationnel',
      'warning': 'Avertissement',
      'error': 'Erreur',
      'notChecked': 'Non vérifié',
      'networkDetected': 'Connexion réseau détectée.',
      'networkStatusUnavailable': 'État du réseau indisponible.',
      'networkCheckFailed': 'Impossible de vérifier l’état du réseau.',
      'serverNotTested': 'Le serveur n’a pas été testé.',
      'storageNotChecked': 'Stockage non vérifié.',
      'serverAddressInvalid': 'Adresse du serveur non configurée ou invalide.',
      'serverResponseInvalid': 'La réponse du serveur est invalide.',
      'healthResponseUnexpected':
          'Le serveur ne fournit pas le contrôle attendu.',
      'storageAvailable': 'Stockage local accessible.',
      'storageUnavailable': 'Le stockage local est inaccessible ou illisible.',
      'appVersionUnavailable': 'Version de MyTMPOS indisponible.',
      'configured': 'Configuré',
      'notConfigured': 'Non configuré',
      'serverAddressValid': 'Adresse enregistrée et syntaxiquement valide.',
      'serverAddressInvalidDiagnostic':
          'Adresse du serveur absente ou invalide.',
      'editServer': 'Modifier l’adresse du serveur',
      'save': 'Enregistrer',
      'cancel': 'Annuler',
      'confirmServerChangeTitle': 'Changer de serveur ?',
      'confirmServerChange':
          'La connexion actuelle utilisera désormais la nouvelle adresse.',
      'resetConfiguration': 'Réinitialiser la configuration',
      'resetApplication': 'Réinitialiser complètement MyTMPOS',
      'resetConfigurationWarning': 'L’adresse du serveur et les préférences d’affichage seront réinitialisées.',
      'resetApplicationWarning': 'Cette action efface les paramètres et les données locales de MyTMPOS. Elle sera bloquée si des opérations hors ligne non synchronisées existent.',
      'typeReset': 'Saisissez RESET pour confirmer',
      'reset': 'Réinitialiser',
      'resetBlocked': 'Des opérations non synchronisées existent. Aucune donnée n’a été supprimée.',
      'resetFailure': 'La réinitialisation n’a pas abouti. Les données restantes sont conservées.',
      'resetComplete': 'La réinitialisation est terminée.',
      'storageStartupError': 'MyTMPOS ne peut pas lire sa configuration locale. Vos données n’ont pas été effacées.',
      'retry': 'Réessayer',
      'localHttpWarning': 'Une adresse HTTP n’est pas chiffrée. Pour un serveur distant, utilisez HTTPS.',
      'settingsSaved': 'Configuration enregistrée.',
      'storageFailed': 'Impossible d’enregistrer la configuration locale.',
      'serverSavedEvenIfUnavailable':
          'L’adresse reste enregistrée même si le serveur ne répond pas.',
      'testAgain': 'Réessayer le test',
      'diagnosticFailure': 'Le diagnostic n’a pas pu être terminé.',
      'platform': 'Système',
      'authTitle': 'Connexion TicketMarchand',
      'authIntro': 'Connectez-vous avec vos identifiants TicketMarchand.',
      'username': 'Nom d’utilisateur',
      'password': 'Mot de passe',
      'requiredField': 'Ce champ est obligatoire.',
      'signIn': 'Se connecter',
      'authenticated': 'Session MyTMPOS',
      'company': 'Entreprise',
      'companyProfile': 'Profil et accès',
      'cashierProfile': 'Profil de la caissière',
      'fullName': 'Nom complet',
      'email': 'Adresse e-mail',
      'phone': 'Téléphone',
      'companyName': 'Nom de l’entreprise',
      'timeZone': 'Fuseau horaire',
      'workLocation': 'Emplacement de travail',
      'chooseWorkLocation': 'À sélectionner',
      'changeWorkLocation': 'Changer d’emplacement',
      'confirmWorkLocationChange': 'Confirmer l’utilisation de {location} comme emplacement de travail ?',
      'workLocationChanged': 'L’emplacement de travail a été mis à jour.',
      'locationChangeNeedsNetwork': 'Une connexion au serveur est nécessaire pour vérifier vos droits avant de changer d’emplacement.',
      'locationCode': 'Code',
      'confirm': 'Confirmer',
      'accessRights': 'Droits d’accès',
      'permissionCount': '{count} autorisations',
      'subscription': 'Abonnement',
      'subscriptionActive': 'Actif',
      'subscriptionExpired': 'Expiré ou absent',
      'subscriptionExpires': 'Échéance',
      'subscriptionRestriction': 'L’abonnement est inactif. Les fonctionnalités soumises à abonnement seront restreintes.',
      'permittedLocations': 'Emplacements autorisés',
      'noLocations': 'Aucun emplacement autorisé',
      'permissions': 'Autorisations',
      'allPermissions': 'Toutes les autorisations administrateur',
      'manageDevices': 'Appareils autorisés',
      'devicesHelp': 'Les appareils révoqués ne peuvent plus renouveler leur session. Chaque utilisateur voit ses appareils ; le propriétaire et les administrateurs voient ceux de l’entreprise.',
      'deviceCurrent': 'Cet appareil',
      'deviceRevoked': 'Révoqué',
      'revokeDevice': 'Révoquer',
      'revokeDeviceConfirm': 'Cet appareil sera déconnecté et ne pourra plus renouveler sa session.',
      'deviceRevokedSuccess': 'L’appareil a été révoqué.',
      'pinSetupTitle': 'Protéger cette session',
      'pinSetupDescription': 'Créez un code PIN local à 6 chiffres pour déverrouiller MyTMPOS. Il ne remplace pas votre mot de passe TicketMarchand.',
      'pinLabel': 'Code PIN à 6 chiffres',
      'pinConfirm': 'Confirmer le code PIN',
      'enableBiometrics': 'Proposer la biométrie sur cet appareil',
      'pinUnlockTitle': 'Déverrouiller MyTMPOS',
      'pinUnlockRequired':
          'Un code PIN local est nécessaire pour ouvrir la session.',
      'pinSetupRequired': 'Configurez à nouveau le code PIN local.',
      'wrongPin': 'Code PIN incorrect.',
      'pinLocked': 'Trop de tentatives. Réessayez dans une minute.',
      'unlock': 'Déverrouiller',
      'biometricUnlock': 'Utiliser la biométrie',
      'biometricFailed': 'La vérification biométrique n’a pas abouti.',
      'offlineSession': 'Session hors ligne. Les données locales restent conservées ; une connexion sera nécessaire après 30 jours sans validation du serveur.',
      'offlineGraceExpired': 'La période hors ligne est expirée. Reconnectez-vous. Les opérations locales en attente ne sont pas supprimées.',
      'authHttpLocalWarning': 'La connexion HTTP n’est pas chiffrée. Les identifiants ne seront envoyés en HTTP que vers localhost, un domaine .test ou une adresse IP privée. Utilisez HTTPS pour un serveur distant.',
      'authStorageError': 'Impossible de restaurer la session sécurisée. Aucune donnée locale n’a été supprimée.',
      'signOut': 'Se déconnecter',
      'localLogoutComplete': 'Session effacée sur cet appareil. La révocation distante sera retentée lors de la prochaine connexion.',
      'lock': 'Verrouiller',
    },
  };
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => AppLocalizations.supportedLocales.any(
    (supported) => supported.languageCode == locale.languageCode,
  );

  @override
  Future<AppLocalizations> load(Locale locale) =>
      SynchronousFuture(AppLocalizations(locale));

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}
