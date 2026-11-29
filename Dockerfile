# grab composer 🎶
FROM composer:latest AS composer
FROM caddy:2-alpine AS caddy

FROM node:26-alpine AS node
WORKDIR /var/www
COPY public ./public
COPY resources ./resources
COPY vite.config.js ./
COPY package.json package-lock.json ./
RUN [ "npm", "ci" ]
RUN [ "npm", "run", "build" ]

FROM php:8.6.0-fpm-alpine AS base
WORKDIR /var/www
RUN apk update && apk add curl-dev oniguruma-dev libxml2-dev icu-dev sqlite-dev libatomic libcap
RUN docker-php-ext-install intl mbstring

FROM base AS production
COPY --from=composer /usr/bin/composer /usr/bin/composer
COPY --from=caddy /usr/bin/caddy /usr/bin/caddy
RUN setcap cap_net_bind_service=+ep /usr/bin/caddy
COPY app ./app
COPY bootstrap ./bootstrap
COPY config ./config
COPY database ./database
COPY routes ./routes
COPY storage ./storage
COPY --from=node /var/www/public ./public
COPY resources ./resources

COPY composer.json composer.lock artisan ./
RUN composer install \
  --prefer-dist \
  --no-scripts \
  --no-progress \
  --no-interaction \
  --no-dev \
  --no-autoloader \
  && composer dump-autoload \
  --optimize \
  --apcu \
  --no-dev

RUN rm -rf /usr/bin/composer \
  && chown -R www-data:www-data /var/www \
  && chmod -R 555 .

RUN chmod -R 770 storage bootstrap \
  && mkdir -p /var/www/storage/logs \
  && touch /var/www/storage/database.sqlite \
  && touch /var/www/storage/logs/laravel.log \
  && chown -R www-data:www-data /var/www/storage/logs \
  && chown -R www-data:www-data /var/www/storage/database.sqlite \
  && php artisan migrate --seed --force

USER www-data
CMD ["sh", "-c", "php-fpm -D && exec caddy run --config /etc/caddy/Caddyfile"]
