import 'package:flutter_test/flutter_test.dart';
import 'package:skald/skald_device.dart';
import 'package:skald/texts.dart';

void main() {
  group('résultat du test de connexion', () {
    test('chaque valeur du protocole est traduite en clair', () {
      expect(linkLabel('unknown'), 'Connexion pas encore testée');
      expect(linkLabel('testing'), 'Test de connexion en cours…');
      expect(linkLabel('ok'), 'Connexion réussie');
      expect(
        linkLabel('wifi_fail'),
        'Wi-Fi injoignable ou mot de passe incorrect',
      );
      expect(linkLabel('server_fail'), 'Serveur injoignable');
      expect(linkLabel('auth_fail'), 'Jeton refusé');
    });

    test('une valeur inconnue reste affichée', () {
      expect(linkLabel('dns_fail'), contains('dns_fail'));
    });

    test('seuls les échecs sont des erreurs, avec un conseil', () {
      for (final link in ['wifi_fail', 'server_fail', 'auth_fail']) {
        expect(isLinkFailure(link), isTrue, reason: link);
        expect(linkAdvice(link), isNotNull, reason: link);
      }
      for (final link in ['unknown', 'testing', 'ok', 'dns_fail']) {
        expect(isLinkFailure(link), isFalse, reason: link);
        expect(linkAdvice(link), isNull, reason: link);
      }
    });
  });

  test("chaque état de l'insigne est traduit", () {
    expect(stateLabel('idle'), 'Au repos');
    expect(stateLabel('recording'), 'Enregistrement en cours');
    expect(stateLabel('paused'), 'Enregistrement en pause');
    expect(stateLabel('syncing'), 'Envoi des enregistrements en cours');
    expect(stateLabel('config'), 'Mode réglage');
    expect(stateLabel('charging'), contains('charging'));
  });

  test('le nombre d\'enregistrements en attente est accordé', () {
    expect(pendingLabel(0), 'Aucun enregistrement en attente');
    expect(pendingLabel(1), '1 enregistrement en attente');
    expect(pendingLabel(2), '2 enregistrements en attente');
  });

  test('chaque erreur a un message qui se termine par une phrase complète', () {
    for (final error in SkaldError.values) {
      expect(errorMessage(error), endsWith('.'), reason: error.name);
    }
  });
}
