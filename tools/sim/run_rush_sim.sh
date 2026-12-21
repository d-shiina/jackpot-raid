#!/bin/sh
# RUSH のシミュレーションを章ごとに並列で回し、docs/reports/RUSH_SIM_REPORT.md にまとめる。
# 使い方: GODOT=/path/to/Godot sh tools/sim/run_rush_sim.sh [試行回数]
set -e
N=${1:-100000}
OUT=$(mktemp -d)
for s in 0,1 2 3 4 5; do
  "$GODOT" --headless --path . -s tools/sim/rush_sim.gd -- "$N" "$OUT/part_$s.md" "$s" > /dev/null 2>&1 &
done
wait
cat "$OUT/part_0,1.md" "$OUT/part_2.md" "$OUT/part_3.md" "$OUT/part_4.md" "$OUT/part_5.md" > docs/reports/RUSH_SIM_REPORT.md
echo "docs/reports/RUSH_SIM_REPORT.md"
