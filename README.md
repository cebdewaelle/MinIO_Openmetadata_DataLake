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
├── data/               # Dichiers CSV bruts (ajout au .gitignore)
├── docs/               # Schémas, documentation...
├── docker-compose.yml
├── requirements.txt
└── .env                # secrets non committés (ajout au .gitignore)
```


