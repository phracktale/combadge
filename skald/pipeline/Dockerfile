# Image CPU du pipeline IA de Skald.
#
#   docker build -t skald-pipeline .
#   docker run --rm -p 8000:8000 --env-file .env -v skald-models:/models skald-pipeline
#
# Avec la diarisation (image nettement plus lourde : PyTorch) :
#   docker build -t skald-pipeline --build-arg UV_SYNC_ARGS="--extra diarization" .

FROM python:3.13-slim

RUN pip install --no-cache-dir uv

WORKDIR /app

# Les dépendances d'abord : cette couche n'est reconstruite que si elles changent.
ARG UV_SYNC_ARGS=""
COPY pyproject.toml uv.lock ./
RUN uv sync --locked --no-dev --no-cache $UV_SYNC_ARGS

COPY skald_pipeline ./skald_pipeline

# Les modèles sont téléchargés au premier démarrage dans /models :
# montez-y un volume pour les conserver d'un conteneur à l'autre.
ENV HF_HOME=/models \
    PATH="/app/.venv/bin:$PATH"

# Le service tourne sous un compte sans privilèges.
RUN useradd --create-home skald && mkdir /models && chown skald /models
USER skald

EXPOSE 8000
CMD ["uvicorn", "skald_pipeline.main:app", "--host", "0.0.0.0", "--port", "8000"]
