import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'config_validation.dart';
import 'protocol.dart';
import 'skald_device.dart';
import 'texts.dart';
import 'widgets.dart';

/// Second écran : état de l'insigne connecté, réglages, synchronisation.
class BadgeScreen extends StatefulWidget {
  const BadgeScreen({super.key, required this.device});

  final SkaldDevice device;

  @override
  State<BadgeScreen> createState() => _BadgeScreenState();
}

/// Où en est la session avec l'insigne.
enum _Session {
  active,

  /// La commande `sync` est partie : l'insigne s'est déconnecté, c'est normal.
  syncStarted,

  /// L'insigne s'est déconnecté avant de confirmer la commande `sync`.
  lostDuringSync,
  lost,
}

class _BadgeScreenState extends State<BadgeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _scroll = ScrollController();
  final _ssid = TextEditingController();
  final _password = TextEditingController();
  final _url = TextEditingController();
  final _token = TextEditingController();
  final _ssidFocus = FocusNode();
  final _urlFocus = FocusNode();
  final _tokenFocus = FocusNode();

  Timer? _statusTimer;
  _Session _session = _Session.active;
  BadgeStatus? _status;
  SkaldError? _statusError;

  /// Vrai pendant une lecture d'état, pour ne pas en lancer deux à la fois.
  bool _reading = false;

  /// Vrai pendant une action de l'utilisateur : les boutons sont désactivés.
  bool _busy = false;
  bool _showPassword = false;

  /// Résultat de la dernière action, affiché en haut de l'écran.
  ({String text, bool isError})? _notice;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    widget.device.disconnect();
    for (final controller in [_ssid, _password, _url, _token]) {
      controller.dispose();
    }
    for (final focus in [_ssidFocus, _urlFocus, _tokenFocus]) {
      focus.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    // Le protocole demande de régler l'horloge de l'insigne à chaque connexion.
    try {
      await widget.device.sendCommand(timeCommand(DateTime.now()));
    } on SkaldException catch (exception) {
      _showStatusError(exception.error);
    }
    await _refreshStatus();
    if (!mounted) return;
    _statusTimer = Timer.periodic(statusPollInterval, (_) => _refreshStatus());
  }

  Future<void> _refreshStatus() async {
    if (_reading || !mounted || _session != _Session.active) return;
    _reading = true;
    try {
      final status = await widget.device.readStatus();
      if (!mounted) return;
      setState(() {
        _status = status;
        _statusError = null;
      });
    } on SkaldException catch (exception) {
      _showStatusError(exception.error);
    } finally {
      _reading = false;
    }
  }

  void _showStatusError(SkaldError error) {
    if (error == SkaldError.disconnected) {
      _endSession(_Session.lost);
    } else if (mounted) {
      setState(() => _statusError = error);
    }
  }

  void _endSession(_Session session) {
    _statusTimer?.cancel();
    if (mounted) setState(() => _session = session);
  }

  /// Exécute une action sur l'insigne, boutons désactivés entre-temps.
  /// Renvoie l'erreur rencontrée, ou `null` si tout s'est bien passé.
  Future<SkaldError?> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      await action();
      return null;
    } on SkaldException catch (exception) {
      return exception.error;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Affiche le résultat d'une action en haut de l'écran, à côté de l'état.
  void _showNotice(String text, {bool isError = false}) {
    if (!mounted) return;
    setState(() => _notice = (text: text, isError: isError));
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _sendConfig() async {
    if (!_formKey.currentState!.validate()) {
      _focusFirstInvalidField();
      return;
    }
    final config = BadgeConfig(
      ssid: _ssid.text,
      password: _password.text,
      url: normalizeServerUrl(_url.text),
      token: _token.text.trim(),
    );
    final sizeError = validateConfigSize(config);
    if (sizeError != null) {
      _showNotice(sizeError, isError: true);
      return;
    }
    final error = await _run(() => widget.device.writeConfig(config));
    if (error == SkaldError.disconnected) {
      _endSession(_Session.lost);
    } else if (error != null) {
      _showNotice(errorMessage(error), isError: true);
    } else {
      _showNotice(
        "Réglages envoyés. L'insigne teste la connexion\u00A0: le résultat "
        "s'affiche ci-dessous dans quelques secondes.",
      );
      await _refreshStatus();
    }
  }

  /// Place le curseur dans le premier champ en erreur.
  void _focusFirstInvalidField() {
    if (validateSsid(_ssid.text) != null) {
      _ssidFocus.requestFocus();
    } else if (validateServerUrl(_url.text) != null) {
      _urlFocus.requestFocus();
    } else {
      _tokenFocus.requestFocus();
    }
  }

  Future<void> _sync() async {
    final error = await _run(() => widget.device.sendCommand(syncCommand));
    if (error == null) {
      _endSession(_Session.syncStarted);
    } else if (error == SkaldError.disconnected) {
      _endSession(_Session.lostDuringSync);
    } else {
      _showNotice(errorMessage(error), isError: true);
    }
  }

  Future<void> _reset() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Réinitialiser les réglages\u00A0?'),
        content: const Text(
          "Le Wi-Fi, l'adresse du serveur et le jeton seront effacés de "
          "l'insigne. Les enregistrements sont conservés.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Réinitialiser'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final error = await _run(() => widget.device.sendCommand(resetCommand));
    if (error == SkaldError.disconnected) {
      _endSession(_Session.lost);
    } else if (error != null) {
      _showNotice(errorMessage(error), isError: true);
    } else {
      _showNotice(
        "Réglages effacés de l'insigne. Les enregistrements sont conservés.",
      );
      await _refreshStatus();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Titre court : la barre ne tient que sur une ligne. Le nom de
      // l'insigne est dans la page, où le texte peut passer à la ligne.
      appBar: AppBar(title: const Text('Insigne')),
      body: _session == _Session.active ? _buildActive() : _buildEnded(),
    );
  }

  Widget _buildActive() {
    final provisioned = _status?.provisioned ?? false;
    return PageBody(
      controller: _scroll,
      children: [
        SectionTitle('État de ${widget.device.name}'),
        if (_notice != null) Notice(_notice!.text, isError: _notice!.isError),
        _buildStatus(),
        const SizedBox(height: 16),
        const SectionTitle('Réglages'),
        _buildForm(),
        const SizedBox(height: 16),
        const SectionTitle('Synchronisation'),
        const Text(
          "Lance l'envoi des enregistrements en attente vers le serveur. "
          "L'insigne quitte alors le mode réglage et se déconnecte de "
          "l'application\u00A0: c'est normal.",
        ),
        if (!provisioned)
          const IconLine(
            icon: Icons.info_outline,
            text:
                "Disponible une fois les réglages enregistrés dans l'insigne.",
          ),
        const SizedBox(height: 12),
        FilledButton.tonalIcon(
          onPressed: _busy || !provisioned ? null : _sync,
          icon: const Icon(Icons.sync),
          label: const Text('Synchroniser maintenant'),
        ),
        const SizedBox(height: 16),
        const SectionTitle('Réinitialisation'),
        const Text(
          "Efface le Wi-Fi, l'adresse du serveur et le jeton enregistrés "
          "dans l'insigne. Les enregistrements sont conservés.",
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _busy ? null : _reset,
          icon: const Icon(Icons.restart_alt),
          label: const Text('Réinitialiser les réglages'),
        ),
      ],
    );
  }

  Widget _buildStatus() {
    final status = _status;
    if (_statusError != null) {
      return Notice(errorMessage(_statusError!), isError: true);
    }
    if (status == null) {
      return const IconLine(
        icon: Icons.hourglass_empty,
        text: "Lecture de l'état de l'insigne…",
      );
    }
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          children: [
            IconLine(
              icon: Icons.radio_button_checked,
              text: stateLabel(status.state),
            ),
            IconLine(
              icon: Icons.battery_std,
              text: 'Batterie\u00A0: ${status.battery}\u00A0%',
            ),
            IconLine(
              icon: Icons.cloud_upload_outlined,
              text: pendingLabel(status.pending),
            ),
            IconLine(
              icon: status.provisioned
                  ? Icons.task_alt
                  : Icons.pending_outlined,
              text: status.provisioned
                  ? 'Insigne configuré'
                  : 'Insigne pas encore configuré',
            ),
            // Annoncé par les lecteurs d'écran quand le test aboutit.
            IconLine(
              icon: switch (status.link) {
                'ok' => Icons.check_circle_outline,
                'testing' => Icons.hourglass_empty,
                _ when isLinkFailure(status.link) => Icons.error_outline,
                _ => Icons.help_outline,
              },
              text: linkLabel(status.link),
              details: linkAdvice(status.link),
              isError: isLinkFailure(status.link),
              liveRegion: true,
            ),
            IconLine(
              icon: Icons.memory,
              text: 'Version du firmware\u00A0: ${status.firmware}',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForm() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _LabeledField(
            label: 'Nom du Wi-Fi',
            child: TextFormField(
              controller: _ssid,
              focusNode: _ssidFocus,
              validator: (value) => validateSsid(value ?? ''),
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.next,
            ),
          ),
          _LabeledField(
            label: 'Mot de passe du Wi-Fi',
            child: TextFormField(
              controller: _password,
              obscureText: !_showPassword,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.visiblePassword,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                helperText: 'Laissez vide si le réseau est ouvert.',
                suffixIcon: IconButton(
                  onPressed: () =>
                      setState(() => _showPassword = !_showPassword),
                  icon: Icon(
                    _showPassword ? Icons.visibility_off : Icons.visibility,
                  ),
                  tooltip: _showPassword
                      ? 'Masquer le mot de passe'
                      : 'Afficher le mot de passe',
                ),
              ),
            ),
          ),
          _LabeledField(
            label: 'Adresse du serveur',
            // Reconstruit à chaque frappe pour avertir dès que l'adresse
            // n'est pas en https.
            child: ListenableBuilder(
              listenable: _url,
              builder: (context, _) => TextFormField(
                controller: _url,
                focusNode: _urlFocus,
                validator: (value) => validateServerUrl(value ?? ''),
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  helperText: _url.text.trim().startsWith('http://')
                      ? 'Attention\u00A0: sans https, le jeton et les '
                            'enregistrements circulent en clair sur le réseau.'
                      : 'Par exemple https://skald.example.org',
                ),
              ),
            ),
          ),
          _LabeledField(
            label: 'Jeton',
            child: TextFormField(
              controller: _token,
              focusNode: _tokenFocus,
              validator: (value) => validateToken(value ?? ''),
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                helperText:
                    "Créé dans l'interface web du serveur, qui ne l'affiche "
                    "qu'une seule fois.",
              ),
            ),
          ),
          const Text(
            "L'application ne conserve ni le mot de passe ni le jeton\u00A0: ils "
            "sont seulement transmis à l'insigne.",
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy ? null : _sendConfig,
            icon: const Icon(Icons.send),
            label: const Text("Envoyer les réglages à l'insigne"),
          ),
        ],
      ),
    );
  }

  /// Écran de fin : la session est terminée, il ne reste qu'à revenir.
  Widget _buildEnded() {
    final (icon, title, text) = switch (_session) {
      _Session.syncStarted => (
        Icons.check_circle_outline,
        'Synchronisation lancée',
        "L'insigne a quitté le mode réglage et s'est déconnecté de "
            "l'application\u00A0: c'est normal. Il envoie maintenant ses "
            'enregistrements au serveur en Wi-Fi.',
      ),
      _Session.lostDuringSync => (
        Icons.help_outline,
        'Insigne déconnecté',
        "L'insigne s'est déconnecté avant de confirmer la commande. La "
            "synchronisation a peut-être commencé. Si ce n'est pas le cas, "
            "remettez l'insigne en mode réglage et réessayez.",
      ),
      _ => (
        Icons.bluetooth_disabled,
        'Connexion perdue',
        "L'insigne est peut-être trop loin, éteint ou sorti du mode "
            'réglage. $configModeHelp',
      ),
    };
    final theme = Theme.of(context);
    return PageBody(
      children: [
        Semantics(
          container: true,
          liveRegion: true,
          child: Column(
            children: [
              const SizedBox(height: 24),
              Icon(icon, size: 48, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(height: 16),
              Text(
                title,
                style: theme.textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(text, textAlign: TextAlign.center),
            ],
          ),
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Revenir à la recherche'),
        ),
      ],
    );
  }
}

/// Champ de formulaire avec son libellé au-dessus.
///
/// Un libellé placé hors du champ n'est jamais tronqué, même avec un texte
/// système très agrandi. Il reste lu comme le nom du champ par les lecteurs
/// d'écran.
class _LabeledField extends StatelessWidget {
  const _LabeledField({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Text(label, style: Theme.of(context).textTheme.titleMedium),
          ),
          const SizedBox(height: 4),
          Semantics(label: label, child: child),
        ],
      ),
    );
  }
}
