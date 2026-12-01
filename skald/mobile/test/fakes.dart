/// Doubles de test : remplacent le Bluetooth réel.
library;

import 'package:skald/protocol.dart';
import 'package:skald/skald_device.dart';

/// État d'exemple du protocole, modifiable champ par champ.
BadgeStatus statusWith({
  String state = 'config',
  int battery = 87,
  int pending = 2,
  bool provisioned = true,
  String link = 'ok',
  String firmware = '1.0.0',
}) => BadgeStatus(
  state: state,
  battery: battery,
  pending: pending,
  provisioned: provisioned,
  link: link,
  firmware: firmware,
);

/// Insigne simulé : retient ce que l'app lui envoie et imite les réactions
/// du firmware décrites dans le protocole.
class FakeSkaldDevice implements SkaldDevice {
  @override
  String name = 'Skald-A1B2';

  BadgeStatus status = statusWith();
  final commands = <String>[];
  final configs = <BadgeConfig>[];

  /// Vrai quand le lien est rompu : tout appel échoue.
  bool connectionLost = false;
  bool disconnectCalled = false;

  /// Erreur renvoyée par la prochaine écriture de réglages.
  SkaldError? writeConfigError;

  /// Erreur renvoyée par les lectures d'état.
  SkaldError? statusError;

  void _checkConnection() {
    if (connectionLost) throw const SkaldException(SkaldError.disconnected);
  }

  @override
  Future<BadgeStatus> readStatus() async {
    _checkConnection();
    if (statusError != null) throw SkaldException(statusError!);
    return status;
  }

  @override
  Future<void> writeConfig(BadgeConfig config) async {
    _checkConnection();
    if (writeConfigError != null) throw SkaldException(writeConfigError!);
    configs.add(config);
    // L'insigne enregistre les réglages puis teste la connexion.
    status = statusWith(link: 'testing');
  }

  @override
  Future<void> sendCommand(String command) async {
    _checkConnection();
    commands.add(command);
    if (command == syncCommand) connectionLost = true;
    if (command == resetCommand) {
      status = statusWith(provisioned: false, link: 'unknown');
    }
  }

  @override
  Future<void> disconnect() async => disconnectCalled = true;
}

class FakeSkaldBluetooth implements SkaldBluetooth {
  final device = FakeSkaldDevice();
  List<FoundBadge> badges = [];
  SkaldError? scanError;
  SkaldError? connectError;
  int scanCount = 0;

  @override
  Stream<List<FoundBadge>> scan() async* {
    scanCount++;
    if (scanError != null) throw SkaldException(scanError!);
    yield badges;
    await Future<void>.delayed(const Duration(seconds: 1));
  }

  @override
  Future<SkaldDevice> connect(FoundBadge badge) async {
    if (connectError != null) throw SkaldException(connectError!);
    device.name = badge.name;
    return device;
  }
}
