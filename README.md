# DataLake MinIO — Capteurs industriels

DataLake basé sur MinIO pour l'ingestion et le stockage de données de capteurs industriels (5 lignes de production, 1 mesure/minute).

## Architecture en couches

```
raw/          → données brutes CSV, immuables, source de vérité
staging/      → données transformées en Parquet, schéma Silver unifié
curated/      → données certifiées, consommables par les analystes
archive/      → tier froid (minio-cold), alimenté automatiquement par ILM
```

Partitionnement Hive-style :

```
<bucket>/production_lines/line=<lineX>/year=YYYY/month=MM/<fichier>
```

LineA est ingérée en **chunks journaliers** (simulation de flux réel). Les autres lignes sont ingérées en fichier unique par run.


## Prérequis

- Docker + Docker Compose
- Python 3.12+ avec venv


## Structure du projet

```
.
├── airflow
|   └── dags            # traitements lancés par airflow
├── boto3_ingestion
|   └── upload_raw.py   # script d'ingestion initiale
├── checksums/          # Hashs d'intégrité
├── data/               # Dichiers CSV bruts (ajout au .gitignore)
├── docs/               # Schémas, documentation...
├── docker-compose.yml
├── minio/
│   ├── init-minio.sh   # Init buckets / policies / users / ILM
|   ├── init-minio-cold.sh   # Init bucket archive
│   └── policies/       # JSON IAM par rôle
├── requirements.txt
├── .env.example        # exemple de .env avec données bidon (committé)
└── .env                # secrets non committés (ajout au .gitignore)
```

## Stack technique

| Composant | Version | Rôle |
|-----------|---------|------|
| MinIO | latest | Stockage objet S3-compatible |
| boto3 | latest | Outil d'ingestion de données (s3) |
| Apache Airflow | 2.9.3 | Orchestration ETL (LocalExecutor) |
| PostgreSQL | 15 | Backend Airflow |


## MinIO

### Création des buckets 

Il est possible de créer les buckets de plusieurs manières: 
- via l'interface de MinIO 

![alt text](docs/img/MinIO_creation_buckets.png)


- via un shell qui peut être exécuté lors du docker compose up (dans ce cas, les users, policies et ILM peuvent être créés / gérés en même temps). 

![alt text](docs/img/MinIO_buckets.png)

![alt text](docs/img/MinIO_archive.png)


### IAM MinIO — Utilisateurs et droits

Voir [docs/droits_et_gouvernance.md](docs/droits_et_gouvernance.md) pour la matrice complète.

| Utilisateur | raw/ | staging/ | curated/ | archive/ |
|-------------|:----:|:--------:|:--------:|:--------:|
| `ingestion` | R/W | — | — | — |
| `etl` | R | R/W | R/W | — |
| `engineer` | R/W | R/W | R/W | — |
| `analyst` | — | — | R | — |
| `openmetadata` | R | R | R | R |


## Pipeline ETL — DAGs Airflow

### Vue d'ensemble

Les DAGs d'ingestion se déclenchent **manuellement** (ou peuvent être planifiés). Les DAGs de transformation s'enchaînent **automatiquement** via le mécanisme Airflow Datasets — dès qu'un DAG d'ingestion termine avec succès, son transform associé démarre sans intervention.

```
[Manuel]  ingest_raw_csv      ──► (Dataset RAW_MULTI) ──► transform_staging
[Manuel]  ingest_lineA_batch  ──► (Dataset RAW_LINEA) ──► transform_lineA_batch
```

L'onglet **Datasets** dans l'UI Airflow affiche le graphe de dépendances entre DAGs.

### Détail des DAGs

| DAG | Déclenchement | Source | Destination | Pattern |
|-----|--------------|--------|-------------|---------|
| `ingest_raw_csv` | Manuel | `data/` LineB→E | `raw/` CSV | 4 tâches statiques |
| `ingest_lineA_batch` | Manuel | `data/` LineA | `raw/` CSV/jour + manifest | Dynamic task mapping |
| `transform_staging` | Auto (Dataset) | `raw/` LineB→E | `staging/` Parquet | 4 tâches statiques |
| `transform_lineA_batch` | Auto (Dataset) | `raw/` LineA chunks | `staging/` Parquet/jour | Dynamic task mapping |

### `ingest_raw_csv`
- 4 tâches upload en parallèle (LineB, C, D, E) + `verify_md5`
- `verify_md5` déclare le Dataset `RAW_MULTI` → déclenche `transform_staging`
- Idempotent : skip si MD5 identique en MinIO
- Credentials : user `ingestion`

### `ingest_lineA_batch`
- Découpe LineA (~10 000 lignes) en chunks journaliers (~1 440 lignes/jour)
- Dynamic task mapping : une tâche `upload_chunk` par jour, créée à l'exécution
- `write_manifest` génère `raw/production_lines/line=lineA/LineA_manifest.json`
- `write_manifest` déclare le Dataset `RAW_LINEA` → déclenche `transform_lineA_batch`
- Credentials : user `ingestion`

### `transform_staging`
- Déclenché automatiquement après `ingest_raw_csv`
- Lit les CSV depuis `raw/` et écrit des Parquet dans `staging/`
- Transformations : colonnes en lowercase, timestamp ISO 8601, types explicites
- `elapsed_time` absent sur LineC/D/E → `NULL`
- Parquet compressé snappy, métadonnées : md5, source, rows
- Credentials : user `etl`

### `transform_lineA_batch`
- Déclenché automatiquement après `ingest_lineA_batch`
- Découvre les chunks dans `raw/` via `list_objects_v2` (pas de dépendance filesystem)
- Dynamic task mapping : une tâche `transform_chunk` par chunk trouvé
- Credentials : user `etl`


## Ingestion manuelle (ligne de commande )

Pour uploader les CSV sans passer par Airflow (passe par boto3) :

```bash
# Créer le venv et installer les dépendances
python3 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt

# Vérifier les chemins cibles (sans uploader)
AWS_ENDPOINT_URL=http://localhost:9000 .venv/bin/python ingestion/upload_raw.py --dry-run

# Uploader vers raw/ avec validation MD5 côté serveur
AWS_ENDPOINT_URL=http://localhost:9000 .venv/bin/python ingestion/upload_raw.py

# Vérifier l'intégrité post-upload
AWS_ENDPOINT_URL=http://localhost:9000 .venv/bin/python ingestion/upload_raw.py --verify
```

> Note : le CLI upload toutes les lignes (y compris LineA) en fichier unique. Pour le mode chunks de LineA, utiliser le DAG `ingest_lineA_batch`.


