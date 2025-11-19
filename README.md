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
curl -u default:clickhouse 'http://localhost:8123/?query=SELECT+disk_name,count()+FROM+system.parts+WHERE+table=%27events_local%27+AND+active+GROUP+BY+disk_name'
```

You should see counts for both `default` (hot) and `s3` (cold).

To force a move (if TTL hasn't triggered yet), you can optimize the table:

```bash
echo "OPTIMIZE TABLE events_local FINAL" | curl -u default:clickhouse -X POST 'http://localhost:8123/' --data-binary @-
```

### 5. Verify Hybrid Query

Run the hybrid select test to confirm data is accessible from both local disk and S3:

```bash
./scripts/test_hybrid_select.sh
```

## Debugging & Validation

### System Status

**Check timezone configuration:**
```bash
curl -s -u default:clickhouse 'http://localhost:8123/?query=SELECT+now(),+timezone()+FORMAT+Pretty'
```

**View overall system status:**
```bash
curl -s -u default:clickhouse 'http://localhost:8123/?query=SELECT+%27Timezone%27+as+metric,+timezone()+as+value+UNION+ALL+SELECT+%27Current+Time%27,+toString(now())+UNION+ALL+SELECT+%27Total+Rows%27,+toString(count())+FROM+events_local+FORMAT+Pretty'
```

### Data Distribution

**Check data distribution across disks:**
```bash
curl -s -u default:clickhouse 'http://localhost:8123/?query=SELECT+disk_name,+count()+as+parts,+sum(rows)+as+rows,+formatReadableSize(sum(bytes_on_disk))+as+size+FROM+system.parts+WHERE+table=%27events_local%27+AND+active+GROUP+BY+disk_name+ORDER+BY+disk_name+FORMAT+Pretty'
```

**View detailed partition information:**
```bash
curl -s -u default:clickhouse 'http://localhost:8123/?query=SELECT+partition,+name,+disk_name,+rows,+formatReadableSize(bytes_on_disk)+as+size,+min_time,+max_time+FROM+system.parts+WHERE+table=%27events_local%27+AND+active+ORDER+BY+disk_name,+min_time+FORMAT+Pretty'
```

### TTL Validation

**Check data age and TTL eligibility:**
```bash
curl -s -u default:clickhouse 'http://localhost:8123/?query=SELECT+count()+as+total_rows,+countIf(timestamp+%2B+INTERVAL+1+HOUR+%3C+now())+as+eligible_for_s3,+min(timestamp)+as+oldest_data,+max(timestamp)+as+newest_data,+now()+as+current_time+FROM+events_local+FORMAT+Pretty'
```

**View data age distribution:**
```bash
curl -s -u default:clickhouse 'http://localhost:8123/?query=SELECT+date_diff(%27hour%27,+timestamp,+now())+as+age_hours,+count()+as+row_count+FROM+events_local+GROUP+BY+age_hours+ORDER+BY+age_hours+FORMAT+Pretty'
```

### Query Performance

**Query data from all storage tiers:**
```bash
curl -s -u default:clickhouse 'http://localhost:8123/?query=SELECT+event_type,+count()+as+count,+round(avg(value),+2)+as+avg_value+FROM+events_local+GROUP+BY+event_type+ORDER+BY+count+DESC+FORMAT+Pretty'
```

**Check specific time ranges:**
```bash
curl -s -u default:clickhouse 'http://localhost:8123/?query=SELECT+toStartOfHour(timestamp)+as+hour,+count()+as+events,+uniq(user_id)+as+unique_users+FROM+events_local+GROUP+BY+hour+ORDER+BY+hour+FORMAT+Pretty'
```

### Storage Analysis

**View storage policy configuration:**
```bash
curl -s -u default:clickhouse 'http://localhost:8123/?query=SELECT+policy_name,+volume_name,+volume_priority,+disks+FROM+system.storage_policies+WHERE+policy_name=%27hot_cold_policy%27+FORMAT+Pretty'
```

**Check disk space usage:**
```bash
curl -s -u default:clickhouse 'http://localhost:8123/?query=SELECT+name+as+disk,+path,+formatReadableSize(free_space)+as+free,+formatReadableSize(total_space)+as+total+FROM+system.disks+FORMAT+Pretty'
```

### MinIO Validation

**Access MinIO Console:**
Open http://localhost:9001 in your browser
- Username: `minioadmin`
- Password: `minioadmin`

Navigate to `clickhouse-bucket` to see the stored data files.

## Configuration Details

### Config Files

- **`config/config.xml`**: Core ClickHouse server configuration (ZooKeeper, connections, query limits)
- **`config/storage_policy.xml`**: Defines the `hot_cold_policy` with hot (local) and cold (S3) volumes
- **`config/timezone.xml`**: Configures ClickHouse to use Asia/Kolkata timezone (IST)
- **`config/macros.xml`**: Defines macros for ReplicatedMergeTree (`{shard}`, `{replica}`)
- **`config/network.xml`**: Network access configuration (allows connections from any IP)
- **`config/keeper_config.xml`**: ClickHouse Keeper configuration for coordination
- **`docker-compose.yml`**: Orchestrates all services with timezone synchronization

### Storage Policy

The `hot_cold_policy` uses a two-tier approach:
- **Hot volume** (default disk): Local storage for recent data
- **Cold volume** (s3 disk): MinIO S3-compatible storage for older data
- **TTL Rule**: Data older than 1 hour automatically moves from hot to cold
- **Move Factor**: 0.1 (move data when 90% of volume is full)

## Troubleshooting

### Data Not Moving to S3

**Issue:** Data stays on default disk even after TTL period.

**Solutions:**
1. Verify timezone is correct (IST, not UTC):
   ```bash
   curl -s -u default:clickhouse 'http://localhost:8123/?query=SELECT+timezone(),+now()+FORMAT+Pretty'
   ```

2. Check if data is eligible for move:
   ```bash
   curl -s -u default:clickhouse 'http://localhost:8123/?query=SELECT+countIf(timestamp+%2B+INTERVAL+1+HOUR+%3C+now())+as+eligible+FROM+events_local+FORMAT+Pretty'
   ```

3. Force TTL evaluation:
   ```bash
   echo "OPTIMIZE TABLE events_local FINAL" | curl -u default:clickhouse -X POST 'http://localhost:8123/' --data-binary @-
   ```

### Connection Refused

**Issue:** Cannot connect to ClickHouse.

**Solutions:**
1. Check if containers are running:
   ```bash
   docker-compose ps
   ```

2. Check ClickHouse logs:
   ```bash
   docker logs clickhouse-server
   ```

3. Restart services:
   ```bash
   docker-compose down
   docker-compose up -d
   ```

### Authentication Failed

**Issue:** Password incorrect error.

**Solution:** Always include `-u default:clickhouse` in curl commands:
```bash
curl -u default:clickhouse 'http://localhost:8123/?query=SELECT+1'
```

### MinIO Access Issues

**Issue:** Cannot access MinIO console or bucket.

**Solutions:**
1. Verify MinIO is running:
   ```bash
   docker logs minio
   ```

2. Check if bucket exists:
   ```bash
   docker exec minio mc ls local/
   ```

3. Access MinIO console at http://localhost:9001 (username: `minioadmin`, password: `minioadmin`)

## Clean Up

To completely remove all data and containers:

```bash
docker-compose down -v
```

This removes containers, networks, and volumes (including all stored data).
