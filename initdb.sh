#!/bin/bash

set -e

export PGUSER="$POSTGRES_USER"

TEMPLATE_DB_NAME="template_gis_fts"

echo "Creating template database: $TEMPLATE_DB_NAME"

psql -v ON_ERROR_STOP=1 --dbname="$POSTGRES_DB" <<- EOSQL
CREATE DATABASE $TEMPLATE_DB_NAME IS_TEMPLATE true;
EOSQL


for DB in "$TEMPLATE_DB_NAME" "$POSTGRES_DB"; do
    echo "Loading spatial (PostGIS) and text search (PGroonga) extensions into $DB"
    export PGDATABASE="$DB"

    psql -v ON_ERROR_STOP=1 <<- EOSQL
        CREATE EXTENSION IF NOT EXISTS postgis;
        CREATE EXTENSION IF NOT EXISTS postgis_topology;

        CREATE EXTENSION IF NOT EXISTS fuzzystrmatch;
        CREATE EXTENSION IF NOT EXISTS postgis_tiger_geocoder;
        
        CREATE EXTENSION IF NOT EXISTS pgroonga;

        CREATE EXTENSION IF NOT EXISTS vector;
EOSQL
done