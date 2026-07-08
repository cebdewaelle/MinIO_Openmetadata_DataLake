# MinIO Cold — Archive tiering (ILM)

## Problème

`minio-cold-init` échoue au démarrage (exit 126, `/init-minio-cold.sh: Is a directory`) :
au moment où le conteneur a été créé, le fichier hôte `minio/init-minio-cold.sh`
n'existait pas encore, donc Docker a monté un dossier vide à la place du fichier
bind-mounté. Le fichier existe maintenant côté hôte mais est vide (0 octet) : le
script reste à écrire.

Par ailleurs `init-minio.sh` crée par erreur un bucket `local/archive` sur le
serveur **hot**, alors que l'archive doit vivre uniquement sur **minio-cold**.

## Décisions

- **Modèle d'accès à l'archive : tiering ILM transparent.** `minio-cold` n'a
  aucun utilisateur applicatif ni policy — seul le compte root
  (`MINIO_COLD_ROOT_USER`/`MINIO_COLD_ROOT_PASSWORD`) y est utilisé. Les clients
  ne s'y connectent jamais directement ; MinIO proxifie automatiquement les
  lectures d'objets transitionnés depuis le bucket source sur le hot.
- **Périmètre de la règle de lifecycle :** `curated` et `staging` (pas `raw`,
  qui est une zone de transit).
- **Durées :** transition vers le tier froid après **180 jours**, suppression
  définitive après **730 jours** (2 ans).
- Les 5 fichiers de policy JSON existants (`minio/policies/*.json`) restent
  inchangés. La référence à `archive` dans `policy-openmetadata.json` est
  inerte côté hot (aucun bucket de ce nom là-bas) — sans effet, donc rien à
  corriger.

## Répartition des scripts (conforme aux commentaires de `docker-compose.yml`)

- `minio-cold-init` → `init-minio-cold.sh`, tourne contre l'alias **cold**
  (`http://minio-cold:9000`, credentials root cold) : crée uniquement le bucket
  `archive`.
- `minio-init` → `init-minio.sh`, tourne contre l'alias **hot** (`local`,
  `http://minio:9000`) : buckets `raw/staging/curated` + policies + users
  (existant, inchangé) + retrait de la ligne `mb local/archive` + ajout de :
  1. `mc ilm tier add minio local COLD-TIER --endpoint http://minio-cold:9000
     --access-key "${MINIO_COLD_ROOT_USER}" --secret-key
     "${MINIO_COLD_ROOT_PASSWORD}" --bucket archive`
  2. `mc ilm rule add --transition-days "180" --transition-tier "COLD-TIER"
     --expire-days "730" local/curated`
  3. Idem pour `local/staging`

`depends_on: minio-cold-init: service_completed_successfully` sur `minio-init`
garantit que le bucket `archive` existe côté cold avant que le tier ne soit
enregistré.

## Hors périmètre

- Pas de règle de lifecycle sur `raw`.
- Pas d'utilisateurs/policies créés sur `minio-cold`.
- Pas de changement aux fichiers JSON de policy.
