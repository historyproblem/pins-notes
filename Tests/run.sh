#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build/ModuleCache
model=(Pins/Planner.swift Pins/TaskDetails.swift Pins/Schedule.swift Pins/CalendarModel.swift Pins/Organization.swift Pins/TimeModel.swift)
for suite in Planner Board Schedule Calendar Organization Time Layout; do
  inputs=("${model[@]}")
  case "$suite" in
    Board|Organization) inputs+=(Pins/Board.swift) ;;
    Schedule) inputs+=(Pins/LocalReminders.swift) ;;
    Layout) inputs=(Pins/DesktopLayout.swift) ;;
  esac
  swiftc -module-cache-path .build/ModuleCache "${inputs[@]}" "Tests/${suite}Checks.swift" -o ".build/${suite}Checks"
  ".build/${suite}Checks"
done
