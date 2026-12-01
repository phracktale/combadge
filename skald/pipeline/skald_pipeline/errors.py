"""Les deux familles d'erreurs du pipeline, telles que le protocole les distingue."""


class UnreadableAudioError(Exception):
    """Le fichier reçu n'est pas un fichier audio exploitable (réponse 422)."""


class EngineError(Exception):
    """Un moteur a échoué : transcription, diarisation ou fournisseur de LLM (réponse 502).

    Le backend réessaiera plus tard.
    """
