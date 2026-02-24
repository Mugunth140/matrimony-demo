#!/bin/bash
# =============================================================================
# DEMO — Build, Start, Stop, Logs, Health Check
# =============================================================================
# Usage:
#   ./demo.sh up          — Build & start demo
#   ./demo.sh down        — Stop & remove demo containers
#   ./demo.sh restart     — Quick restart (no rebuild)
#   ./demo.sh rebuild     — Full rebuild from scratch
#   ./demo.sh logs        — Tail all demo logs
#   ./demo.sh logs-be     — Tail backend logs only
#   ./demo.sh logs-fe     — Tail frontend logs only
#   ./demo.sh logs-db     — Tail database logs only
#   ./demo.sh health      — Check demo health
#   ./demo.sh status      — Show container status
#   ./demo.sh seed        — Run seed script inside demo backend
#   ./demo.sh shell-db    — Open MySQL shell in demo DB
#   ./demo.sh nuke        — DESTROY demo (containers + volumes + data)
# =============================================================================

set -e

PROJECT="matrimony-demo"
COMPOSE="docker compose -p ${PROJECT} -f docker-compose.demo.yml"
DEMO_DOMAIN="${DEMO_DOMAIN:-demo.sriangalammanmatrimony.com}"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

info()  { echo -e "${CYAN}ℹ️  $*${NC}"; }
ok()    { echo -e "${GREEN}✅ $*${NC}"; }
warn()  { echo -e "${YELLOW}⚠️  $*${NC}"; }
err()   { echo -e "${RED}❌ $*${NC}"; }

# Check .env exists
check_env() {
    if [ ! -f .env ]; then
        err ".env file not found!"
        echo "   The .env file should already be configured for demo."
        exit 1
    fi
}

