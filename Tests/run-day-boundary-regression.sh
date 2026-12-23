#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
BINARY="$(mktemp -t tagwerk-day-boundary)"
trap 'rm -f "$BINARY"' EXIT
swiftc "$ROOT/Tagwerk/Models/Dates.swift" "$ROOT/Tests/DayBoundaryRegression.swift" -o "$BINARY"
"$BINARY"
