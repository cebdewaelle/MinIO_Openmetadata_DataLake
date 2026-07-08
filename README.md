# DataLake MinIO — Capteurs industriels

DataLake basé sur MinIO pour l'ingestion et le stockage de données de capteurs industriels (5 lignes de production, 1 mesure/minute).

## Architecture en couches

```
raw/          → données brutes CSV, immuables, source de vérité
staging/      → données transformées en Parquet, schéma Silver unifié
curated/      → données certifiées, consommables par les analystes
archive/      → tier froid (minio-cold), alimenté automatiquement par ILM
```


## Prérequis

- Docker + Docker Compose
- Python 3.12+ avec venv


## Structure du projet

```
.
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

