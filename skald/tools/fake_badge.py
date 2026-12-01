#!/usr/bin/env python3
"""Simulateur d'insigne : envoie un fichier audio au backend comme le ferait Skald.

Il permet d'essayer toute la chaîne serveur (réception, file d'attente, transcription,
résumé) sans avoir construit d'insigne. Il suit le protocole de docs/protocole.md,
section 1 : ping, envoi par morceaux avec reprise, finalisation.

Exemple :
    python3 fake_badge.py --url http://localhost:8080 --token JETON reunion.wav

Le fichier doit être un WAV mono, 16 bits. Pour convertir n'importe quel audio :
    ffmpeg -i source.mp3 -ac 1 -ar 16000 -c:a pcm_s16le reunion.wav

Aucune dépendance : bibliothèque standard de Python uniquement.
"""

import argparse
import json
import sys
import time
import urllib.error
import urllib.request
import wave

CHUNK_SIZE = 256 * 1024  # comme le firmware


def call(method, url, token, body=None, content_type=None):
    """Envoie une requête ; renvoie (code HTTP, JSON décodé ou None)."""
    request = urllib.request.Request(url, data=body, method=method)
    request.add_header("Authorization", f"Bearer {token}")
    if content_type:
        request.add_header("Content-Type", content_type)
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            status, raw = response.status, response.read()
    except urllib.error.HTTPError as error:
        status, raw = error.code, error.read()
    try:
        return status, json.loads(raw)
    except ValueError:
        return status, None


def read_pcm(path):
    """Lit un WAV mono 16 bits ; renvoie (octets de PCM, fréquence)."""
    with wave.open(path, "rb") as audio:
        if audio.getnchannels() != 1 or audio.getsampwidth() != 2:
            sys.exit("Le fichier doit être un WAV mono 16 bits (voir l'aide pour le convertir).")
        return audio.readframes(audio.getnframes()), audio.getframerate()


def main():
    parser = argparse.ArgumentParser(description="Envoie un WAV au backend Skald comme le ferait l'insigne.")
    parser.add_argument("wav", help="fichier WAV mono 16 bits")
    parser.add_argument("--url", required=True, help="adresse du backend, ex. http://localhost:8080")
    parser.add_argument("--token", required=True, help="jeton de l'appareil (page « Appareils »)")
    parser.add_argument("--id", help="identifiant de l'enregistrement (par défaut : unique à chaque lancement)")
    args = parser.parse_args()

    base = args.url.rstrip("/") + "/api/device"
    pcm, sample_rate = read_pcm(args.wav)
    recording_id = args.id or f"simulateur-{int(time.time())}"

    status, answer = call("GET", f"{base}/ping?battery=100&fw=simulateur", args.token)
    if status == 401:
        sys.exit("Jeton refusé par le serveur.")
    if status != 200:
        sys.exit(f"Le serveur a répondu {status} au ping.")
    print(f"Serveur joint, appareil « {answer['device']} ».")

    # Envoi par morceaux. Le serveur dit toujours ce qu'il possède : on reprend de là.
    offset = 0
    while offset < len(pcm):
        chunk = pcm[offset : offset + CHUNK_SIZE]
        status, answer = call(
            "PUT", f"{base}/recordings/{recording_id}/chunk?offset={offset}", args.token,
            body=chunk, content_type="application/octet-stream",
        )
        if status not in (200, 409) or answer is None:
            sys.exit(f"Envoi interrompu : le serveur a répondu {status}.")
        if answer.get("complete"):
            print("Le serveur possède déjà cet enregistrement en entier.")
            break
        if status == 409:
            print(f"Reprise à l'octet {answer['size']}.")
        offset = answer["size"]
        print(f"  {min(offset, len(pcm)) * 100 // len(pcm)} %")

    status, answer = call(
        "POST", f"{base}/recordings/{recording_id}/complete", args.token,
        body=json.dumps({"size": len(pcm), "sample_rate": sample_rate, "started_at": int(time.time())}).encode(),
        content_type="application/json",
    )
    if status not in (200, 201):
        sys.exit(f"Finalisation refusée : le serveur a répondu {status} {answer}.")
    print(f"Enregistrement « {recording_id} » envoyé : statut « {answer['status']} ».")


if __name__ == "__main__":
    main()
