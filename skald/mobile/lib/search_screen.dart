import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'badge_screen.dart';
import 'skald_device.dart';
import 'texts.dart';
import 'widgets.dart';

/// Premier écran : recherche des insignes en mode réglage.
///
/// La recherche ne démarre qu'à la demande : la demande d'autorisation
/// Bluetooth du système arrive ainsi après l'explication, jamais au lancement.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, required this.bluetooth});

  final SkaldBluetooth bluetooth;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  StreamSubscription<List<FoundBadge>>? _scan;
  List<FoundBadge> _badges = [];
  bool _scanning = false;

  /// Vrai dès qu'une recherche a été lancée.
  bool _searched = false;

  /// Insigne en cours de connexion.
  FoundBadge? _connecting;
  SkaldError? _error;

  @override
  void dispose() {
    _scan?.cancel();
    super.dispose();
  }

  void _startScan() {
    setState(() {
      _scanning = true;
      _searched = true;
      _badges = [];
      _error = null;
    });
    _scan = widget.bluetooth.scan().listen(
      (badges) => setState(() => _badges = badges),
      onError: (Object error) => setState(() {
        _error = error is SkaldException ? error.error : SkaldError.other;
      }),
      onDone: () => setState(() => _scanning = false),
    );
  }

  Future<void> _connect(FoundBadge badge) async {
    setState(() {
      _connecting = badge;
      _scanning = false;
      _error = null;
    });
    // Annuler l'écoute arrête la recherche en cours.
    await _scan?.cancel();
    try {
      final device = await widget.bluetooth.connect(badge);
      if (!mounted) {
        await device.disconnect();
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => BadgeScreen(device: device)),
      );
      if (!mounted) return;
      // Au retour, l'insigne est déconnecté : la liste n'est plus à jour.
      setState(() {
        _connecting = null;
        _badges = [];
        _searched = false;
      });
    } on SkaldException catch (exception) {
      if (!mounted) return;
      setState(() {
        _connecting = null;
        _error = exception.error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _scanning || _connecting != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Skald')),
      body: PageBody(
        children: [
          const SectionTitle('Rechercher votre insigne'),
          const Text(configModeHelp),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: busy ? null : _startScan,
            icon: const Icon(Icons.bluetooth_searching),
            label: Text(
              _searched ? 'Relancer la recherche' : 'Rechercher mon insigne',
            ),
          ),
          const SizedBox(height: 8),
          _buildProgress(),
          for (final badge in _badges)
            Card(
              child: ListTile(
                leading: const Icon(Icons.bluetooth),
                title: Text(badge.name),
                subtitle: const Text('Se connecter à cet insigne'),
                trailing: const Icon(Icons.chevron_right),
                onTap: _connecting == null ? () => _connect(badge) : null,
              ),
            ),
        ],
      ),
    );
  }

  /// Où en est la recherche : une seule zone, annoncée à chaque changement.
  Widget _buildProgress() {
    final connecting = _connecting;
    if (_error != null) {
      return Notice(errorMessage(_error!), isError: true);
    }
    if (connecting != null) {
      return IconLine(
        icon: Icons.bluetooth_connected,
        text: 'Connexion à ${connecting.name}…',
        liveRegion: true,
      );
    }
    if (_scanning) {
      return IconLine(
        icon: Icons.bluetooth_searching,
        text: _badges.isEmpty
            ? 'Recherche en cours…'
            : 'Recherche en cours… ${foundBadgesLabel(_badges.length)}',
        liveRegion: true,
      );
    }
    if (!_searched) return const SizedBox.shrink();
    if (_badges.isEmpty) {
      return IconLine(
        icon: Icons.search_off,
        text: foundBadgesLabel(0),
        details:
            "Vérifiez que l'insigne est en mode réglage et à quelques mètres "
            'du téléphone, puis relancez la recherche.',
        liveRegion: true,
      );
    }
    return IconLine(
      icon: Icons.check_circle_outline,
      text: foundBadgesLabel(_badges.length),
      details: 'Choisissez votre insigne dans la liste.',
      liveRegion: true,
    );
  }
}
