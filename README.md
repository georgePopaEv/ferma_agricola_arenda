# Arenda – Ferma

Aplicație de evidență a terenurilor arendate: terenuri (tarla/parcelă/suprafață), contracte,
arendatori și plata arendei pe ani (bani / ulei / cereale / floarea-soarelui).

- **Backend:** [PocketBase](https://pocketbase.io) (Go, SQLite, API REST + auth generate automat)
- **Frontend:** PWA (HTML/JS simplu) în `pb_public/`, servit chiar de PocketBase; se poate instala
  pe Android/iPhone și merge offline, cu sincronizare când revine conexiunea
- **Schema bazei de date + datele inițiale:** `pb_migrations/` (aplicate automat la pornire)

## Pornire cu Docker (local)
```bash
cp .env.example .env          # completează PB_ADMIN_EMAIL și PB_ADMIN_PASSWORD (contul de admin)
docker compose up -d --build
```
- Contul de administrator se creează (sau se actualizează) din `.env` la fiecare pornire.
- Aplicația: `http://127.0.0.1:8090` · Admin: `http://127.0.0.1:8090/_/` (alt port: `LOCAL_PORT` în `.env`, vezi `.env.example`)
- Utilizatorii aplicației se creează din admin → colecția **users** → New record (bifat *verified*).
- Datele stau în volumul Docker `ferma-arenda_pb_data` (`docker compose down` le păstrează; `down -v` le șterge).
- Producție (imagine din GHCR, proxy-ul comun, deploy cu rollback, backup): vezi **DEPLOY.md**.

## Pornire fără Docker (Windows, pentru test)
Pune `pocketbase.exe` (de pe pocketbase.io) în folder și rulează:
```
pocketbase.exe serve --http=127.0.0.1:8090
pocketbase.exe superuser upsert admin@exemplu.ro "ParolaLunga123!"
```

## Schimbări de schemă
În Docker, PocketBase rulează cu `--automigrate=false`: o colecție schimbată din admin **nu** generează fișier de
migrație. O schimbare de schemă care trebuie să ajungă în producție se face printr-o migrație nouă în
`pb_migrations/` (scrisă de mână, sau generată rulând PocketBase fără Docker, unde automigrate e pornit și scrie
fișierul la fiecare schimbare din admin). La următorul deploy se aplică automat.

## Structură
| Cale | Ce conține |
|---|---|
| `pb_public/index.html` | toată aplicația (ecrane, logică, sincronizare) |
| `pb_public/sw.js`, `manifest.json` | instalare ca aplicație + funcționare offline |
| `pb_migrations/1733200000_init_schema.js` | colecțiile: titulari, persoane, tarlale, contracte, terenuri, tarife, plati |
| `pb_migrations/1733200001_seed_date.js` | datele inițiale din Excel (se încarcă doar dacă baza e goală) |
| `tools/` | scripturile care transformă Excelul în migrația de date |
| `docker-compose.yml` | stiva de bază: rularea locală (build din sursă) |
| `docker-compose.prod.yml` | overlay-ul de producție: imaginea din GHCR, fără port, în spatele proxy-ului comun |
| `docker-entrypoint.sh` | creează/actualizează contul de admin din `PB_ADMIN_EMAIL` / `PB_ADMIN_PASSWORD` înainte de pornire |
| `scripts/` | `deploy.sh` (deploy cu backup și rollback), `backup.sh`, `release.sh` (build + push de pe Mac) |
| `.github/workflows/release.yml` | construiește și urcă imaginea la fiecare push pe `main` |
| `pb_data/` | baza de date la rularea fără Docker (NU se pune pe git) |

> ⚠️ `pb_migrations/1733200001_seed_date.js` conține nume de persoane și date despre terenuri.
> Repository-ul și pachetul din GHCR (`ghcr.io/georgepopaev/ferma-arenda`, imaginea o conține) trebuie să fie **private**.
