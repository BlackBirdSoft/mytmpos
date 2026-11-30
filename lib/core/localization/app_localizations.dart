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
