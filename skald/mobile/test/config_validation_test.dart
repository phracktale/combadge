import 'package:flutter_test/flutter_test.dart';
import 'package:skald/config_validation.dart';
import 'package:skald/protocol.dart';

void main() {
  group('champs requis', () {
    test('le nom du Wi-Fi est requis', () {
      expect(validateSsid(''), isNotNull);
      expect(validateSsid('MaBox'), isNull);
    });

    test('le jeton est requis', () {
      expect(validateToken(''), isNotNull);
      expect(validateToken('   '), isNotNull);
      expect(validateToken('abc123'), isNull);
    });
  });

  group('adresse du serveur', () {
    for (final url in [
      'https://skald.example.org',
      'http://skald.example.org',
      'http://192.168.1.10:8000',
      'https://example.org/skald',
      // La barre finale et les espaces sont retirés avant l'envoi.
      'https://skald.example.org/',
      '  https://skald.example.org  ',
    ]) {
      test('accepte « $url »', () {
        expect(validateServerUrl(url), isNull);
      });
    }

    for (final url in [
      '',
      '   ',
      'skald.example.org',
      'ftp://skald.example.org',
      'https://',
      'https:/skald.example.org',
      'https://skald example.org',
      'https://skald.example.org/?a=1',
      'https://skald.example.org/#haut',
    ]) {
      test('refuse « $url »', () {
        expect(validateServerUrl(url), isNotNull);
      });
    }

    test('la normalisation retire espaces et barres finales', () {
      expect(
        normalizeServerUrl(' https://skald.example.org// '),
        'https://skald.example.org',
      );
      expect(
        normalizeServerUrl('https://example.org/skald/'),
        'https://example.org/skald',
      );
      expect(
        normalizeServerUrl('https://skald.example.org'),
        'https://skald.example.org',
      );
    });
  });

  group('taille des réglages', () {
    BadgeConfig configWithToken(String token) => BadgeConfig(
      ssid: 'MaBox',
      password: 'secret',
      url: 'https://a.fr',
      token: token,
    );

    // Octets occupés par tout ce qui n'est pas le jeton.
    final overhead = configWithToken('').toBytes().length;

    test('accepte exactement 500 octets', () {
      final config = configWithToken('x' * (maxConfigBytes - overhead));

      expect(config.toBytes().length, 500);
      expect(validateConfigSize(config), isNull);
    });

    test('refuse 501 octets et indique la taille', () {
      final config = configWithToken('x' * (maxConfigBytes - overhead + 1));

      expect(validateConfigSize(config), contains('501 octets'));
    });

    test('compte des octets, pas des caractères', () {
      // 250 « é » font 500 octets à eux seuls.
      final config = configWithToken('é' * 250);

      expect(validateConfigSize(config), isNotNull);
    });
  });
}
