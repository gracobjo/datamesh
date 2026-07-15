# Data Mesh — Entorno Local de Pruebas

Plataforma analítica open source para simular un **Data Mesh** en local usando Docker Compose. Integra **MinIO** (Data Lakehouse distribuido), **Trino** (consultas federadas), **Hive Metastore** (catálogo de metadatos) y **dbt Core** (transformaciones autónomas por dominio).

> **Entorno de demostración.** No usar en producción sin endurecer seguridad, autenticación y gobernanza.

## Documentación

| Documento | Audiencia | Descripción |
|-----------|-----------|-------------|
| [Manual de Usuario](docs/MANUAL_USUARIO.md) | Analistas, consumidores de datos | Instalación, consultas SQL, consolas web, bootstrap |
| [Manual de Desarrollador](docs/MANUAL_DESARROLLADOR.md) | Equipos de dominio, ingeniería de datos | Arquitectura, dbt, extensión de dominios, configuración |

## Inicio rápido

### Requisitos

- Docker Desktop 4.x+ con Docker Compose v2 (**daemon en ejecución**)
- Python 3.10+ (para dbt)
- 8 GB RAM recomendados
- Puertos libres: 8080, 9000, 9001, 5432, 9083

### 1. Clonar e iniciar

```powershell
git clone https://github.com/gracobjo/datamesh.git
cd datamesh

# Alias de imagen Hive Metastore (requerido la primera vez)
docker pull bitsondatadev/hive-metastore:latest
docker tag bitsondatadev/hive-metastore:latest bitsondatathings/hive-metastore:latest

docker compose up -d
```

> **Trino 482+:** el catálogo MinIO usa el filesystem S3 nativo (`fs.s3.enabled` / `s3.*`). Las propiedades legacy `hive.s3.*` ya no son válidas. Ver [Manual de Desarrollador](docs/MANUAL_DESARROLLADOR.md#41-catálogo-minio-trino-configcatalogminioproperties).

### 2. Bootstrap de datos de prueba

```powershell
pip install -r requirements.txt
.\scripts\bootstrap.ps1
```

### 3. Verificar

| Servicio | URL | Credenciales |
|----------|-----|--------------|
| Trino UI | http://localhost:8080 | — |
| MinIO Console | http://localhost:9001 | `minioadmin` / `minioadmin` |
| MinIO API | http://localhost:9000 | `minioadmin` / `minioadmin` |

```sql
SELECT * FROM minio.domain_ventas_marts.fct_ventas_diarias;
```

## Arquitectura

```
┌─────────────┐     ┌──────────────┐     ┌─────────────┐
│  dbt Core   │────▶│    Trino     │────▶│ Hive        │
│  (dominios) │     │  :8080       │     │ Metastore   │
└─────────────┘     └──────┬───────┘     └──────┬──────┘
                           │                     │
                           ▼                     ▼
                    ┌─────────────┐     ┌─────────────┐
                    │   MinIO     │     │ PostgreSQL  │
                    │   :9000     │     │ (metadatos) │
                    └─────────────┘     └─────────────┘
```

## Estructura del proyecto

```
datamesh/
├── docker-compose.yml          # Orquestación de servicios
├── trino-config/               # Catálogo y configuración Trino
├── hive-config/                # Hive Metastore + MinIO
├── dbt/                        # Proyecto dbt central (plantilla)
├── domains/                    # Proyectos dbt por dominio
│   └── ventas/dbt/
├── scripts/                    # Bootstrap SQL y automatización
└── docs/                       # Manuales de usuario y desarrollador
```

## Pilares Data Mesh implementados

| Pilar | Componente | Implementación |
|-------|------------|----------------|
| **Data as a Product** | MinIO | Buckets por dominio (`domain-ventas`, `domain-clientes`) |
| **Self-Serve Platform** | Trino + dbt | SQL federado y transformaciones autónomas |
| **Federated Governance** | Hive Metastore | Metadatos compartidos, datos físicamente separados |
| **Domain Ownership** | `domains/` | Cada equipo posee su proyecto dbt |

## Licencia

Proyecto de demostración con fines educativos. Componentes third-party sujetos a sus licencias respectivas (Apache 2.0, etc.).

## Repositorio

https://github.com/gracobjo/datamesh
