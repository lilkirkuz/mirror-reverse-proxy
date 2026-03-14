# mirror-reverse-proxy

Минимальный reverse proxy для сайта-зеркала на отдельном VPS.

Что делает:
- ставит `nginx` и `certbot`
- настраивает `HTTPS` для домена зеркала
- проксирует весь трафик на origin

## Установка

Скопируйте репозиторий на VPS и запустите:

```bash
sudo bash setup.sh \
  --domain mirror.example.com \
  --email you@example.com \
  --origin-host 152.53.104.222 \
  --origin-scheme http \
  --origin-port 80
```

## Параметры

- `--domain` - домен зеркала, который смотрит на этот VPS
- `--email` - email для Let's Encrypt
- `--origin-host` - IP или домен origin-сервера
- `--origin-scheme` - `http` или `https`, по умолчанию `http`
- `--origin-port` - порт origin, по умолчанию `80`

## DNS

- `mirror.example.com` -> IP русского VPS
- через Cloudflare не проксировать, если нужна стабильная доступность из РФ

## Важно

- origin должен уметь обслуживать `Host: mirror.example.com`
- webhook-домены лучше держать отдельно, например на `hooks.example.com`
