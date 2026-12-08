# Deploy pe server

Aplicația rulează pe serverul comun, lângă celelalte aplicații, în spatele proxy-ului comun din `repo/proxy`
(Caddy, care ține porturile 80/443 și face HTTPS). Serverul are 1 vCPU și 2 GB RAM, deci nu construiește nimic:
imaginea se construiește în GitHub Actions, se urcă în **GitHub Container Registry**
(`ghcr.io/georgepopaev/ferma-arenda`) și pe server doar se descarcă.

```
push pe main ─▶ GitHub Actions "Release" ─▶ ghcr.io/georgepopaev/ferma-arenda:<tag>
pe server, manual (root) ─▶ scripts/deploy.sh <tag>
                         backup ─▶ pull ─▶ restart ─▶ răspunde? ── nu ──▶ versiunea anterioară din nou
Server: proxy (80/443, TLS) ──rețeaua web──▶ ferma-arenda-app:8090 ─▶ volumul ferma-arenda_pb_data
```

`<tag>` = primele 7 caractere ale sha-ului commit-ului. `ARENDA_TAG` din `.env` spune care rulează, iar
`.deploy/current` / `.deploy/previous` din checkout țin minte ultimele două puse în producție.

Aplicația e servită la `https://ferma.alphatech.ro`.

## Versiune nouă

1. **Build.** Push sau merge pe `main`. Workflow-ul Release construiește și urcă imaginea în câteva minute;
   tag-ul apare în sumarul rulării. Push-urile care schimbă doar fișiere Markdown sau `tools/` nu construiesc.
   Actions → **Release** → **Run workflow** construiește la cerere.
2. **Deploy, manual.** Pe server, ca root:
   ```
   cd /root/repo/ferma_agricola_arenda && git pull && scripts/deploy.sh <tag>
   ```
   Aplicația e oprită o secundă-două cât se repornește containerul. **Rollback** = aceeași comandă cu un tag mai
   vechi; cel anterior e în `.deploy/previous`.

`git pull` e necesar doar când s-au schimbat fișierele compose sau scripturile; aplicația vine din imagine.
Migrațiile noi din `pb_migrations/` se aplică automat la pornire.

**Ce face un deploy** (`scripts/deploy.sh`):
1. Așteaptă dacă rulează alt deploy.
2. Face backup la date (`scripts/backup.sh`). Dacă backup-ul eșuează, nu se schimbă nimic. Sărit la primul deploy.
3. Descarcă imaginea tag-ului. Dacă nu există, nu se schimbă nimic.
4. Scrie `ARENDA_TAG` în `.env` și repornește.
5. Așteaptă până la 60 s să răspundă `/api/health`. Dacă nu răspunde, pornește din nou versiunea anterioară și
   deploy-ul eșuează.
6. La succes, ține minte tag-ul și șterge imaginile acestei aplicații care nu mai sunt folosite. Imaginile altor
   aplicații nu se ating.

**De pe Mac, fără GitHub Actions** (rezervă): `scripts/release.sh` construiește și urcă aceeași imagine
(o singură dată: `gh auth token | docker login ghcr.io -u <utilizator-github> --password-stdin`, cu un token care are
`write:packages` pe contul `georgePopaEv`).

## Server: prima dată

1. **DNS.** Un record A pentru `ferma.alphatech.ro` către IP-ul serverului. Trebuie să se rezolve înainte de
   pasul 8, altfel Caddy nu poate obține certificatul.
2. **Acces la imagine.** Pachetul `ghcr.io/georgepopaev/ferma-arenda` trebuie să rămână **privat** (imaginea conține
   datele inițiale cu nume de persoane). Serverul e deja logat în `ghcr.io` cu contul `balmus-apps`, pentru celelalte
   aplicații. Docker ține **un singur** login per registry, deci nu te loga cu alt cont: în schimb, pe GitHub,
   la pachet → *Package settings* → *Manage access*, dă-i lui `balmus-apps` rolul **Read**. Verifică după primul
   Release:
   ```
   docker pull ghcr.io/georgepopaev/ferma-arenda:latest
   ```
3. **Fișierele compose:**
   ```
   git clone https://github.com/georgePopaEv/ferma_agricola_arenda.git /root/repo/ferma_agricola_arenda
   ```
   Pe server se folosesc doar `docker-compose*.yml`, `scripts/` și `.env`.
4. **`.env`:** `cp .env.example .env`, apoi setează:
   - `SITE_DOMAIN=ferma.alphatech.ro`: doar host-ul, fără `https://`
   - `PB_ADMIN_EMAIL` și `PB_ADMIN_PASSWORD`: contul de administrator PocketBase (`/_/`). Parola:
     `openssl rand -base64 24`, păstrată în managerul de parole. Fără ele, stiva de producție nu pornește.
5. **Dacă aplicația rula deja după vechiul `DEPLOY.md`** (date în `./pb_data`, container `ferma-arenda`): mută
   datele în volum **înainte** de primul deploy, altfel aplicația pornește pe o bază goală și încarcă din nou datele
   inițiale. Vezi „Mutarea datelor din vechiul `./pb_data`” mai jos.
6. **Pornire** cu tag-ul din rularea Release:
   ```
   cd /root/repo/ferma_agricola_arenda && scripts/deploy.sh <tag>
   ```
7. **Conturi.** Administratorul din `.env` se creează (sau se actualizează) singur la fiecare pornire: intră la
   `https://ferma.alphatech.ro/_/` cu `PB_ADMIN_EMAIL` / `PB_ADMIN_PASSWORD`. Utilizatorii aplicației se creează de
   acolo: colecția **users** → *New record* (bifat *verified*), câte unul pentru fiecare persoană.
