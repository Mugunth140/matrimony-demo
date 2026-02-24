# 🎯 Demo Deployment Guide

> **Sri Angalamman Matrimony — Demo Instance**
>
> Deploy the demo alongside production on the same VPS.
> Separate containers, database, volumes — **zero interference with production**.

---

## Table of Contents

1. [Architecture](#architecture)
2. [Prerequisites](#prerequisites)
3. [DNS Setup](#dns-setup)
4. [Deploy Demo Containers](#deploy-demo-containers)
5. [Connect Demo to Production Nginx](#connect-demo-to-production-nginx)
6. [SSL (HTTPS)](#ssl-https)
7. [Verify](#verify)
8. [Demo Credentials](#demo-credentials)
9. [Management Commands](#management-commands)
10. [Port & Container Reference](#port--container-reference)
11. [Troubleshooting](#troubleshooting)
12. [Teardown](#teardown)

---

## Architecture

Your VPS has **no host-level nginx**. The production `matrimony-frontend` container
owns ports 80/443 directly. So the demo is served **through the production nginx**:

```
Internet
   │
   ▼
Production matrimony-frontend container (owns :80 and :443)
   │
   ├── sriangalammanmatrimony.com      → serves production React app
   │     /api                          → proxy to production backend:5000
   │
   └── demo.sriangalammanmatrimony.com → proxy to host 172.17.0.1:3080
         /api                          → proxy to host 172.17.0.1:5001

Demo containers (separate docker network)
   ├── demo-matrimony-frontend  :80 internal → :3080 on host
   ├── demo-matrimony-backend   :5000 internal → :5001 on host
   └── demo-matrimony-mysql     :3306 internal → :3307 on host
```

**Key:** The production container routes `demo.*` traffic to demo containers via the Docker host gateway IP (`172.17.0.1`).

---

## Prerequisites

On VPS (Ubuntu 22.04+):

```bash
docker --version          # 24.0+
docker compose version    # 2.20+
git --version
```

---

## DNS Setup

Add an A record for the demo subdomain:

| Type | Host   | Value        | TTL |
|------|--------|--------------|-----|
| A    | demo   | 80.65.208.64 | 300 |

Verify propagation:
```bash
dig demo.sriangalammanmatrimony.com +short
# Should return: 80.65.208.64
```

---

## Deploy Demo Containers

### 1. Clone the demo repo

```bash
cd /opt
git clone https://github.com/Mugunth140/matrimony-demo.git
cd matrimony-demo
```

### 2. (Optional) Randomize JWT secret

```bash
sed -i "s/demo-jwt-secret-replace-with-random-64-char-string/$(openssl rand -hex 32)/" .env
```

### 3. Build & start

```bash
chmod +x demo.sh
./demo.sh up
```

### 4. Verify demo containers are running

```bash
./demo.sh health
```

Expected:
```
📦 Container Status:
demo-matrimony-mysql      Up (healthy)
demo-matrimony-backend    Up
demo-matrimony-frontend   Up

🔌 Backend API: ✅ Reachable (http://localhost:5001/)
🌐 Frontend:    ✅ Reachable (http://localhost:3080/)
```

---

## Connect Demo to Production Nginx

Since the production `matrimony-frontend` container owns ports 80/443, we inject
a demo nginx config **into the production container**.

### Option A — Quick inject (survives restarts, not rebuilds)

```bash
# Copy the demo nginx config into the running production container
docker cp /opt/matrimony-demo/nginx/demo-matrimony.conf matrimony-frontend:/etc/nginx/conf.d/demo.conf

# Test and reload
docker exec matrimony-frontend nginx -t
docker exec matrimony-frontend nginx -s reload
```

### Option B — Persistent (survives rebuilds too)

Edit `docker-compose.prod.yml` in your **production** repo and add the volume mount
to the `frontend` service:

```yaml
  frontend:
    # ... existing config ...
    volumes:
      - ./certbot/conf:/etc/letsencrypt
      - ./certbot/www:/var/www/certbot
      - /opt/matrimony-demo/nginx/demo-matrimony.conf:/etc/nginx/conf.d/demo.conf:ro   # ← ADD THIS
```

Then restart production frontend:
```bash
cd /path/to/production-repo
docker compose -f docker-compose.prod.yml up -d frontend
```

### Verify it works

```bash
# From VPS
curl -sI http://demo.sriangalammanmatrimony.com | head -5
# Should return HTTP/1.1 200 OK
```

---

## SSL (HTTPS)

Since production already runs certbot, you can issue a cert for the demo subdomain
through the same certbot container:

```bash
# Run certbot inside the production certbot container
docker exec matrimony-certbot certbot certonly \
  --webroot -w /var/www/certbot \
  -d demo.sriangalammanmatrimony.com \
  --agree-tos --no-eff-email \
  -m your-email@example.com
```

Once the cert is issued, update the demo nginx config to add HTTPS.
Edit `/opt/matrimony-demo/nginx/demo-matrimony.conf` and add this server block:

```nginx
server {
    listen 443 ssl http2;
    server_name demo.sriangalammanmatrimony.com;

    ssl_certificate     /etc/letsencrypt/live/demo.sriangalammanmatrimony.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/demo.sriangalammanmatrimony.com/privkey.pem;
    ssl_protocols TLSv1.2 TLSv1.3;

    client_max_body_size 50M;

    location / {
        proxy_pass http://172.17.0.1:3080;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }

    location /api {
        proxy_pass http://172.17.0.1:5001;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_cache_bypass $http_upgrade;
        proxy_read_timeout 300s;
    }

    location /socket.io/ {
        proxy_pass http://172.17.0.1:5001/socket.io/;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_cache_bypass $http_upgrade;
    }

    location /gallery {
        proxy_pass http://172.17.0.1:5001/gallery;
        proxy_set_header Host $host;
    }

    location /kundli {
        proxy_pass http://172.17.0.1:5001/kundli;
        proxy_set_header Host $host;
    }
}
```

Then also change the HTTP block to redirect to HTTPS:
```nginx
# In the existing server { listen 80; ... } block, replace all locations with:
location / {
    return 301 https://$host$request_uri;
}
```

Reload:
```bash
docker cp /opt/matrimony-demo/nginx/demo-matrimony.conf matrimony-frontend:/etc/nginx/conf.d/demo.conf
docker exec matrimony-frontend nginx -s reload
```

---

## Verify

| URL | Expected |
|-----|----------|
| `http://demo.sriangalammanmatrimony.com` | Demo homepage |
| `http://demo.sriangalammanmatrimony.com/login` | Login page |
| `http://demo.sriangalammanmatrimony.com/admin` | Admin login |
| `http://demo.sriangalammanmatrimony.com/api` | API response |

---

## Demo Credentials

### Test Users

| MatriID    | Email                       | Password    | Gender | Plan    | Status  |
|------------|-----------------------------|-------------|--------|---------|---------|
| DEMO-M001  | demo.male@example.com       | password123 | Male   | Premium | Active  |
| DEMO-F001  | demo.female@example.com     | password123 | Female | Premium | Active  |
| DEMO-M002  | demo.basic@example.com      | password123 | Male   | Basic   | Active  |
| DEMO-F002  | demo.pending@example.com    | password123 | Female | Basic   | Pending |

### Admin Panel

| URL      | Username    | Password    |
|----------|-------------|-------------|
| `/admin` | `demoadmin` | `password123` |

### MySQL (from VPS)

```bash
./demo.sh shell-db
# or
mysql -h 127.0.0.1 -P 3307 -u demo_user -p'demo_secure_password_2025' demo_matrimony
```

---

## Management Commands

```bash
./demo.sh up          # Build & start
./demo.sh down        # Stop containers
./demo.sh restart     # Quick restart
./demo.sh rebuild     # Full rebuild (no cache)
./demo.sh logs        # Tail all logs
./demo.sh logs-be     # Backend logs
./demo.sh logs-fe     # Frontend logs
./demo.sh logs-db     # Database logs
./demo.sh health      # Health check
./demo.sh status      # Container status
./demo.sh seed        # Re-run seed script
./demo.sh shell-db    # MySQL shell
./demo.sh nuke        # ⚠️ DESTROY everything
```

---

## Port & Container Reference

| Service   | Production           | Demo                      |
|-----------|----------------------|---------------------------|
| MySQL     | 3306                 | 3307                      |
| Backend   | 5000                 | 5001                      |
| Frontend  | 80/443 (host direct) | 3080 (behind prod nginx)  |

| Container   | Production             | Demo                     |
|-------------|------------------------|--------------------------|
| MySQL       | matrimony-mysql        | demo-matrimony-mysql     |
| Backend     | matrimony-backend      | demo-matrimony-backend   |
| Frontend    | matrimony-frontend     | demo-matrimony-frontend  |

---

## What's Disabled in Demo

| Feature | Production | Demo |
|---------|-----------|------|
| CCAvenue Payment | ✅ Active | ❌ Disabled (auto-approve, ₹0) |
| Razorpay | Legacy | ❌ Removed |
| Real Pricing | ✅ ₹1,500/₹4,000 | ❌ "Free in Demo" |
| Email/SMTP | ✅ Active | ❌ Disabled |

---

## Troubleshooting

### "172.17.0.1 connection refused" in nginx

The Docker gateway IP might differ. Find yours:
```bash
docker network inspect bridge --format '{{(index .IPAM.Config 0).Gateway}}'
```
If it's not `172.17.0.1`, update the IP in `nginx/demo-matrimony.conf`.

### Demo containers not starting

```bash
./demo.sh logs
```

### Production still working?

```bash
curl -sI https://sriangalammanmatrimony.com | head -3
```

### Reset demo completely

```bash
./demo.sh nuke    # Destroys everything
./demo.sh up      # Fresh start
```

---

## Teardown

### Stop demo (keep data):
```bash
./demo.sh down
```

### Remove demo config from production nginx:
```bash
docker exec matrimony-frontend rm /etc/nginx/conf.d/demo.conf
docker exec matrimony-frontend nginx -s reload
```

### Destroy all demo data:
```bash
./demo.sh nuke
```

---

## Quick Deploy Cheatsheet

```bash
# 1. Clone & start demo containers
cd /opt && git clone https://github.com/Mugunth140/matrimony-demo.git
cd matrimony-demo && chmod +x demo.sh && ./demo.sh up

# 2. Inject demo nginx into production container
docker cp nginx/demo-matrimony.conf matrimony-frontend:/etc/nginx/conf.d/demo.conf
docker exec matrimony-frontend nginx -t && docker exec matrimony-frontend nginx -s reload

# 3. Verify
curl -sI http://demo.sriangalammanmatrimony.com

# 4. (Later) For updates
cd /opt/matrimony-demo && git pull && ./demo.sh rebuild
docker cp nginx/demo-matrimony.conf matrimony-frontend:/etc/nginx/conf.d/demo.conf
docker exec matrimony-frontend nginx -s reload
```
