#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
BINARY="$(mktemp -t tagwerk-habit-stats)"
trap 'rm -f "$BINARY"' EXIT
swiftc "$ROOT/Tagwerk/Models/Dates.swift" "$ROOT/Tagwerk/Models/HabitStats.swift" "$ROOT/Tests/HabitStatsRegression.swift" -o "$BINARY"
"$BINARY"