8. **Proxy.** În `/root/repo/proxy/Caddyfile` adaugă blocul de mai jos, validează, apoi repornește:
   ```
   # --- ferma-arenda ------------------------------------------------------------
   # PocketBase: aplicația (PWA), API-ul și admin-ul /_/. Realtime-ul e SSE, pe care
   # Caddy îl transmite fără buffer.
   ferma.alphatech.ro {
   	encode gzip
   	reverse_proxy ferma-arenda-app:8090 {
   		header_up X-Forwarded-For {client_ip}
   	}
   	header Strict-Transport-Security "max-age=31536000"
   }
   ```
   ```
   cd /root/repo/proxy
   docker run --rm -v "$PWD/Caddyfile:/etc/caddy/Caddyfile:ro" \
     caddy:2-alpine caddy validate --config /etc/caddy/Caddyfile
   docker compose restart caddy
   docker compose logs -f caddy      # urmărește emiterea certificatului
   ```
   **Validează întâi mereu:** un Caddyfile care nu se poate citi oprește toate site-urile de pe server, nu doar
   pe acesta.
9. **Setări PocketBase** (`https://ferma.alphatech.ro/_/` → *Settings* → *Application*):
   - *Application URL*: `https://ferma.alphatech.ro`
   - *Trusted proxy* → *User IP proxy headers*: `X-Forwarded-For`. Proxy-ul comun înlocuiește acest header cu IP-ul
     real al vizitatorului; fără setare, log-urile și limitările pe IP văd doar IP-ul proxy-ului.
10. **Backup nocturn** la 03:45 (după celelalte aplicații). Se păstrează împreună cu cele dinainte de deploy,
    cele mai noi 14 în total:
    ```
    (crontab -l 2>/dev/null; echo '45 3 * * * /root/repo/ferma_agricola_arenda/scripts/backup.sh nightly >> /var/log/ferma-arenda-backup.log 2>&1') | crontab -
    /root/repo/ferma_agricola_arenda/scripts/backup.sh manual   # verifică acum că merge
    ```

## Date și backup

Toate datele (baza SQLite și fișierele încărcate) sunt în volumul Docker `ferma-arenda_pb_data`. Imaginea conține
doar aplicația, schema și datele inițiale. Rulează o singură instanță pe volum.

Backup-urile sunt fișiere `.tar.gz` în `/root/backups/ferma-arenda`. Bazele se copiază cu `sqlite3 .backup`, deci
copia e consistentă chiar dacă aplicația scrie în timpul backup-ului. Copiază-le din când în când în afara
serverului: un backup pe același disc nu ajută dacă se pierde serverul.

**Restaurarea unui backup** (înlocuiește toate datele curente):
```
cd /root/repo/ferma_agricola_arenda
scripts/backup.sh before-restore
C="docker compose -f docker-compose.yml -f docker-compose.prod.yml"
$C stop app
$C run --rm --no-deps -T app sh -c 'rm -rf /pb/pb_data/* && tar -xzf - -C /pb/pb_data' \
  < /root/backups/ferma-arenda/<fișier>.tar.gz
$C up -d --no-build app
```

### Mutarea datelor din vechiul `./pb_data`

O singură dată, dacă aplicația rula după vechiul `DEPLOY.md`. Aplicația veche se oprește, deci copia e consistentă.
`<vechi>` = folderul vechiului checkout (cel cu `pb_data/`), `<tag>` = tag-ul din rularea Release.
```
docker stop ferma-arenda && docker rm ferma-arenda
cd /root/repo/ferma_agricola_arenda
C="docker compose -f docker-compose.yml -f docker-compose.prod.yml"
ARENDA_TAG=<tag> $C pull
tar -C <vechi>/pb_data -czf - . | ARENDA_TAG=<tag> $C run --rm --no-deps -T app tar -xzf - -C /pb/pb_data
scripts/deploy.sh <tag>
```
Păstrează `<vechi>/pb_data` până verifici că aplicația are datele, apoi șterge-l. Blocul nginx/Caddy vechi de pe
host (dacă exista) nu mai e necesar: îl înlocuiește blocul din proxy-ul comun.

## Contul de administrator

`.env` e sursa adevărului pentru contul `PB_ADMIN_EMAIL`, la fiecare pornire a containerului:
- **Schimbarea parolei:** modifică `PB_ADMIN_PASSWORD` în `.env`, apoi
  `docker compose -f docker-compose.yml -f docker-compose.prod.yml up -d --no-build`. O parolă schimbată doar din
  admin revine la cea din `.env` la următorul deploy sau restart.
- **Alt email:** creează un cont nou; cel vechi rămâne până îl ștergi din admin (*Settings* → *Superusers*).
- Datele mutate din vechiul `./pb_data` își păstrează administratorii de atunci; cel din `.env` se adaugă lângă ei.
- O parolă sub 8 caractere oprește pornirea (eroarea apare în `docker compose ... logs app`); `scripts/deploy.sh`
  repune atunci versiunea anterioară.

## Verificare

```
cd /root/repo/ferma_agricola_arenda
docker compose -f docker-compose.yml -f docker-compose.prod.yml ps        # trebuie să apară (healthy)
docker compose -f docker-compose.yml -f docker-compose.prod.yml logs -f app
```

Limite: 256 MB memorie, log-uri limitate la 5 × 10 MB, sistem de fișiere read-only în afară de `/pb/pb_data` și
`/tmp`, fără capabilități Linux, rulează ca utilizator neprivilegiat și fără port pe host: ajunge la ea doar proxy-ul.
