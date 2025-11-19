#!/bin/bash

FILENAME="events.csv"
ROWS=10000

echo "Generating $ROWS rows into $FILENAME..."

# Clear file
> "$FILENAME"

# Start time: 2 hours ago (in seconds)
NOW=$(date +%s)
START_TIME=$((NOW - 7200))

for ((i=0; i<ROWS; i++)); do
    # Random time between START_TIME and NOW
    OFFSET=$((RANDOM % 7200))
    EVENT_TIME=$((START_TIME + OFFSET))
    
    # Format timestamp: YYYY-MM-DD HH:MM:SS
    TIMESTAMP=$(date -r "$EVENT_TIME" "+%Y-%m-%d %H:%M:%S")
    
    USER_ID=$((1 + RANDOM % 1000))
    
    TYPES=("click" "view" "purchase")
    EVENT_TYPE=${TYPES[$((RANDOM % 3))]}
    
    # Random float value between 10.00 and 100.00
    VALUE=$(awk -v min=10 -v max=100 'BEGIN{srand(); print min+rand()*(max-min)}')
    
    echo "$TIMESTAMP,$USER_ID,$EVENT_TYPE,$VALUE" >> "$FILENAME"
done

echo "Done."
