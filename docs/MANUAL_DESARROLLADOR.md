# Manual de Desarrollador

Guía técnica para equipos de dominio e ingeniería de datos que extienden la plataforma Data Mesh: arquitectura, configuración, desarrollo con dbt y buenas prácticas.

---

## 1. Visión arquitectónica

### 1.1 Principios Data Mesh

| Principio | Implementación en este proyecto |
|-----------|--------------------------------|
| **Domain-oriented ownership** | Cada dominio tiene bucket MinIO + proyecto dbt en `domains/<nombre>/dbt/` |
| **Data as a product** | Tablas marts documentadas con contratos en `schema.yml` |
| **Self-serve data platform** | Trino + dbt permiten publicar sin tickets al equipo central |
| **Federated computational governance** | Convenciones de buckets, esquemas y capas (raw → staging → marts) |

### 1.2 Diagrama de componentes

```
                    ┌─────────────────────────────────────────┐
                    │           Red Docker: datamesh-net       │
                    │                                         │
  ┌──────────┐      │  ┌─────────┐    ┌──────────────────┐   │
  │ dbt Core │──────┼─▶│  Trino  │───▶│  Hive Metastore  │   │
  │ (host)   │ SQL  │  │  :8080  │    │  :9083           │   │
  └──────────┘      │  └────┬────┘    └────────┬─────────┘   │
                    │       │ S3A               │ JDBC        │
                    │       ▼                   ▼             │
                    │  ┌─────────┐    ┌──────────────────┐   │
                    │  │  MinIO  │    │  PostgreSQL      │   │
                    │  │  :9000  │    │  metastore-db    │   │
                    │  └─────────┘    └──────────────────┘   │
                    └─────────────────────────────────────────┘
```

### 1.3 Flujo de datos (dominio Ventas)

```
MinIO bucket: domain-ventas
       │
       ▼
raw/pedidos/  ──▶  minio.domain_ventas.raw_pedidos
       │
       │  dbt run (staging)
       ▼
minio.domain_ventas_staging.stg_pedidos  (view)
       │
       │  dbt run (marts)
       ▼
minio.domain_ventas_marts.fct_ventas_diarias  (table / Parquet)
```

---

## 2. Estructura del repositorio

```
datamesh/
├── docker-compose.yml              # Orquestación de servicios
├── requirements.txt                # dbt-core + dbt-trino
├── .gitignore
│
├── data/                           # Volúmenes persistentes (gitignored)
│   ├── minio/
│   └── postgres/
│
├── trino-config/
│   ├── catalog/minio.properties    # Conector Hive → MinIO
│   ├── config.properties           # Coordinador Trino
│   ├── node.properties
│   └── jvm.config
│
├── hive-config/
│   └── metastore-site.xml          # Metastore: Postgres + S3A MinIO
│
├── dbt/                            # Proyecto dbt central (plantilla)
│   ├── dbt_project.yml
│   ├── profiles.yml
│   └── models/
│       ├── staging/
│       └── marts/
│
├── domains/                        # Ownership por dominio
│   ├── ventas/dbt/                 # Proyecto dbt autónomo Ventas
│   │   ├── dbt_project.yml
│   │   ├── profiles.yml
│   │   └── models/
│   └── clientes/dbt/               # Placeholder para nuevo dominio
│
├── scripts/
│   ├── bootstrap.sql               # DDL + datos de prueba
│   ├── bootstrap.ps1
│   └── bootstrap.sh
│
└── docs/
    ├── MANUAL_USUARIO.md
    └── MANUAL_DESARROLLADOR.md
```

---

## 3. Servicios Docker

### 3.1 Tabla de servicios

| Servicio | Imagen | Puerto | Función |
|----------|--------|--------|---------|
| `minio` | `minio/minio:latest` | 9000, 9001 | Object storage S3-compatible |
| `minio-init` | `minio/mc:latest` | — | Crea buckets al arrancar |
| `metastore-db` | `postgres:15-alpine` | 5432 | Backend JDBC del metastore |
| `hive-metastore` | `bitsondatathings/hive-metastore` | 9083 | Registro de tablas Hive |
| `trino` | `trinodb/trino:latest` | 8080 | Motor SQL federado |

