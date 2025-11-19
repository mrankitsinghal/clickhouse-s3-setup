#!/bin/bash

echo "Verifying Hybrid Storage Query..."

# 1. Check distribution of parts
echo "Checking part distribution:"
curl -s -u default:clickhouse 'http://localhost:8123/?query=SELECT+disk_name,count(),min(min_time),max(max_time)+FROM+system.parts+WHERE+table=%27events_local%27+AND+active=1+GROUP+BY+disk_name+FORMAT+PrettyCompact'

# 2. Run a query that spans both hot and cold data
# We know hot data is < 1 hour old, cold is > 1 hour old.
# Let's query the count of all events.
echo -e "\nQuerying all data (Hybrid Select):"
curl -s -u default:clickhouse 'http://localhost:8123/?query=SELECT+count()+FROM+events_local'

# 3. Verify we can read specific columns from both
echo -e "\nSample data from both disks (via time range):"
# Get one row from > 1 hour ago (Cold)
echo "Cold Data Sample:"
curl -s -u default:clickhouse 'http://localhost:8123/?query=SELECT+*+FROM+events_local+WHERE+timestamp+<+now()-3600+LIMIT+1+FORMAT+CSV'

# Get one row from < 1 hour ago (Hot)
echo "Hot Data Sample:"
curl -s -u default:clickhouse 'http://localhost:8123/?query=SELECT+*+FROM+events_local+WHERE+timestamp+>+now()-3600+LIMIT+1+FORMAT+CSV'

echo -e "\nDone."
