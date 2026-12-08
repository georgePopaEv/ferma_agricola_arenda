# Arenda – Ferma: PocketBase + aplicația web (pb_public) + schema/datele inițiale (pb_migrations)

# ---- Descărcare PocketBase, verificată cu checksums.txt din release ----
FROM alpine:3.20 AS download
ARG PB_VERSION=0.40.6
ARG TARGETARCH
WORKDIR /tmp/pb
RUN apk add --no-cache ca-certificates unzip wget \
 && ARCH="${TARGETARCH:-amd64}" \
 && ZIP="pocketbase_${PB_VERSION}_linux_${ARCH}.zip" \
 && BASE="https://github.com/pocketbase/pocketbase/releases/download/v${PB_VERSION}" \
 && wget -q "$BASE/$ZIP" "$BASE/checksums.txt" \
 && grep " $ZIP\$" checksums.txt | sha256sum -c - \
 && unzip -q "$ZIP" pocketbase \
 && chmod +x pocketbase

# ---- Imaginea care rulează ----
FROM alpine:3.20
# sqlite: scripts/backup.sh face cu el o copie consistentă a bazei cât timp aplicația rulează.
RUN apk add --no-cache ca-certificates sqlite \
 && addgroup -S pb && adduser -S -G pb -H -h /pb pb \
 && mkdir -p /pb/pb_data && chown pb:pb /pb/pb_data

WORKDIR /pb
COPY --from=download /tmp/pb/pocketbase /pb/pocketbase
COPY pb_migrations /pb/pb_migrations
COPY pb_public /pb/pb_public
COPY --chmod=755 docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh

# Doar /pb/pb_data (volumul) e scris; codul și migrațiile rămân ale lui root.
USER pb
EXPOSE 8090
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD wget -qO /dev/null http://127.0.0.1:8090/api/health || exit 1

# La pornire aplică automat migrațiile (structura + datele inițiale, doar dacă baza e goală).
# --automigrate=false: o colecție schimbată din admin nu mai încearcă să scrie un fișier nou în
# pb_migrations (care în container nu se poate scrie și oricum s-ar pierde). Schimbările de schemă
# se fac printr-o migrație nouă în repo (vezi README).
# Entrypoint-ul creează/actualizează contul de administrator din PB_ADMIN_EMAIL / PB_ADMIN_PASSWORD.
ENTRYPOINT ["docker-entrypoint.sh"]
CMD ["/pb/pocketbase", "serve", "--http=0.0.0.0:8090", "--dir=/pb/pb_data", "--migrationsDir=/pb/pb_migrations", "--publicDir=/pb/pb_public", "--automigrate=false"]
