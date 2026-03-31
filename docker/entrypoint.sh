#!/bin/bash
set -e

cd /app

echo "==> Running database migrations..."
php artisan migrate --force 2>&1 || true

echo "==> Seeding database (UcSetupSeeder - safe to re-run)..."
php artisan db:seed --class="Cachet\Database\Seeders\UcSetupSeeder" --force 2>&1 || true

echo "==> Creating storage symlink..."
php artisan storage:link 2>/dev/null || true

echo "==> Publishing assets..."
php artisan vendor:publish --tag=cachet-assets --force 2>/dev/null || true
php artisan filament:assets 2>/dev/null || true

echo "==> Caching configuration (with runtime env vars)..."
php artisan config:cache
# NOTE: Do NOT cache routes or events — Cachet registers routes dynamically
# via callAfterResolving() which is incompatible with route:cache
php artisan view:cache

echo "==> Generating webhook secret if not set..."
php artisan tinker --execute="
    \$s = app(\Cachet\Settings\IntegrationSettings::class);
    if (empty(\$s->getWebhookSecret())) {
        \$secret = bin2hex(random_bytes(32));
        \$s->uptime_kuma_webhook_secret = \$secret;
        \$s->save();
        echo 'Generated webhook secret: ' . substr(\$secret, 0, 8) . '...' . PHP_EOL;
        echo 'Full secret stored in DB. View it in Dashboard > Integrations.' . PHP_EOL;
    } else {
        echo 'Webhook secret already configured.' . PHP_EOL;
    }
" 2>&1 || echo "Warning: Could not generate webhook secret (non-critical)"

echo "==> Starting supervisor (server + queue + scheduler)..."
exec /usr/bin/supervisord -n -c /etc/supervisor/conf.d/cachet.conf
