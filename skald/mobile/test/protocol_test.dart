import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:skald/protocol.dart';

void main() {
  test('les UUID sont ceux du protocole', () {
    expect(serviceUuid, '5ca1d000-7b5e-4c6f-9a3d-2f1e8b6c0a11');
    expect(statusUuid, '5ca1d001-7b5e-4c6f-9a3d-2f1e8b6c0a11');
    expect(configUuid, '5ca1d002-7b5e-4c6f-9a3d-2f1e8b6c0a11');
    expect(commandUuid, '5ca1d003-7b5e-4c6f-9a3d-2f1e8b6c0a11');
  });

  test("l'état est relu toutes les 2 secondes", () {
    expect(statusPollInterval, const Duration(seconds: 2));
  });

  group('décodage de l\'état', () {
    test("décode l'exemple du protocole", () {
      final status = BadgeStatus.fromBytes(
        utf8.encode(
          '{"state":"config","battery":87,"pending":2,'
          '"provisioned":true,"link":"ok","fw":"1.0.0"}',
        ),
      );

      expect(status.state, 'config');
      expect(status.battery, 87);
      expect(status.pending, 2);
      expect(status.provisioned, isTrue);
      expect(status.link, 'ok');
      expect(status.firmware, '1.0.0');
    });

    test('conserve une valeur inconnue et ignore un champ en plus', () {
      final status = BadgeStatus.fromBytes(
        utf8.encode(
          '{"state":"charging","battery":5,"pending":0,"provisioned":false,'
          '"link":"dns_fail","fw":"2.0.0","extra":1}',
        ),
      );

      expect(status.state, 'charging');
      expect(status.link, 'dns_fail');
    });

    for (final (reason, content) in [
      ('un JSON invalide', '{"state":'),
      ('un JSON qui n\'est pas un objet', '[1,2]'),
      (
        'un champ manquant',
        '{"state":"idle","battery":87,"pending":2,"provisioned":true,'
            '"link":"ok"}',
      ),
      (
        'un champ du mauvais type',
        '{"state":"idle","battery":"87","pending":2,"provisioned":true,'
            '"link":"ok","fw":"1.0.0"}',
      ),
    ]) {
      test('refuse $reason', () {
        expect(
          () => BadgeStatus.fromBytes(utf8.encode(content)),
          throwsFormatException,
        );
      });
    }

    test('refuse des octets qui ne sont pas de l\'UTF-8', () {
      expect(
        () => BadgeStatus.fromBytes([0xff, 0xfe, 0x7b]),
        throwsFormatException,
      );
    });
  });

  group('encodage des réglages', () {
    test("produit le JSON de l'exemple du protocole", () {
      const config = BadgeConfig(
        ssid: 'MaBox',
        password: 'motdepasse',
        url: 'https://skald.example.org',
        token: 'abc123',
      );

      expect(
        utf8.decode(config.toBytes()),
        '{"ssid":"MaBox","pass":"motdepasse",'
        '"url":"https://skald.example.org","token":"abc123"}',
      );
    });

    test('encode les accents en UTF-8 et échappe les guillemets', () {
      const config = BadgeConfig(
        ssid: 'Café "du coin"',
        password: 'é',
        url: 'http://192.168.1.10:8000',
        token: 't',
      );

      final bytes = config.toBytes();
      final decoded = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;

      expect(decoded, {
        'ssid': 'Café "du coin"',
        'pass': 'é',
        'url': 'http://192.168.1.10:8000',
        'token': 't',
      });
      // « é » occupe 2 octets en UTF-8 : la taille compte des octets.
      expect(bytes.length, greaterThan(utf8.decode(bytes).length));
    });
  });

  group('commandes', () {
    test('time= porte l\'heure Unix en secondes', () {
      final now = DateTime.fromMillisecondsSinceEpoch(
        1764600000999,
        isUtc: true,
      );

      expect(timeCommand(now), 'time=1764600000');
    });

    test('time= ne dépend pas du fuseau horaire du téléphone', () {
      final utc = DateTime.utc(2026, 12, 1, 12);

      expect(timeCommand(utc.toLocal()), timeCommand(utc));
    });

    test('sync et reset sont ceux du protocole', () {
      expect(syncCommand, 'sync');
      expect(resetCommand, 'reset');
    });
  });
}
