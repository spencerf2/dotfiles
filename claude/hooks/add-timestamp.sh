#!/bin/bash

read -r INPUT

# The local time zone comes from ~/.claude/location, an IANA zone edited by
# hand (see claude/location.example), not from the system clock. An unset or
# invalid zone prints UNKNOWN: a wrong local time is worse than a missing one.
LOCATION_FILE="$HOME/.claude/location"
ZONE=""
[ -f "$LOCATION_FILE" ] && ZONE=$(tr -d '[:space:]' < "$LOCATION_FILE")

if [ -z "$ZONE" ]; then
	echo "Spencer's local time: UNKNOWN (~/.claude/location is unset - ask him where he is, don't infer it)"
elif [ ! -e "/usr/share/zoneinfo/$ZONE" ]; then
	# An unrecognized TZ makes date silently print UTC, so reject it up front.
	echo "Spencer's local time: UNKNOWN (~/.claude/location holds invalid zone '$ZONE')"
else
	echo "Spencer's local time ($ZONE): $(TZ="$ZONE" date '+%A, %B %d, %Y at %I:%M:%S %p %Z')"
fi

echo "Work/collab time (ET): $(TZ=America/New_York date '+%A, %B %d, %Y at %I:%M:%S %p %Z')"

exit 0
