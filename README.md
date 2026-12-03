# n8n Fork — Deploy en Railway

Deploy de n8n self-hosted en Railway para el stack de automatizaciones SaaS.

## Stack

- **n8n** `n8nio/n8n:3.4.3` — pinneado en el `Dockerfile`. La última publicada es `3.5.2`; subir es cambiar una línea.
- **Postgres** managed por Railway (plugin built-in)
- **HTTPS** automático con dominio de Railway
- **Encryption key** persistente para credenciales

## Deploy paso a paso

### 1. Crear proyecto en Railway

1. Entrá a [railway.app](https://railway.app) → **New Project**
2. **Deploy from GitHub repo** → seleccioná `hnkatze/n8n_fork`
3. Railway detecta el `Dockerfile` y arranca el build

### 2. Agregar Postgres

1. En el proyecto → **New → Database → Add PostgreSQL**
2. Se crea automáticamente con variables `PGHOST`, `PGPORT`, `PGDATABASE`, `PGUSER`, `PGPASSWORD`

### 3. Configurar variables de entorno del servicio n8n

Copiar desde `.env.example`. En Railway → service n8n → **Variables**:

| Variable | Valor |
|----------|-------|
| `N8N_ENCRYPTION_KEY` | Generar con `openssl rand -hex 32` — **NO lo pierdas** |
| `N8N_HOST` | `${{RAILWAY_PUBLIC_DOMAIN}}` |
| `WEBHOOK_URL` | `https://${{RAILWAY_PUBLIC_DOMAIN}}/` |
| `N8N_PROTOCOL` | `https` |
| `N8N_PORT` | `5678` |
| `N8N_LISTEN_ADDRESS` | `0.0.0.0` |
| `DB_TYPE` | `postgresdb` |
| `DB_POSTGRESDB_HOST` | `${{Postgres.PGHOST}}` |
| `DB_POSTGRESDB_PORT` | `${{Postgres.PGPORT}}` |
| `DB_POSTGRESDB_DATABASE` | `${{Postgres.PGDATABASE}}` |
| `DB_POSTGRESDB_USER` | `${{Postgres.PGUSER}}` |
| `DB_POSTGRESDB_PASSWORD` | `${{Postgres.PGPASSWORD}}` |
| `GENERIC_TIMEZONE` | `America/Tegucigalpa` |
| `TZ` | `America/Tegucigalpa` |
| `N8N_SECURE_COOKIE` | `true` |
| `N8N_RUNNERS_ENABLED` | `true` |

Railway auto-interpola las variables `${{Postgres.VAR}}` del plugin de Postgres. No tenés que copiar los valores a mano.

El `Dockerfile` fija además, en su bloque `ENV`: `NODE_ENV`, `N8N_PORT`,
`N8N_PROTOCOL`, `N8N_METRICS`, `N8N_DIAGNOSTICS_ENABLED`,
`N8N_PERSONALIZATION_ENABLED`, `N8N_ENFORCE_SETTINGS_FILE_PERMISSIONS`,
`N8N_RUNNERS_ENABLED`, `N8N_RUNNERS_TASK_TIMEOUT`, `GENERIC_TIMEZONE` y `TZ`.
No hace falta duplicarlas como service variables; si necesitás otro valor por
entorno, definilas ahí y ganan sobre el `ENV` de la imagen.

`N8N_LISTEN_ADDRESS` queda sin setear a propósito: el default de n8n es dual-stack
(`::`) y forzarlo a `0.0.0.0` lo dejaría IPv4-only.

### 4. Generar un dominio público

Service n8n → **Settings → Networking → Generate Domain**

Railway te da algo tipo `n8n-production-abc.up.railway.app`. Ese valor reemplaza donde dice `your-app.up.railway.app` en las variables anteriores (o usá la referencia `${{RAILWAY_PUBLIC_DOMAIN}}`).

### 5. Redeploy

Después de setear variables, Railway redeploya solo. Vas a ver logs en tiempo real.

### 6. Primer login

Abrí la URL pública → crear cuenta owner. Listo, tu n8n está en producción con HTTPS.

## Recordatorio crítico

**`N8N_ENCRYPTION_KEY`** cifra todas las credenciales guardadas en n8n (OpenAI, Telegram, etc). Si la perdés, perdés acceso a todas esas credenciales y tenés que re-ingresarlas. **Guardala en tu password manager.**

## Migración 2.x → 3.x

El `Dockerfile` estaba pinneado en `2.28.6` y ahora apunta a `3.4.3`. **No hay
rollback**: volver a 2.x exige restaurar un backup, no alcanza con cambiar el tag.

Antes de que este cambio llegue a producción, en la instancia 2.x que ya está
corriendo en Railway:

1. **Migration Report** — `Settings > Migration Report` (owner/admin). Lista los
   workflows y settings de *esta* instancia que 3.0 rompe. Resolvé o marcá
   "won't fix" cada ítem. Desde 3.5.0 el reporte ya no aparece en instancias 3.x,
   así que corrélo **antes** de subir.
2. **Backup completo** de Postgres (`pg_dump` del plugin de Railway).
3. **Probar en staging** o en una instancia descartable, no directo en producción.

**Un arranque fallido tampoco te salva.** Las migraciones de Postgres corren
*antes* de que n8n termine de levantar, así que un contenedor que muere por un
error de configuración deja la base igual migrada hacia adelante. El backup es
la única red.

Qué cambia en 3.x y pega acá:

| Cambio | Impacto en este deploy |
|---|---|
| `N8N_RUNNERS_TASK_TIMEOUT` baja de 300s a 60s | Code nodes de más de un minuto fallan. El `Dockerfile` lo fija en `300` para conservar el comportamiento 2.x |
| `~/.n8n/binaryData` pasa a `~/.n8n/storage` | Si montás un volumen en la ruta vieja, cambiala. **n8n no arranca si existen las dos** |
| `N8N_DEFAULT_BINARY_DATA_MODE=default` eliminado | Válidos: `filesystem`, `s3`, `azure`, `database`. n8n **arranca igual**: avisa por log y cae a `filesystem`. En Railway el disco es efímero, así que los binarios se pierden en cada redeploy salvo que montes un volumen o uses `s3` |
| `N8N_UNVERIFIED_PACKAGES_ENABLED` pasa de `true` a `false` | Los community nodes instalados sin verificar **dejan de cargar**. Si usás alguno, ponelo en `true` antes de subir |
| La credencial de Slack ahora exige **Signing Secret** | Los **Slack Trigger dejan de recibir eventos** hasta que cargues el signing secret de tu Slack app. Para un stack de automatizaciones es la rotura más probable |
| `$getPairedItem` eliminado; el nodo Execute Sub-workflow pierde las fuentes Local File y URL | Workflows que los usen fallan en runtime |
| `N8N_DB_PING_TIMEOUT` → `DB_PING_TIMEOUT_MS` | Solo si lo tenías seteado |
| `N8N_PRE_EXECUTE_ERROR_CREATES_EXECUTION` eliminado | Si dependías de esas ejecuciones fallidas para alertar, mové la alerta al hook externo |
| Content Security Policy activa por default | Si un proxy inyecta scripts, los bloquea. Desactivá con `N8N_CONTENT_SECURITY_POLICY={}` |
| Lista SSRF por defecto más amplia (`100.64.0.0/10`, `2002::/16`, `64:ff9b::/96`, `::/128`) | Workflows que llamen esos rangos necesitan `N8N_SSRF_ALLOWED_IP_RANGES` |
| Límites de descompresión bajan (2 GiB → 256 MiB, 5.000 → 1.000 entradas) | Si descomprimís archivos grandes, fijá `N8N_COMPRESSION_NODE_MAX_DECOMPRESSED_SIZE_BYTES` y `N8N_COMPRESSION_NODE_MAX_ZIP_ENTRIES` |
| Nodos viejos eliminados (AI Agent v1, Edit Image 1.0/1.1, etc.) | Esos workflows fallan y no se activan al arrancar |
| Self-hosted requiere deploy con Docker | Ya lo cumplís: este repo deploya desde `Dockerfile` |

## Costos esperados

| Uso | Costo/mes |
|-----|-----------|
| Hobby plan (incluye $5 credits) | Gratis hasta agotar credits |
| Pro plan | $20 + consumo real |
| n8n + Postgres pequeño | ~$5-15/mo real |

## Arquitectura futura (cuando crezcas)

```
Railway (compute)          Supabase (data multi-tenant)
┌─────────────┐            ┌──────────────────────┐
│   n8n       │            │  Postgres + RLS      │
│   workflows │───────────▶│  tablas compartidas  │
│             │            │  con tenant_id       │
└─────────────┘            └──────────────────────┘
```

En este repo solo vive la infra de n8n. La data de negocio (appointments, cases, intakes) migrará a Supabase cuando superes 10-20 clientes.

## Desarrollo local

Este repo incluye un `docker-compose.yml` para correr n8n local con SQLite,
sin tocar Railway:

```bash
docker compose up -d
```

Abrir http://localhost:5678 — la primera vez pide crear la cuenta owner. Usa
`container_name: n8n-local` y el volumen `n8n_data`, así no choca con otro n8n
que tengas corriendo. `./files` queda bind-mounteado en `/files` para los nodos
Read/Write Files from Disk (el directorio ya está versionado con un `.gitkeep`).

Para probar otra versión: `N8N_VERSION=3.5.2 docker compose up -d`.

Si cambiás `N8N_PORT`, `WEBHOOK_URL` lo sigue solo. Si lo exponés por un túnel,
pasá `WEBHOOK_URL=https://...` explícito.

## Licencia

MIT — este repo solo configura n8n, n8n mismo tiene su propia licencia (Sustainable Use License).
