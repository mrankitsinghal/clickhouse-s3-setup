CREATE TABLE IF NOT EXISTS events_local ON CLUSTER default
(
    timestamp DateTime,
    user_id UInt64,
    event_type String,
    value Float64
)
ENGINE = ReplicatedMergeTree('/clickhouse/tables/{shard}/events_local', '{replica}')
PARTITION BY toYYYYMMDD(timestamp)
ORDER BY (timestamp, user_id)
TTL timestamp + INTERVAL 1 HOUR TO DISK 's3'
SETTINGS storage_policy = 'hot_cold_policy';