### 3.2 Variables de entorno clave

**MinIO:**

```yaml
MINIO_ROOT_USER: minioadmin
MINIO_ROOT_PASSWORD: minioadmin
```

**PostgreSQL (metastore):**

```yaml
POSTGRES_DB: metastore_db
POSTGRES_USER: hive
POSTGRES_PASSWORD: hivepassword
```

**Hive Metastore:**

```yaml
METASTORE_DB_HOSTNAME: metastore-db
METASTORE_TYPE: postgres
METASTORE_DB_PORT: 5432
```

### 3.3 Imagen Hive Metastore

La imagen `bitsondatathings/hive-metastore:latest` **no existe en Docker Hub**. Es un alias local de [bitsondatadev/hive-metastore](https://hub.docker.com/r/bitsondatadev/hive-metastore):

```powershell
docker pull bitsondatadev/hive-metastore:latest
docker tag bitsondatadev/hive-metastore:latest bitsondatathings/hive-metastore:latest
```

> **Advertencia:** Imagen solo para demos. No usar en producción.

### 3.4 Volúmenes

Todos los bind mounts usan **rutas relativas** para compatibilidad Windows/Linux:

```yaml
- ./data/minio:/data
- ./data/postgres:/var/lib/postgresql/data
- ./trino-config/catalog:/etc/trino/catalog:ro
- ./hive-config/metastore-site.xml:/opt/apache-hive-metastore-3.0.0-bin/conf/metastore-site.xml:ro
```

---

## 4. Configuración Trino

### 4.1 Catálogo `minio` (`trino-config/catalog/minio.properties`)

A partir de **Trino 482**, el soporte legacy `hive.s3.*` y `fs.hadoop.enabled` fue eliminado. El catálogo usa el **filesystem S3 nativo**:

```properties
connector.name=hive
hive.metastore.uri=thrift://hive-metastore:9083
fs.s3.enabled=true
s3.aws-access-key=minioadmin
s3.aws-secret-key=minioadmin
s3.endpoint=http://minio:9000
s3.region=us-east-1
s3.path-style-access=true
hive.non-managed-table-writes-enabled=true
hive.storage-format=PARQUET
```

**Notas para desarrolladores:**

- `hive.metastore.uri` usa el hostname Docker interno (`hive-metastore`), no `localhost`
- dbt y clientes externos conectan a Trino en `localhost:8080`; Trino resuelve MinIO internamente
- `hive.non-managed-table-writes-enabled=true` es necesario para que dbt cree tablas en ubicaciones S3 externas
- `s3.path-style-access=true` y `s3.region` son obligatorios con MinIO
- Propiedades obsoletas que **no** deben usarse: `hive.s3.*`, `hive.s3select-pushdown.enabled`, `hive.allow-drop-table`, `hive.allow-rename-table`

### 4.2 `node.properties`

```properties
node.environment=datamesh_local
node.data-dir=/data/trino
node.id=trino-coordinator-1
```

`node.environment` solo admite `[a-z0-9][_a-z0-9]*` (sin guiones). Un valor como `datamesh-local` impide el arranque de Trino.

### 4.3 Añadir un nuevo conector

Crea un archivo en `trino-config/catalog/<nombre>.properties` y reinicia Trino:

```powershell
docker compose restart trino
```

---

## 5. Configuración Hive Metastore

Archivo: `hive-config/metastore-site.xml`

Propiedades críticas:

| Propiedad | Valor | Propósito |
|-----------|-------|-----------|
| `javax.jdo.option.ConnectionURL` | `jdbc:postgresql://metastore-db:5432/metastore_db` | Backend de metadatos |
| `hive.metastore.warehouse.dir` | `s3a://warehouse/` | Warehouse por defecto |
| `fs.s3a.endpoint` | `http://minio:9000` | Endpoint MinIO |
| `fs.s3a.path.style.access` | `true` | Requerido para MinIO |

---

## 6. Desarrollo con dbt

### 6.1 Instalación

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
```

Dependencias: `dbt-core` + `dbt-trino` (ver `requirements.txt`).

### 6.2 Perfil de conexión (`profiles.yml`)

Ejemplo del dominio Ventas (`domains/ventas/dbt/profiles.yml`):

```yaml
data_mesh_ventas:
  target: dev
  outputs:
    dev:
      type: trino
      method: none
      host: localhost
      port: 8080
      user: admin
      database: minio          # Catálogo Trino
      schema: domain_ventas    # Esquema base del dominio
      threads: 4
      http_scheme: http
```

**Convención de esquemas dbt-trino:**

| Config model | Esquema resultante |
|--------------|-------------------|
| `+schema: staging` | `domain_ventas_staging` |
| `+schema: marts` | `domain_ventas_marts` |
| Sin custom schema | `domain_ventas` |

### 6.3 Ejecutar dbt (dominio Ventas)

```powershell
$env:DBT_PROFILES_DIR = ".\domains\ventas\dbt"
cd domains\ventas\dbt

dbt debug          # Verificar conexión
dbt run            # Ejecutar modelos
dbt test           # Ejecutar tests
dbt docs generate  # Generar documentación
dbt docs serve     # Servidor docs en :8080 (cambiar puerto si Trino ocupa 8080)
```

### 6.4 Estructura de un modelo

**Source** (`models/sources.yml`):

```yaml
sources:
  - name: ventas_raw
    database: minio
    schema: domain_ventas
    tables:
      - name: raw_pedidos
```

**Staging** (`models/staging/stg_pedidos.sql`):

```sql
{{ config(materialized='view') }}

select
    pedido_id,
    cast(cantidad as double) * precio_unitario as importe_total,
    ...
from {{ source('ventas_raw', 'raw_pedidos') }}
```

**Mart** (`models/marts/fct_ventas_diarias.sql`):

```sql
{{ config(materialized='table', tags=['data_product']) }}

select ...
from {{ ref('stg_pedidos') }}
group by fecha_pedido
```

**Tests** (`models/schema.yml`):

```yaml
models:
  - name: fct_ventas_diarias
    columns:
      - name: fecha_pedido
        tests: [unique, not_null]
```

---

## 7. Crear un nuevo dominio

### Paso 1 — Bucket MinIO

Añade el bucket en `docker-compose.yml` (servicio `minio-init`):

```yaml
mc mb --ignore-existing local/domain-nuevo-dominio &&
```

Recrea el init:

```powershell
docker compose up minio-init --force-recreate
```

### Paso 2 — Esquema y datos raw

Añade bloques en `scripts/bootstrap.sql`:

```sql
CREATE SCHEMA IF NOT EXISTS minio.domain_nuevo
WITH (location = 's3a://domain-nuevo-dominio/');

DROP TABLE IF EXISTS minio.domain_nuevo.raw_eventos;

CREATE TABLE minio.domain_nuevo.raw_eventos
WITH (
    format = 'PARQUET',
    external_location = 's3a://domain-nuevo-dominio/raw/eventos/'
)
AS SELECT ... ;
```

### Paso 3 — Proyecto dbt

Copia la estructura de `domains/ventas/dbt/`:

```
domains/nuevo-dominio/dbt/
├── dbt_project.yml    # name: nuevo_dominio_domain, profile: data_mesh_nuevo
├── profiles.yml       # schema: domain_nuevo
└── models/
    ├── sources.yml
    ├── schema.yml
    ├── staging/
    └── marts/
```

### Paso 4 — Validar

```powershell
.\scripts\bootstrap.ps1 -SkipDbt
$env:DBT_PROFILES_DIR = ".\domains\nuevo-dominio\dbt"
cd domains\nuevo-dominio\dbt
dbt run && dbt test
```

---

## 8. Script de bootstrap

### 8.1 `bootstrap.sql`

- Idempotente: `DROP TABLE IF EXISTS` + `CREATE TABLE AS SELECT`
- Crea esquemas con ubicación S3 explícita
- Inserta datos de prueba via `VALUES`
- Consulta final de verificación de conteos

### 8.2 Ejecución programática

El script PowerShell (`bootstrap.ps1`):

1. Espera respuesta HTTP de Trino (`/v1/info`)
2. Pipa `bootstrap.sql` al CLI Trino dentro del contenedor
3. Opcionalmente ejecuta `dbt debug`, `dbt run`, `dbt test`

```powershell
# Variables internas
$env:DBT_PROFILES_DIR = "domains\ventas\dbt"
docker exec -i trino trino --server http://localhost:8080 --catalog minio < scripts/bootstrap.sql
```

---

## 9. Convenciones de gobernanza federada

### 9.1 Nomenclatura

| Elemento | Patrón | Ejemplo |
|----------|--------|---------|
| Bucket MinIO | `domain-<dominio>` | `domain-ventas` |
| Esquema raw | `domain_<dominio>` | `domain_ventas` |
| Esquema staging | `domain_<dominio>_staging` | `domain_ventas_staging` |
| Esquema marts | `domain_<dominio>_marts` | `domain_ventas_marts` |
| Tabla raw | `raw_<entidad>` | `raw_pedidos` |
| Tabla staging | `stg_<entidad>` | `stg_pedidos` |
| Tabla mart | `fct_<metrica>` / `dim_<entidad>` | `fct_ventas_diarias` |

### 9.2 Capas medallion por dominio

```
raw/          → Ingesta, sin transformaciones
staging/      → Limpieza, tipado, reglas de calidad básicas
marts/        → Productos de datos agregados y documentados
```

### 9.3 Tags dbt recomendados

```yaml
tags: ["ventas", "staging"]           # Capa + dominio
tags: ["ventas", "marts", "data_product"]  # Producto publicado
```

---

## 10. Debugging

### 10.1 Logs por servicio

```powershell
docker compose logs -f trino
docker compose logs -f hive-metastore
docker compose logs -f minio
docker compose logs metastore-db
```

### 10.2 Metastore no conecta a Postgres

```powershell
docker exec metastore-db pg_isready -U hive -d metastore_db
docker compose logs hive-metastore | Select-String -Pattern "error" -CaseSensitive:$false
```

### 10.3 Trino no ve tablas

1. Verifica que el bootstrap se ejecutó correctamente
2. Comprueba el metastore: `SHOW SCHEMAS FROM minio;`
3. Reinicia Trino tras cambios en catálogo: `docker compose restart trino`

### 10.4 dbt falla al crear tablas

| Error | Solución |
|-------|----------|
| `Schema not found` | Ejecuta bootstrap o crea esquema manualmente |
| `Access Denied` | Verifica credenciales S3 en `minio.properties` |
| `External location already in use` | `DROP TABLE` previo o cambia `external_location` |

### 10.5 Inspeccionar metadatos Postgres

```powershell
docker exec -it metastore-db psql -U hive -d metastore_db -c 'SELECT "NAME", "DB_LOCATION_URI" FROM "DBS";'
```

---

## 11. Extensión y producción

Este entorno es una **POC local**. Para producción considera:

| Área | Mejora |
|------|--------|
| **Seguridad** | TLS, autenticación Trino (OAuth/LDAP), rotación de credenciales MinIO |
| **Metastore** | Imagen oficial `apache/hive:4.x` o managed service (AWS Glue, etc.) |
| **Orquestación** | Kubernetes + Helm, separación coordinator/workers Trino |
| **Gobernanza** | Data catalog (DataHub, OpenMetadata), contratos de datos |
| **CI/CD** | GitHub Actions con `dbt run` + tests en PR |
| **Observabilidad** | Prometheus + Grafana para Trino y MinIO |

---

## 12. Referencias técnicas

- [Trino Hive connector](https://trino.io/docs/current/connector/hive.html)
- [dbt-trino adapter](https://github.com/starburstdata/dbt-trino)
- [bitsondatadev/hive-metastore](https://hub.docker.com/r/bitsondatadev/hive-metastore)
- [MinIO S3 compatibility](https://min.io/docs/minio/linux/developers/minio-drivers.html)
- [Data Mesh — Zhamak Dehghani](https://martinfowler.com/articles/data-monolith-to-mesh.html)
- [Repositorio del proyecto](https://github.com/gracobjo/datamesh)
