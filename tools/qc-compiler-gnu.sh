#!/usr/bin/env bash
set -o errexit

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &> /dev/null && pwd)
QUAKEC_ROOT=$(dirname "${SCRIPT_DIR}")
FTEQCC="fteqcc-cli-lin"

# Switch to macOS fteqcc binary if on that platform.
if [[ "${OSTYPE}" == "darwin"* ]]; then
	FTEQCC="fteqcc-cli-mac"
fi

# Arguments
while true; do
    case "$1" in
        -t | --test-mode ) TEST_FLAG="-DQUAKEC_TEST"; shift 1 ;;
        --bot-soak ) TEST_FLAG="-DQUAKEC_BOT_SOAK"; shift 1 ;;
        * ) break ;;
    esac
done

function setup()
{
	cd "${QUAKEC_ROOT}"

	generate_asset_hashtable;

	if [[ "${TEST_FLAG}" == *-DQUAKEC_TEST* ]]; then
		generate_test_list;
	fi

	mkdir -p build/{fte,standard}
}

function generate_asset_hashtable()
{
	echo "[INFO]: Generating Hash Table"
	local command="python3 bin/qc_hash_generator.py -i tools/asset_conversion_table.csv -o source/server/hash_table.qc"
	echo "[${command}]"
	$command
	echo "---------------"
}

function generate_test_list()
{
	echo "[INFO]: Running in Unit Test mode, generating unit test list.."

	local unit_tests
	unit_tests=$(grep -rh --include='*.qc' --exclude='test_module.qc' '^void() Test_' source/server/tests/)

	{
		awk '{print "#append unit_test_funcs FUNC(" $2 ")"}' <<< "$unit_tests"
		cat <<'EOF'
#define FUNC(name) {name, #name},
var struct { void() test_func; string test_name; } qc_unit_tests[] = {
unit_test_funcs
};
#undef FUNC
EOF
	} > source/server/tests/test_list.qc
	echo "---------------"
}

function compile_progs()
{
	local src_file="$1"
	local name="$2"
	shift 2
	local command=("bin/${FTEQCC}" "$@" -srcfile "progs/${src_file}.src")

	echo "[INFO]: Compiling using [${src_file}] (${name}).."
	echo "[${command[*]}]"
	if ! "${command[@]}" > "${QUAKEC_LOG}" 2>&1; then
		cat "${QUAKEC_LOG}"
		echo "[ERROR]: FAILED to build!"
		return 1
	fi
	if sed 's/^.\{16\}//' "${QUAKEC_LOG}" | grep -E "warning|error|defined|not|unknown|branches"; then
		echo "[ERROR]: FAILED to build!"
		return 1
	fi

	echo "---------------"
}

function main()
{
	QUAKEC_LOG=$(mktemp)
	trap 'rm -f "${QUAKEC_LOG}"' EXIT
	setup
	compile_progs "ssqc" "Vril SSQC" -O3 -Ono-compound_jumps ${TEST_FLAG:+"${TEST_FLAG}"} -Wall
}

main
