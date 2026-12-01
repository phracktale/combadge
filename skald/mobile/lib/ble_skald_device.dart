/// Implémentation réelle du Bluetooth, avec `flutter_blue_plus`.
///
/// C'est le seul fichier qui dépend du greffon : le reste de l'app ne connaît
/// que les interfaces de `skald_device.dart`.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import 'protocol.dart';
import 'skald_device.dart';

/// Régime de licence déclaré au greffon `flutter_blue_plus` (obligatoire depuis
/// sa version 2).
///
/// - [License.nonprofit] : usage personnel, association, enseignement. Gratuit.
/// - [License.commercial] : tout usage par ou pour une structure à but lucratif,
///   développement et essais compris. Licence payante, à acheter auprès de
///   l'éditeur du greffon avant de changer cette ligne.
///
/// Voir la section « Dépendance Bluetooth » du README.
const _fbpLicense = License.nonprofit;

class BleSkaldBluetooth implements SkaldBluetooth {
  static const _scanDuration = Duration(seconds: 8);

  @override
  Stream<List<FoundBadge>> scan() async* {
    await _checkBluetoothIsReady();
    try {
      // Le filtre sur le service ne garde que les insignes en mode réglage.
      await FlutterBluePlus.startScan(
        withServices: [Guid(serviceUuid)],
        timeout: _scanDuration,
      );
    } on Exception catch (error) {
      throw _translate(error);
    }
    try {
      // Le greffon arrête lui-même la recherche à la fin du délai.
      while (FlutterBluePlus.isScanningNow) {
        yield _foundBadges();
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      yield _foundBadges();
    } finally {
      // Atteint aussi quand l'écran abandonne la recherche en cours.
      await FlutterBluePlus.stopScan();
    }
  }

  List<FoundBadge> _foundBadges() => [
    for (final result in FlutterBluePlus.lastScanResults)
      FoundBadge(
        id: result.device.remoteId.str,
        name: result.advertisementData.advName.isNotEmpty
            ? result.advertisementData.advName
            : 'Insigne Skald',
      ),
  ];

  Future<void> _checkBluetoothIsReady() async {
    if (!await FlutterBluePlus.isSupported) {
      throw const SkaldException(SkaldError.bluetoothUnsupported);
    }
    // Sur iOS, l'état reste « unknown » tant que l'utilisateur n'a pas répondu
    // à la demande d'autorisation : on lui laisse le temps de la lire.
    final state = await FlutterBluePlus.adapterState
        .firstWhere(
          (state) =>
              state != BluetoothAdapterState.unknown &&
              state != BluetoothAdapterState.turningOn,
        )
        .timeout(
          const Duration(seconds: 30),
          onTimeout: () => BluetoothAdapterState.off,
        );
    switch (state) {
      case BluetoothAdapterState.on:
        return;
      case BluetoothAdapterState.unauthorized:
        throw const SkaldException(SkaldError.permissionDenied);
      case BluetoothAdapterState.unavailable:
        throw const SkaldException(SkaldError.bluetoothUnsupported);
      default:
        throw const SkaldException(SkaldError.bluetoothOff);
    }
  }

  @override
  Future<SkaldDevice> connect(FoundBadge badge) async {
    final device = BluetoothDevice.fromId(badge.id);
    try {
      await device.connect(
        license: _fbpLicense,
        timeout: const Duration(seconds: 15),
      );
      final services = await device.discoverServices();
      final characteristics = [
        for (final service in services)
          if (service.uuid == Guid(serviceUuid)) ...service.characteristics,
      ];
      BluetoothCharacteristic find(String uuid) => characteristics.firstWhere(
        (characteristic) => characteristic.uuid == Guid(uuid),
        orElse: () => throw const SkaldException(SkaldError.notASkaldBadge),
      );
      return BleSkaldDevice(
        device: device,
        name: badge.name,
        status: find(statusUuid),
        config: find(configUuid),
        command: find(commandUuid),
      );
    } on Exception catch (error) {
      await device.disconnect().catchError((_) {});
      final translated = _translate(error);
      throw translated.error == SkaldError.other
          ? const SkaldException(SkaldError.connectionFailed)
          : translated;
    }
  }
}

class BleSkaldDevice implements SkaldDevice {
  BleSkaldDevice({
    required this._device,
    required this.name,
    required this._status,
    required this._config,
    required this._command,
  });

