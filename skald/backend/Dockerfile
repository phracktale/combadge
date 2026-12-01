# Image de production du backend Skald.
#
# FrankenPHP réunit le serveur web et PHP dans un seul programme. La même image sert :
#   - le site et l'API (commande par défaut) ;
#   - le worker Messenger : php bin/console messenger:consume async
#
# Le dossier des fichiers audio (SKALD_STORAGE_DIR, par défaut /app/var/storage) doit être
# un volume partagé entre les deux.
#
# Construction : docker build -t skald-backend .

# --- Étape 1 : compilation des assets (Bootstrap, CSS, JS) avec yarn ---
FROM node:22-alpine AS assets

WORKDIR /app
COPY package.json yarn.lock webpack.config.js ./
RUN yarn install --frozen-lockfile
COPY assets assets
RUN yarn build

# --- Étape 2 : l'application ---
FROM dunglas/frankenphp:1-php8.3

RUN install-php-extensions pdo_pgsql intl opcache zip \
    && cp "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"

COPY --from=composer:2 /usr/bin/composer /usr/bin/composer

WORKDIR /app
ENV APP_ENV=prod
# HTTP simple sur le port 80 : le HTTPS est confié au reverse proxy placé devant.
# Sans reverse proxy, donnez votre nom de domaine (SERVER_NAME=skald.example.org) :
# FrankenPHP obtient alors lui-même un certificat et écoute sur les ports 80 et 443.
ENV SERVER_NAME=:80

COPY . .
COPY --from=assets /app/public/build public/build

# Installe les dépendances PHP puis prépare le cache de Symfony.
RUN COMPOSER_ALLOW_SUPERUSER=1 composer install --no-dev --optimize-autoloader --no-interaction --no-progress
