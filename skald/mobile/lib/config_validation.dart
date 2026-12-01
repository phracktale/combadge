/// Validation du formulaire de réglages.
///
/// Chaque fonction renvoie `null` si la valeur est correcte, sinon un message
/// qui dit à l'utilisateur quoi corriger.
library;

import 'protocol.dart';

String? validateSsid(String ssid) =>
    ssid.isEmpty ? 'Saisissez le nom de votre réseau Wi-Fi.' : null;

String? validateToken(String token) => token.trim().isEmpty
    ? "Saisissez le jeton de l'appareil, créé dans l'interface web du serveur."
    : null;

/// Retire les espaces autour de l'adresse et les barres finales : le protocole
/// attend une adresse sans barre finale, inutile d'en faire une erreur.
String normalizeServerUrl(String input) =>
    input.trim().replaceFirst(RegExp(r'/+$'), '');

String? validateServerUrl(String input) {
  final url = normalizeServerUrl(input);
  if (url.isEmpty) {
    return "Saisissez l'adresse du serveur, par exemple "
        'https://skald.example.org';
  }
  final uri = Uri.tryParse(url);
  final isHttp = uri != null && (uri.isScheme('http') || uri.isScheme('https'));
  if (!isHttp || uri.host.isEmpty || url.contains(' ')) {
    return "L'adresse doit commencer par https:// ou http://, par exemple "
        'https://skald.example.org';
  }
  if (uri.hasQuery || uri.hasFragment) {
    return "L'adresse ne doit contenir ni «\u00A0?\u00A0» ni «\u00A0#\u00A0».";
  }
  return null;
}

/// Vérifie que le JSON final tient dans la limite du protocole.
String? validateConfigSize(BadgeConfig config) {
  final size = config.toBytes().length;
  if (size <= maxConfigBytes) return null;
  return 'Les réglages sont trop longs pour l\'insigne ($size octets, '
      '$maxConfigBytes au maximum). Vérifiez que le jeton et l\'adresse du '
      'serveur ne contiennent pas de texte en trop.';
}
