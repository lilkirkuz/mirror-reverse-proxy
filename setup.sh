#!/usr/bin/env bash

set -euo pipefail

DOMAIN=""
EMAIL=""
ORIGIN_HOST=""
ORIGIN_SCHEME="http"
ORIGIN_PORT="80"

usage() {
    cat <<EOF
Usage:
  sudo bash setup.sh \\
    --domain mirror.example.com \\
    --email admin@example.com \\
    --origin-host 203.0.113.10 \\
    [--origin-scheme http|https] \\
    [--origin-port 80]
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --domain)
            DOMAIN="${2:-}"
            shift 2
            ;;
        --email)
            EMAIL="${2:-}"
            shift 2
            ;;
        --origin-host)
            ORIGIN_HOST="${2:-}"
            shift 2
            ;;
        --origin-scheme)
            ORIGIN_SCHEME="${2:-}"
            shift 2
            ;;
        --origin-port)
            ORIGIN_PORT="${2:-}"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Unknown argument: $1"
            usage
            exit 2
            ;;
    esac
done

if [[ -z "${DOMAIN}" || -z "${EMAIL}" || -z "${ORIGIN_HOST}" ]]; then
    usage
    exit 2
fi

if [[ "${EUID}" -ne 0 ]]; then
    echo "Run as root: sudo bash setup.sh ..."
    exit 1
fi

DOMAIN="$(echo -n "${DOMAIN}" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')"
EMAIL="$(echo -n "${EMAIL}" | tr -d '[:space:]')"
ORIGIN_HOST="$(echo -n "${ORIGIN_HOST}" | tr -d '[:space:]')"
ORIGIN_SCHEME="$(echo -n "${ORIGIN_SCHEME}" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')"
ORIGIN_PORT="$(echo -n "${ORIGIN_PORT}" | tr -d '[:space:]')"

DOMAIN="${DOMAIN#http://}"
DOMAIN="${DOMAIN#https://}"
DOMAIN="${DOMAIN%%/*}"
DOMAIN="${DOMAIN%%:*}"

if [[ ! "${DOMAIN}" =~ ^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$ ]]; then
    echo "Invalid domain: ${DOMAIN}"
    exit 2
fi

if [[ ! "${EMAIL}" =~ ^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,63}$ ]]; then
    echo "Invalid email: ${EMAIL}"
    exit 2
fi

if [[ "${ORIGIN_SCHEME}" != "http" && "${ORIGIN_SCHEME}" != "https" ]]; then
    echo "origin-scheme must be http or https"
    exit 2
fi

if [[ ! "${ORIGIN_PORT}" =~ ^[0-9]+$ ]]; then
    echo "Invalid origin port: ${ORIGIN_PORT}"
    exit 2
fi

apt-get update -qq
apt-get install -y -qq nginx certbot python3-certbot-nginx

WWW_DOMAIN="www.${DOMAIN}"
SITE_NAME="mirror-reverse-${DOMAIN}"
CONF_PATH="/etc/nginx/sites-available/${SITE_NAME}"
LINK_PATH="/etc/nginx/sites-enabled/${SITE_NAME}"
UPSTREAM="${ORIGIN_SCHEME}://${ORIGIN_HOST}:${ORIGIN_PORT}"

cat > "${CONF_PATH}" <<EOF
server {
    listen 80;
    listen [::]:80;
    server_name ${DOMAIN} ${WWW_DOMAIN};

    location /.well-known/acme-challenge/ {
        root /var/www/certbot;
    }

    location / {
        proxy_pass ${UPSTREAM};
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_set_header X-Forwarded-Host \$host;
        proxy_redirect off;
        proxy_read_timeout 120s;
        proxy_connect_timeout 30s;
EOF

if [[ "${ORIGIN_SCHEME}" == "https" ]]; then
    cat >> "${CONF_PATH}" <<EOF
        proxy_ssl_server_name on;
        proxy_ssl_name \$host;
EOF
fi

cat >> "${CONF_PATH}" <<'EOF'
    }
}
EOF

ln -sf "${CONF_PATH}" "${LINK_PATH}"
rm -f /etc/nginx/sites-enabled/default
mkdir -p /var/www/certbot

nginx -t
systemctl enable nginx >/dev/null 2>&1 || true
systemctl restart nginx

certbot --nginx \
    --agree-tos \
    --non-interactive \
    --redirect \
    -m "${EMAIL}" \
    -d "${DOMAIN}" \
    -d "${WWW_DOMAIN}"

echo "OK"
echo "Domain: ${DOMAIN}"
echo "Reverse proxy: ${UPSTREAM}"
echo "Site: https://${DOMAIN}"
