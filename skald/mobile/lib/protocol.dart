/// Contrat BLE entre l'app et l'insigne.
///
/// Référence : `skald/docs/protocole.md`, section 3. Toute évolution commence
/// dans ce document, puis se reporte ici.
library;

import 'dart:convert';

const serviceUuid = '5ca1d000-7b5e-4c6f-9a3d-2f1e8b6c0a11';
const statusUuid = '5ca1d001-7b5e-4c6f-9a3d-2f1e8b6c0a11';
const configUuid = '5ca1d002-7b5e-4c6f-9a3d-2f1e8b6c0a11';
const commandUuid = '5ca1d003-7b5e-4c6f-9a3d-2f1e8b6c0a11';

/// L'app relit l'état à cet intervalle (l'insigne n'envoie pas de notification).
const statusPollInterval = Duration(seconds: 2);

/// Taille maximale, en octets, du JSON de réglages.
const maxConfigBytes = 500;

const syncCommand = 'sync';
const resetCommand = 'reset';

/// Commande qui règle l'horloge de l'insigne (secondes Unix, UTC).
String timeCommand(DateTime now) =>
    'time=${now.millisecondsSinceEpoch ~/ 1000}';

/// État lu sur l'insigne.
///
/// `state` et `link` restent des chaînes : une valeur ajoutée par un firmware
/// plus récent s'affiche alors comme « inconnue » au lieu de bloquer l'app.
class BadgeStatus {
  const BadgeStatus({
    required this.state,
    required this.battery,
    required this.pending,
    required this.provisioned,
    required this.link,
    required this.firmware,
  });

  /// `idle`, `recording`, `paused`, `syncing` ou `config`.
  final String state;

  /// Niveau de batterie, de 0 à 100.
  final int battery;

  /// Nombre d'enregistrements en attente d'envoi.
  final int pending;

  /// Vrai si le Wi-Fi, le serveur et le jeton sont enregistrés.
  final bool provisioned;

  /// Résultat du dernier test de connexion : `unknown`, `testing`, `ok`,
  /// `wifi_fail`, `server_fail` ou `auth_fail`.
  final String link;

  /// Version du firmware.
  final String firmware;

  /// Décode le JSON UTF-8 de la caractéristique « État ».
  ///
  /// Lève une [FormatException] si le contenu ne respecte pas le contrat.
  factory BadgeStatus.fromBytes(List<int> bytes) {
    final json = jsonDecode(utf8.decode(bytes));
    if (json case {
      'state': final String state,
      'battery': final int battery,
      'pending': final int pending,
      'provisioned': final bool provisioned,
      'link': final String link,
      'fw': final String firmware,
    }) {
      return BadgeStatus(
        state: state,
        battery: battery,
        pending: pending,
        provisioned: provisioned,
        link: link,
        firmware: firmware,
      );
    }
    throw const FormatException("État de l'insigne incomplet");
  }
}

/// Réglages envoyés à l'insigne.
class BadgeConfig {
  const BadgeConfig({
    required this.ssid,
    required this.password,
    required this.url,
    required this.token,
  });

  /// Nom du réseau Wi-Fi.
  final String ssid;

  /// Mot de passe du Wi-Fi (vide pour un réseau ouvert).
  final String password;

  /// Adresse de base du serveur, en http(s), sans barre finale.
  final String url;

  /// Jeton de l'appareil, créé dans l'interface web du serveur.
  final String token;

  /// Encode le JSON UTF-8 de la caractéristique « Réglages ».
  List<int> toBytes() => utf8.encode(
    jsonEncode({'ssid': ssid, 'pass': password, 'url': url, 'token': token}),
  );
}
