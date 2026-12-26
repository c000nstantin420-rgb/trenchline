#!/usr/bin/env bash
# Run every headless Trenchline test suite and fail on any regression.
set -uo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-$HOME/godot/Godot_v4.7.2-stable_linux.arm64}"
FAIL=0
run_suite() {
	local script="$1"
	local out
	out=$(timeout 600 "$GODOT" --headless --path . --script "tests/$script" 2>&1)
	echo "--- $script"
	echo "$out" | grep -E "RESULT|FAIL|SCRIPT ERROR" | tail -30
	if echo "$out" | grep -qE "SCRIPT ERROR|FAIL |[1-9][0-9]* failed|[1-9][0-9]* unresolved"; then
		FAIL=1
	fi
}
run_suite selftest.gd
run_suite test_mapdefs.gd
run_suite test_bus.gd
run_suite test_tech.gd
run_suite test_terrain.gd
run_suite test_comms.gd
run_suite test_intel.gd
run_suite test_links.gd
run_suite test_people.gd
run_suite test_logistics.gd
run_suite test_civilians.gd
run_suite test_agents.gd
run_suite test_infra_prisoners.gd
run_suite test_air.gd
run_suite test_combat2.gd
run_suite test_ui_close.gd
run_suite test_ui_layout.gd
run_suite test_squad_ai.gd
run_suite test_giant.gd
run_suite test_save.gd
run_suite soak_big.gd
run_suite mapcheck.gd
run_suite mapcheck_giant.gd
run_suite duel_matrix.gd
if [ "$FAIL" -eq 0 ]; then echo "ALL SUITES OK"; else echo "SUITE FAILURES"; fi
exit "$FAIL"
