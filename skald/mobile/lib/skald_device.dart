/// Interfaces qui isolent le Bluetooth du reste de l'app.
///
/// L'implémentation réelle est dans `ble_skald_device.dart` ; les tests
/// utilisent un double (`test/fakes.dart`).
library;

import 'protocol.dart';

/// Un insigne en mode réglage, connecté à l'app.
abstract class SkaldDevice {
  /// Nom annoncé par l'insigne (`Skald-XXXX`).
  String get name;

  Future<BadgeStatus> readStatus();

  /// Envoie les réglages. Exige un lien chiffré : l'appairage peut être
  /// demandé à ce moment-là.
  Future<void> writeConfig(BadgeConfig config);

  /// Envoie une commande du protocole (`time=…`, `sync`, `reset`).
  Future<void> sendCommand(String command);

  Future<void> disconnect();
}

/// Recherche des insignes et connexion.
abstract class SkaldBluetooth {
  /// Recherche les insignes en mode réglage pendant quelques secondes.
  ///
  /// Émet la liste des insignes trouvés à mesure qu'elle grandit, puis se
  /// termine. Émet une [SkaldException] si la recherche est impossible.
  Stream<List<FoundBadge>> scan();

  Future<SkaldDevice> connect(FoundBadge badge);
}

/// Un insigne vu pendant la recherche.
class FoundBadge {
  const FoundBadge({required this.id, required this.name});

  /// Identifiant Bluetooth donné par le système.
  final String id;

  /// Nom annoncé (`Skald-XXXX`).
  final String name;
}

/// Les échecs que l'app sait expliquer à l'utilisateur.
enum SkaldError {
  bluetoothOff,
  bluetoothUnsupported,
  permissionDenied,

  /// Android 11 et antérieur : la recherche exige la localisation activée.
  locationOff,
  connectionFailed,

  /// L'appareil ne propose pas le service Skald attendu.
  notASkaldBadge,
  disconnected,
  pairingFailed,

  /// L'état lu ne respecte pas le protocole.
  invalidStatus,
  other,
}

class SkaldException implements Exception {
  const SkaldException(this.error);

  final SkaldError error;

  @override
  String toString() => 'SkaldException(${error.name})';
}