case "${1:-help}" in
    up)
        check_env
        info "Building & starting demo..."
        $COMPOSE up -d --build
        echo ""
        ok "Demo is starting!"
        echo ""
        echo "  Frontend: http://localhost:3080"
        echo "  Backend:  http://localhost:5001/api"
        echo "  MySQL:    localhost:3307"
        echo "  Domain:   https://${DEMO_DOMAIN} (after injecting nginx config into prod container)"
        echo ""
        echo "  📝 Logs: ./demo.sh logs"
        ;;

    down)
        info "Stopping demo containers..."
        $COMPOSE down --remove-orphans
        ok "Demo stopped."
        ;;

    restart)
        info "Restarting demo (no rebuild)..."
        $COMPOSE restart demo-backend demo-frontend
        ok "Demo restarted."
        ;;

    rebuild)
        info "Full rebuild — stopping, cleaning, rebuilding..."
        $COMPOSE down --remove-orphans
        docker builder prune -f --filter until=24h 2>/dev/null || true
        $COMPOSE build --no-cache
        $COMPOSE up -d
        ok "Demo rebuilt and started!"
        ;;

    logs)
        $COMPOSE logs -f --tail=100
        ;;

    logs-be)
        $COMPOSE logs -f --tail=100 demo-backend
        ;;

    logs-fe)
        $COMPOSE logs -f --tail=100 demo-frontend
        ;;

    logs-db)
        $COMPOSE logs -f --tail=100 demo-db
        ;;

    health)
        echo ""
        info "Checking demo health..."
        echo ""

        # Check containers
        echo "📦 Container Status:"
        $COMPOSE ps
        echo ""

        # Backend health
        echo -n "🔌 Backend API: "
        if curl -sf http://localhost:5001/ > /dev/null 2>&1; then
            ok "Reachable (http://localhost:5001/)"
        else
            err "Unreachable"
        fi

        # Frontend health
        echo -n "🌐 Frontend:    "
        if curl -sf http://localhost:3080/ > /dev/null 2>&1; then
            ok "Reachable (http://localhost:3080/)"
        else
            err "Unreachable"
        fi

        # DB health
        echo -n "🗃️  MySQL:       "
        if $COMPOSE exec demo-db mysqladmin ping -h 127.0.0.1 -u root -p"${MYSQL_ROOT_PASSWORD:-demo_root_password_2025}" --silent 2>/dev/null; then
            ok "Healthy (port 3307)"
        else
            err "Unhealthy"
        fi

        echo ""
        ;;

    status)
        $COMPOSE ps
        ;;

    seed)
        info "Running demo seed script..."
        $COMPOSE exec demo-backend node seed_test_users.js
        ok "Seed complete."
        ;;

    shell-db)
        info "Opening MySQL shell..."
        $COMPOSE exec demo-db mysql -u root -p"${MYSQL_ROOT_PASSWORD:-demo_root_password_2025}" "${MYSQL_DATABASE:-demo_matrimony}"
        ;;

    nuke)
        warn "This will DESTROY all demo containers, volumes, and data!"
        read -p "Are you sure? (type 'yes' to confirm): " confirm
        if [ "$confirm" = "yes" ]; then
            $COMPOSE down -v --remove-orphans
            rm -rf ./.data/demo-mysql
            ok "Demo nuked. All data removed."
        else
            info "Cancelled."
        fi
        ;;

    ssl)
        info "Issuing SSL certificate for ${DEMO_DOMAIN}..."
        echo ""
        # Issue cert via the production certbot container (shares /etc/letsencrypt)
        if docker ps --format '{{.Names}}' | grep -q '^matrimony-certbot$'; then
            docker exec matrimony-certbot certbot certonly \
                --webroot -w /var/www/certbot \
                -d "${DEMO_DOMAIN}" \
                --agree-tos --no-eff-email \
                -m "${CERTBOT_EMAIL:-sriangalammanspsk2020@gmail.com}"
            echo ""
            ok "SSL certificate issued for ${DEMO_DOMAIN}"
            info "Auto-renewal is handled by the production certbot container (every 12h)."
            echo ""
            info "Now inject the nginx config:  ./demo.sh inject-nginx"
        else
            err "Production certbot container (matrimony-certbot) is not running!"
            echo "   Start production first:  docker compose -f docker-compose.prod.yml up -d"
        fi
        ;;

    ssl-renew)
        info "Force-renewing SSL certificate for ${DEMO_DOMAIN}..."
        if docker ps --format '{{.Names}}' | grep -q '^matrimony-certbot$'; then
            docker exec matrimony-certbot certbot renew --force-renewal \
                --cert-name "${DEMO_DOMAIN}"
            echo ""
            ok "SSL certificate renewed for ${DEMO_DOMAIN}"
            # Reload nginx in production container to pick up new cert
            docker exec matrimony-frontend nginx -s reload 2>/dev/null && \
                ok "Nginx reloaded." || warn "Could not reload nginx (matrimony-frontend not running?)."
        else
            err "Production certbot container (matrimony-certbot) is not running!"
        fi
        ;;

    inject-nginx)
        info "Injecting demo nginx config into production frontend container..."
        SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
        if docker ps --format '{{.Names}}' | grep -q '^matrimony-frontend$'; then
            docker cp "${SCRIPT_DIR}/nginx/demo-matrimony.conf" matrimony-frontend:/etc/nginx/conf.d/demo.conf
            docker exec matrimony-frontend nginx -t && \
                docker exec matrimony-frontend nginx -s reload
            ok "Demo nginx config injected and nginx reloaded."
        else
            err "Production frontend container (matrimony-frontend) is not running!"
        fi
        ;;

    ssl-status)
        info "Checking SSL certificate status for ${DEMO_DOMAIN}..."
        echo ""
        if docker ps --format '{{.Names}}' | grep -q '^matrimony-certbot$'; then
            docker exec matrimony-certbot certbot certificates -d "${DEMO_DOMAIN}" 2>/dev/null || \
                warn "No certificate found for ${DEMO_DOMAIN}. Run: ./demo.sh ssl"
        else
            err "Production certbot container (matrimony-certbot) is not running!"
        fi
        ;;

    *)
        echo ""
        echo "Usage: ./demo.sh <command>"
        echo ""
        echo "Commands:"
        echo "  up            Build & start demo"
        echo "  down          Stop & remove demo containers"
        echo "  restart       Quick restart (no rebuild)"
        echo "  rebuild       Full rebuild from scratch"
        echo "  logs          Tail all demo logs"
        echo "  logs-be       Tail backend logs only"
        echo "  logs-fe       Tail frontend logs only"
        echo "  logs-db       Tail database logs only"
        echo "  health        Check demo health"
        echo "  status        Show container status"
        echo "  seed          Run seed script in backend"
        echo "  shell-db      Open MySQL shell"
        echo "  nuke          DESTROY demo (data + containers)"
        echo ""
        echo "SSL Commands:"
        echo "  ssl           Issue SSL cert for demo subdomain"
        echo "  ssl-renew     Force-renew SSL cert"
        echo "  ssl-status    Check cert expiry & status"
        echo "  inject-nginx  Copy demo nginx config into prod container"
        echo ""
        ;;
esac
