# 🎯 Demo Deployment Guide

> **Sri Angalamman Matrimony — Demo Instance**
>
> This guide walks you through deploying the demo version alongside your existing production setup on the same VPS.
> The demo runs on completely separate ports, containers, volumes, and database — **zero interference with production**.

---

## Table of Contents

1. [Architecture Overview](#architecture-overview)
2. [Prerequisites](#prerequisites)
3. [DNS Setup](#dns-setup)
4. [Clone & Configure](#clone--configure)
5. [Deploy Demo Containers](#deploy-demo-containers)
6. [SSL Certificate (HTTPS)](#ssl-certificate-https)
7. [Nginx Reverse Proxy on VPS](#nginx-reverse-proxy-on-vps)
8. [Verify Deployment](#verify-deployment)
9. [Demo Credentials](#demo-credentials)
10. [Management Commands](#management-commands)
11. [Port & Container Reference](#port--container-reference)
12. [Troubleshooting](#troubleshooting)
13. [Teardown / Nuke](#teardown--nuke)

---

## Architecture Overview

```
                          ┌─────────── VPS (80.65.208.64) ────────────┐
                          │                                            │
  sriangalammanmatrimony.com ──▶ PRODUCTION nginx (:80/:443)          │
                          │       ├─ matrimony-frontend (:80)          │
                          │       ├─ matrimony-backend  (:5000)        │
                          │       └─ matrimony-mysql    (:3306)        │
                          │                                            │
  demo.sriangalammanmatrimony.com ──▶ VPS nginx (:80/:443)            │
                          │       ├─ demo-matrimony-frontend (:3080)   │
                          │       ├─ demo-matrimony-backend  (:5001)   │
                          │       └─ demo-matrimony-mysql    (:3307)   │
                          └────────────────────────────────────────────┘
```

**Key isolation:**
- Separate Docker Compose project name (`matrimony-demo`)
- Separate Docker network (`demo-matrimony-network`)
- Separate MySQL database & data volume (`.data/demo-mysql`)
- Separate ports: `3080` (frontend), `5001` (backend), `3307` (MySQL)
- All payment gateways disabled — plans are free

---

## Prerequisites

On your VPS (Ubuntu 22.04+):

```bash
# Docker & Docker Compose v2
docker --version          # 24.0+ recommended
docker compose version    # 2.20+ recommended

# Nginx (for reverse proxy)
nginx -v                  # 1.18+

# Certbot (for SSL)
certbot --version         # 1.0+

# Git
git --version
```

If Docker isn't installed:
```bash
curl -fsSL https://get.docker.com | sh
sudo usermod -aG docker $USER
```

If nginx isn't installed:
```bash
sudo apt update && sudo apt install -y nginx certbot python3-certbot-nginx
```

---

## DNS Setup

Add an **A record** for the demo subdomain in your DNS provider:

| Type | Host  | Value           | TTL  |
|------|-------|-----------------|------|
| A    | demo  | 80.65.208.64    | 300  |

Wait for DNS propagation (usually 1–5 minutes):
```bash
dig demo.sriangalammanmatrimony.com +short
# Should return: 80.65.208.64
```

---

## Clone & Configure

### 1. Clone the demo repo on your VPS

```bash
cd /opt   # or wherever you keep your projects
git clone <YOUR_DEMO_REPO_URL> matrimony-demo
cd matrimony-demo
```

### 2. Review the `.env` file

The `.env` file is **already pre-configured** for demo with safe values:

```bash
cat .env
```

Key settings (already set):
- `DB_HOST=demo-db` — Points to demo MySQL container
- `DB_NAME=demo_matrimony` — Separate database name
- `MYSQL_DATA_DIR=./.data/demo-mysql` — Data stored separately from production
- All payment keys (`RAZORPAY_*`, `CC_*`) are **empty** — payments are disabled in code
- `SMTP_USER` / `SMTP_PASS` are **empty** — no emails sent

> **Optional**: Generate a proper JWT secret:
> ```bash
> sed -i "s/demo-jwt-secret-replace-with-random-64-char-string/$(openssl rand -hex 32)/" .env
> ```

### 3. Make the demo script executable

```bash
chmod +x demo.sh
```

---

## Deploy Demo Containers

### Quick start (one command):

```bash
./demo.sh up
```

This runs:
```bash
docker compose -p matrimony-demo -f docker-compose.demo.yml up -d --build
```

**What happens:**
1. Pulls `mysql:8.0` image (if not cached)
2. Builds backend from `./backend/Dockerfile`
3. Builds frontend from `./frontend/Dockerfile` (React build with no payment code)
4. Starts MySQL → waits for healthy → starts backend → starts frontend
5. Runs `schema.sql` → `dump.sql` → `device_tokens.sql` → `demo_seed.sql` on first boot

### Wait for all containers to be healthy:

```bash
./demo.sh health
```

Expected output:
```
📦 Container Status:
NAME                       STATUS
demo-matrimony-mysql       Up (healthy)
demo-matrimony-backend     Up
demo-matrimony-frontend    Up

🔌 Backend API: ✅ Reachable (http://localhost:5001/)
🌐 Frontend:    ✅ Reachable (http://localhost:3080/)
🗃️  MySQL:       ✅ Healthy (port 3307)
```

### Test locally on VPS:

```bash
curl -s http://localhost:3080/ | head -5       # Frontend HTML
curl -s http://localhost:5001/api | head -5    # Backend API
```

---

## SSL Certificate (HTTPS)

### Option A: Certbot with Nginx plugin (recommended)

```bash
# Ensure nginx is running and demo config is in place (see next section)
sudo certbot --nginx -d demo.sriangalammanmatrimony.com
```

### Option B: Standalone certbot (before nginx setup)

```bash
# Temporarily stop anything on port 80
sudo certbot certonly --standalone -d demo.sriangalammanmatrimony.com
```

### Auto-renewal (should already be set up):

```bash
sudo certbot renew --dry-run
```

---

## Nginx Reverse Proxy on VPS

The demo runs on Docker ports `3080`/`5001`. The **VPS-level nginx** reverse-proxies
`demo.sriangalammanmatrimony.com` traffic to these ports.

### 1. Install the demo nginx config

```bash
sudo cp nginx/demo-matrimony.conf /etc/nginx/sites-available/demo-matrimony
sudo ln -sf /etc/nginx/sites-available/demo-matrimony /etc/nginx/sites-enabled/
```

### 2. Test & reload nginx

```bash
sudo nginx -t             # Must show "syntax is ok"
sudo systemctl reload nginx
```

### 3. Verify SSL paths

If your SSL cert path differs from the default in the config, edit:
```bash
sudo nano /etc/nginx/sites-available/demo-matrimony
```

Look for these lines and adjust if needed:
```nginx
ssl_certificate     /etc/letsencrypt/live/demo.sriangalammanmatrimony.com/fullchain.pem;
ssl_certificate_key /etc/letsencrypt/live/demo.sriangalammanmatrimony.com/privkey.pem;
```

---

## Verify Deployment

### From your browser:

| URL | Expected |
|-----|----------|
| `https://demo.sriangalammanmatrimony.com` | Demo homepage |
| `https://demo.sriangalammanmatrimony.com/login` | Login page |
| `https://demo.sriangalammanmatrimony.com/admin` | Admin login |
| `https://demo.sriangalammanmatrimony.com/api` | Backend API response |

### From terminal:

```bash
curl -sI https://demo.sriangalammanmatrimony.com | head -5
# HTTP/2 200

curl -s https://demo.sriangalammanmatrimony.com/api | python3 -m json.tool
```

---

## Demo Credentials

### Test Users (registered via seed data)

| MatriID    | Email                       | Password      | Gender | Plan    | Status  |
|------------|-----------------------------|---------------|--------|---------|---------|
| DEMO-M001  | demo.male@example.com       | password123   | Male   | Premium | Active  |
| DEMO-F001  | demo.female@example.com     | password123   | Female | Premium | Active  |
| DEMO-M002  | demo.basic@example.com      | password123   | Male   | Basic   | Active  |
| DEMO-F002  | demo.pending@example.com    | password123   | Female | Basic   | Pending |

### Admin Panel

| URL | Username    | Password      |
|-----|-------------|---------------|
| `/admin` | `demoadmin` | `password123` |

### MySQL Access (from VPS)

```bash
# Via demo.sh helper:
./demo.sh shell-db

# Or directly:
mysql -h 127.0.0.1 -P 3307 -u demo_user -p'demo_secure_password_2025' demo_matrimony
```

---

## Management Commands

All commands are run from the project root:

```bash
./demo.sh up          # Build & start demo
./demo.sh down        # Stop & remove containers
./demo.sh restart     # Quick restart (no rebuild)
./demo.sh rebuild     # Full rebuild (no cache)
./demo.sh logs        # Tail all logs
./demo.sh logs-be     # Backend logs only
./demo.sh logs-fe     # Frontend logs only
./demo.sh logs-db     # Database logs only
./demo.sh health      # Health check all services
./demo.sh status      # Container status
./demo.sh seed        # Re-run seed script
./demo.sh shell-db    # MySQL interactive shell
./demo.sh nuke        # ⚠️ DESTROY everything (data + containers)
```

### Manual Docker Compose commands:

```bash
# All demo commands use this prefix:
docker compose -p matrimony-demo -f docker-compose.demo.yml <command>

# Examples:
docker compose -p matrimony-demo -f docker-compose.demo.yml ps
docker compose -p matrimony-demo -f docker-compose.demo.yml logs -f demo-backend
docker compose -p matrimony-demo -f docker-compose.demo.yml exec demo-db mysql -u root -p
```

---

## Port & Container Reference

### Port Mapping (no conflicts)

| Service   | Production  | Demo        |
|-----------|-------------|-------------|
| MySQL     | `3306`      | `3307`      |
| Backend   | `5000`      | `5001`      |
| Frontend  | `80/443`    | `3080`      |

### Container Names

| Service   | Production              | Demo                       |
|-----------|-------------------------|----------------------------|
| MySQL     | `matrimony-mysql`       | `demo-matrimony-mysql`     |
| Backend   | `matrimony-backend`     | `demo-matrimony-backend`   |
| Frontend  | `matrimony-frontend`    | `demo-matrimony-frontend`  |

### Docker Networks

| Production                  | Demo                          |
|-----------------------------|-------------------------------|
| `matrimony-network`         | `demo-matrimony-network`      |

### Data Volumes

| Production                  | Demo                          |
|-----------------------------|-------------------------------|
| `./.data/mysql`             | `./.data/demo-mysql`          |

---

## What's Disabled in Demo

| Feature | Production | Demo |
|---------|-----------|------|
| CCAvenue Payment | ✅ Active | ❌ Disabled (auto-approve, ₹0) |
| Razorpay Payment | Legacy (unused) | ❌ Removed |
| Real Pricing (₹1,500/₹4,000) | ✅ Shown | ❌ "Free in Demo" |
| Email/SMTP | ✅ Sends emails | ❌ Disabled (empty creds) |
| Payment Sidebar (Admin) | ✅ Visible | ❌ Hidden |
| SSL | ✅ Production cert | ✅ Separate demo cert |

---

## Troubleshooting

### Container won't start

```bash
./demo.sh logs          # Check all logs
./demo.sh logs-be       # Backend specifically
```

### MySQL "Access denied"

```bash
# Check if DB initialized properly
./demo.sh shell-db
SHOW DATABASES;
USE demo_matrimony;
SHOW TABLES;
SELECT MatriID, Name FROM register LIMIT 5;
```

### Port already in use

```bash
# Check what's using the demo ports
sudo lsof -i :3080
sudo lsof -i :5001
sudo lsof -i :3307
```

### Frontend shows blank page

```bash
# Check frontend container logs
./demo.sh logs-fe

# Verify nginx config inside container
docker exec demo-matrimony-frontend cat /etc/nginx/conf.d/default.conf
```

### Backend can't connect to MySQL

```bash
# Verify MySQL is healthy
docker inspect demo-matrimony-mysql --format='{{.State.Health.Status}}'

# Check env vars in backend container
docker exec demo-matrimony-backend printenv | grep DB_
```

### Reset everything from scratch

```bash
./demo.sh nuke          # Destroys all data
./demo.sh up            # Fresh start
```

### Production containers unaffected?

```bash
# Verify production is still running independently
docker compose -p matrimony -f docker-compose.prod.yml ps
```

---

## Teardown / Nuke

### Stop demo (keep data):

```bash
./demo.sh down
```

### Destroy demo completely (containers + database + data):

```bash
./demo.sh nuke
# Type 'yes' when prompted
```

### Clean up VPS nginx config:

```bash
sudo rm /etc/nginx/sites-enabled/demo-matrimony
sudo rm /etc/nginx/sites-available/demo-matrimony
sudo nginx -t && sudo systemctl reload nginx
```

### Remove SSL cert (optional):

```bash
sudo certbot delete --cert-name demo.sriangalammanmatrimony.com
```

---

## Quick Deploy Cheatsheet

```bash
# === FIRST TIME SETUP ===
cd /opt
git clone <DEMO_REPO_URL> matrimony-demo
cd matrimony-demo
chmod +x demo.sh

# Optional: randomize JWT
sed -i "s/demo-jwt-secret-replace-with-random-64-char-string/$(openssl rand -hex 32)/" .env

# Start demo
./demo.sh up

# SSL cert
sudo certbot --nginx -d demo.sriangalammanmatrimony.com

# Install nginx config
sudo cp nginx/demo-matrimony.conf /etc/nginx/sites-available/demo-matrimony
sudo ln -sf /etc/nginx/sites-available/demo-matrimony /etc/nginx/sites-enabled/
sudo nginx -t && sudo systemctl reload nginx

# Verify
./demo.sh health
curl -sI https://demo.sriangalammanmatrimony.com

# === UPDATES ===
cd /opt/matrimony-demo
git pull
./demo.sh rebuild

# === NUKE ===
./demo.sh nuke
```

---

*Last updated: June 2025*
