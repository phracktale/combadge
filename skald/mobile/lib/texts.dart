/// Traduction en clair des valeurs du protocole et des erreurs.
library;

import 'package:flutter/foundation.dart';

import 'skald_device.dart';

/// Phrase d'aide affichée sur l'écran de recherche et après une déconnexion.
const configModeHelp =
    "Pour mettre l'insigne en mode réglage, appuyez dessus 4\u00A0secondes "
    "lorsqu'il est au repos\u00A0; un insigne pas encore configuré y est "
    'automatiquement.';

String stateLabel(String state) => switch (state) {
  'idle' => 'Au repos',
  'recording' => 'Enregistrement en cours',
  'paused' => 'Enregistrement en pause',
  'syncing' => 'Envoi des enregistrements en cours',
  'config' => 'Mode réglage',
  _ => 'État inconnu ($state)',
};

/// Résultat du dernier test de connexion, en clair.
String linkLabel(String link) => switch (link) {
  'unknown' => 'Connexion pas encore testée',
  'testing' => 'Test de connexion en cours…',
  'ok' => 'Connexion réussie',
  'wifi_fail' => 'Wi-Fi injoignable ou mot de passe incorrect',
  'server_fail' => 'Serveur injoignable',
  'auth_fail' => 'Jeton refusé',
  _ => 'Résultat du test inconnu ($link)',
};

/// Ce que l'utilisateur peut faire quand le test de connexion a échoué.
String? linkAdvice(String link) => switch (link) {
  'wifi_fail' =>
    'Vérifiez le nom du Wi-Fi et son mot de passe, puis rapprochez '
        "l'insigne de la box. L'insigne ne capte que le Wi-Fi 2,4\u00A0GHz.",
  'server_fail' =>
    "Vérifiez l'adresse du serveur et assurez-vous qu'il est en ligne.",
  'auth_fail' =>
    "Vérifiez le jeton. En cas de doute, créez-en un nouveau dans "
        "l'interface web du serveur.",
  _ => null,
};

bool isLinkFailure(String link) =>
    link == 'wifi_fail' || link == 'server_fail' || link == 'auth_fail';

String pendingLabel(int pending) => switch (pending) {
  0 => 'Aucun enregistrement en attente',
  1 => '1 enregistrement en attente',
  _ => '$pending enregistrements en attente',
};

String foundBadgesLabel(int count) => switch (count) {
  0 => 'Aucun insigne trouvé',
  1 => '1 insigne trouvé',
  _ => '$count insignes trouvés',
};

/// Message d'erreur qui dit ce qui s'est passé et quoi faire.
String errorMessage(SkaldError error) => switch (error) {
  SkaldError.bluetoothOff =>
    'Le Bluetooth est éteint. Activez-le dans les réglages du téléphone, '
        'puis relancez la recherche.',
  SkaldError.bluetoothUnsupported =>
    "Ce téléphone ne permet pas d'utiliser le Bluetooth basse consommation, "
        "nécessaire pour régler l'insigne.",
  SkaldError.permissionDenied => _permissionMessage(),
  SkaldError.locationOff =>
    'Sur cette version d\'Android, la recherche Bluetooth exige que la '
        'localisation du téléphone soit activée. Activez-la, puis relancez la '
        "recherche. Skald n'utilise pas votre position.",
  SkaldError.connectionFailed =>
    "Impossible de se connecter à l'insigne. Rapprochez le téléphone, "
        "vérifiez que l'insigne est toujours en mode réglage, puis réessayez.",
  SkaldError.notASkaldBadge =>
    "Cet appareil ne répond pas comme un insigne Skald. Mettez à jour "
        "l'application ou le firmware de l'insigne, puis réessayez.",
  SkaldError.disconnected =>
    "L'insigne s'est déconnecté. Il quitte le mode réglage après 3\u00A0minutes "
        'sans connexion.',
  SkaldError.pairingFailed =>
    "L'insigne n'a pas pu être appairé, or l'envoi des réglages exige un "
        "lien chiffré. Réessayez et acceptez la demande d'appairage. Si "
        "l'échec persiste, ouvrez les réglages Bluetooth du téléphone, "
        "choisissez d'oublier l'insigne, puis reconnectez-vous.",
  SkaldError.invalidStatus =>
    "L'état envoyé par l'insigne est illisible. Mettez à jour "
        "l'application ou le firmware de l'insigne.",
  SkaldError.other =>
    "L'opération a échoué. Rapprochez le téléphone de l'insigne et "
        'réessayez.',
};

String _permissionMessage() {
  if (defaultTargetPlatform == TargetPlatform.iOS) {
    return "Skald n'est pas autorisé à utiliser le Bluetooth. Ouvrez "
        'Réglages, puis Skald, activez Bluetooth et relancez la recherche.';
  }
  return "Skald n'est pas autorisé à rechercher les appareils Bluetooth. "
      'Ouvrez les réglages du téléphone, puis Applications, Skald, '
      'Autorisations, et autorisez «\u00A0Appareils à proximité\u00A0» '
      '(«\u00A0Position\u00A0» sur Android\u00A011 et versions antérieures, où le '
      "système l'exige pour le Bluetooth\u00A0: Skald n'utilise pas votre "
      'position). Relancez ensuite la recherche.';
}
