# ClickHouse S3 Storage Policy POC

This Proof of Concept demonstrates how to use ClickHouse storage policies to move data from "hot" local storage to "cold" S3 storage based on a TTL (Time To Live).

## Overview

The setup includes:
- **ClickHouse Server**: The database instance.
- **ClickHouse Keeper**: Coordination service for `ReplicatedMergeTree`.
- **MinIO**: S3-compatible object storage (simulating AWS S3).

Data flow:
1. Data is inserted into `events_local`.
2. New data resides on the `default` (local) disk.
3. Data older than 1 hour is automatically moved to the `s3` disk (MinIO) by the background TTL merge process.

## Prerequisites

- Docker and Docker Compose
- `curl` (for data upload)

## Quick Start

### 1. Start Services

```bash
docker-compose up -d
```

Wait for all services to be healthy. MinIO will automatically create the `clickhouse-bucket`.

### 2. Create Table

Apply the schema to create the table with the storage policy:

```bash
cat scripts/schema.sql | curl -u default:clickhouse 'http://localhost:8123/' --data-binary @-
```

### 3. Generate and Load Data

Generate test data (timestamps spanning the last 2 hours):

```bash
./scripts/generate_data.sh
```

Load the data into ClickHouse:

```bash
./scripts/load_data.sh
```

### 4. Verify Data Movement

Check where the data parts are stored:

```bash
curl 'http://localhost:8123/?query=SELECT+disk_name,count()+FROM+system.parts+WHERE+table=%27events_local%27+GROUP+BY+disk_name'
```

You should see counts for both `default` (hot) and `s3` (cold).

To force a move (if TTL hasn't triggered yet), you can optimize the table:

```bash
curl 'http://localhost:8123/?query=OPTIMIZE+TABLE+events_local+FINAL'
```

### 5. Verify Hybrid Query

Run the hybrid select test to confirm data is accessible from both local disk and S3:

```bash
./scripts/test_hybrid_select.sh
```

## Configuration Details

- **`config/storage_policy.xml`**: Defines the `hot_cold_policy`.
- **`docker-compose.yml`**: Orchestrates the services.
