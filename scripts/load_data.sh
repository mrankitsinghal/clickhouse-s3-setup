#!/bin/bash

FILENAME="events.csv"
URL="http://localhost:8123/"

if [ ! -f "$FILENAME" ]; then
    echo "Error: $FILENAME not found. Run generate_data.sh first."
    exit 1
fi

echo "Loading $FILENAME into ClickHouse..."

cat "$FILENAME" | curl -u default:clickhouse "$URL?query=INSERT+INTO+events_local+FORMAT+CSV" --data-binary @-

if [ $? -eq 0 ]; then
    echo "Data loaded successfully."
else
    echo "Error loading data."
fi