  final BluetoothDevice _device;
  final BluetoothCharacteristic _status;
  final BluetoothCharacteristic _config;
  final BluetoothCharacteristic _command;

  @override
  final String name;

  @override
  Future<BadgeStatus> readStatus() =>
      _guard(() async => BadgeStatus.fromBytes(await _status.read()));

  @override
  Future<void> sendCommand(String command) =>
      _guard(() => _command.write(ascii.encode(command)));

  @override
  Future<void> writeConfig(BadgeConfig config) => _guard(() async {
    final bytes = config.toBytes();
    try {
      await _writeConfigBytes(bytes);
    } on FlutterBluePlusException catch (error) {
      final isAndroid = defaultTargetPlatform == TargetPlatform.android;
      if (!isAndroid || !_isPairingError(error)) rethrow;
      // iOS appaire tout seul puis rejoue l'écriture. Android refuse parfois
      // la première écriture : on demande l'appairage, puis on réessaie une
      // seule fois.
      await _device.createBond();
      await _writeConfigBytes(bytes);
    }
  });

  /// Écriture longue : le JSON dépasse la taille d'un paquet BLE.
  ///
  /// Le délai est large car l'utilisateur peut devoir répondre à la demande
  /// d'appairage du téléphone avant que l'écriture n'aboutisse.
  Future<void> _writeConfigBytes(List<int> bytes) =>
      _config.write(bytes, allowLongWrite: true, timeout: 60);

  @override
  Future<void> disconnect() => _device.disconnect().catchError((_) {});

  /// Traduit les erreurs du greffon en [SkaldException].
  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on Exception catch (error) {
      if (_device.isDisconnected) {
        throw const SkaldException(SkaldError.disconnected);
      }
      throw _translate(error);
    }
  }
}

/// Codes d'erreur ATT signalant un lien non chiffré ou non authentifié
/// (identiques sur Android et iOS), plus `GATT_AUTH_FAIL` (137) d'Android.
const _pairingErrorCodes = {5, 8, 15, 137};

bool _isPairingError(FlutterBluePlusException error) {
  if (error.platform == ErrorPlatform.fbp) {
    return error.code == FbpErrorCode.createBondFailed.index;
  }
  return _pairingErrorCodes.contains(error.code);
}

SkaldException _translate(Exception error) {
  if (error is SkaldException) return error;
  debugPrint('Erreur Bluetooth : $error');
  if (error is FormatException) {
    return const SkaldException(SkaldError.invalidStatus);
  }
  if (error is PlatformException) {
    // Le greffon ne fournit pas de code pour ces refus : on reconnaît son
    // message. À revérifier à chaque montée de version du greffon.
    final message = error.message ?? '';
    if (message.contains('Permission')) {
      return const SkaldException(SkaldError.permissionDenied);
    }
    if (message.contains('Location services')) {
      return const SkaldException(SkaldError.locationOff);
    }
  }
  if (error is FlutterBluePlusException) {
    if (_isPairingError(error)) {
      return const SkaldException(SkaldError.pairingFailed);
    }
    if (error.platform == ErrorPlatform.fbp) {
      if (error.code == FbpErrorCode.deviceIsDisconnected.index) {
        return const SkaldException(SkaldError.disconnected);
      }
      if (error.code == FbpErrorCode.adapterIsOff.index) {
        return const SkaldException(SkaldError.bluetoothOff);
      }
    }
  }
  return const SkaldException(SkaldError.other);
}
