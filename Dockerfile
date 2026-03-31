FROM php:8.4-cli

# Install system deps
RUN apt-get update && apt-get install -y --no-install-recommends \
    git curl unzip libsqlite3-dev libxml2-dev libcurl4-openssl-dev \
    libonig-dev libzip-dev libicu-dev supervisor \
    && apt-get clean && rm -rf /var/lib/apt/lists/*

# Install PHP extensions
RUN docker-php-ext-install pdo pdo_sqlite mbstring zip fileinfo intl opcache

# Enable OPcache for production performance (can be adjusted or disabled if not needed)
RUN echo "opcache.enable=1" >> /usr/local/etc/php/conf.d/opcache.ini \
    && echo "opcache.enable_cli=0" >> /usr/local/etc/php/conf.d/opcache.ini \
    && echo "opcache.memory_consumption=64" >> /usr/local/etc/php/conf.d/opcache.ini \
    && echo "opcache.interned_strings_buffer=8" >> /usr/local/etc/php/conf.d/opcache.ini \
    && echo "opcache.max_accelerated_files=6000" >> /usr/local/etc/php/conf.d/opcache.ini \
    && echo "opcache.validate_timestamps=0" >> /usr/local/etc/php/conf.d/opcache.ini \
    && echo "opcache.save_comments=1" >> /usr/local/etc/php/conf.d/opcache.ini

# PHP production settings (can be adjusted as needed)
RUN echo "memory_limit=128M" >> /usr/local/etc/php/conf.d/production.ini \
    && echo "upload_max_filesize=10M" >> /usr/local/etc/php/conf.d/production.ini \
    && echo "post_max_size=12M" >> /usr/local/etc/php/conf.d/production.ini \
    && echo "realpath_cache_size=2M" >> /usr/local/etc/php/conf.d/production.ini \
    && echo "realpath_cache_ttl=600" >> /usr/local/etc/php/conf.d/production.ini

#  Node.js 20 (for scheduler)
RUN curl -fsSL https://deb.nodesource.com/setup_20.x | bash - \
    && apt-get install -y nodejs \
    && apt-get clean && rm -rf /var/lib/apt/lists/*

# Install Composer
RUN curl -sS https://getcomposer.org/installer | php -- --install-dir=/usr/local/bin --filename=composer

WORKDIR /app

# Copy app files
COPY . .

# Install dependencies (pulls cachethq/core from GitHub we pomited it to uc branch in composer.json)
RUN composer install --no-dev --optimize-autoloader --no-interaction

# Build-time setup: generate key, create DB file, publish assets
RUN cp .env.example .env \
    && php artisan key:generate \
    && touch database/database.sqlite \
    && php artisan vendor:publish --tag=cachet-assets --force \
    && php artisan filament:assets

# Supervisor config
RUN mkdir -p /etc/supervisor/conf.d
COPY docker/supervisord.conf /etc/supervisor/conf.d/cachet.conf

# Entrypoint script (handles migrations, seeding, caching at runtime)
COPY docker/entrypoint.sh /app/docker/entrypoint.sh
RUN chmod +x /app/docker/entrypoint.sh

# Writable dirs
RUN mkdir -p storage/logs storage/framework/cache storage/framework/sessions storage/framework/views storage/app/public \
    && chmod -R 775 storage bootstrap/cache database

EXPOSE 8000

CMD ["/app/docker/entrypoint.sh"]
