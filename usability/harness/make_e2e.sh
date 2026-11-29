#!/bin/bash
# Build one end-to-end sandbox for s7-air: the participant writes the pipeline
# and its scripts, and runs them with spit-bash, from the user documentation
# alone. Every spit and spit-bash call is logged.
#
# usage: make_e2e.sh <plain|review|commands> <tag>   e.g. make_e2e.sh review b
#
#   plain     build and run the analysis
#   review    the same, with three human reviews that gate it
#   commands  twelve events over the analysis's life that call for every
#             command of both tools, including Slurm through the runner's
#             fake Slurm
#
# SPIT_TRIALS    where sandboxes go (default /tmp/spit-trials)
# SPIT_PRIVATE   where the real binaries, spit-bash's environment, the fake
#                Slurm and the call logs go, outside every sandbox
#                (default /tmp/spit-trials-private)
# SPIT_BIN       the binary to test (default target/release/spit in this repo)
set -e
HARNESS=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HARNESS/../.." && pwd)
TRIALS=${SPIT_TRIALS:-/tmp/spit-trials}
PRIVATE=${SPIT_PRIVATE:-/tmp/spit-trials-private}
BIN=${SPIT_BIN:-$REPO/target/release/spit}

variant=$1; tag=$2
case "$variant" in
  plain) brief=brief.md ;;
  review) brief=brief-review.md ;;
  commands) brief=brief-commands.md ;;
  *) echo "usage: make_e2e.sh <plain|review|commands> <tag>" >&2; exit 2 ;;
esac
[ -n "$tag" ] || { echo "usage: make_e2e.sh <plain|review|commands> <tag>" >&2; exit 2; }
[ -x "$BIN" ] || { echo "no binary at $BIN; run cargo build --release" >&2; exit 2; }
R=$TRIALS/air-$tag
L=$PRIVATE/logs/air-$tag
[ ! -e "$R" ] && [ ! -e "$L" ] || { echo "$R or $L exists; choose another tag" >&2; exit 2; }

SCENARIOS=$(mktemp -d)
trap 'rm -rf "$SCENARIOS"' EXIT
python3 "$HARNESS/archive.py" unpack "$HARNESS/scenarios.zip" "$SCENARIOS"
S=$SCENARIOS/scenarios/s7-air

mkdir -p "$R/bin" "$L/spit" "$L/spit-bash" "$PRIVATE/slurm"
cp "$BIN" "$PRIVATE/spit-real"
if [ ! -x "$PRIVATE/venv/bin/spit-bash" ]; then
  uv venv -q "$PRIVATE/venv"
  VIRTUAL_ENV="$PRIVATE/venv" uv pip install -q "$REPO/runner"
fi
find "$REPO/runner/tests/fakeslurm" -maxdepth 1 -type f -exec cp {} "$PRIVATE/slurm/" \;

python3 "$S/make_data.py" "$R" "$variant"
python3 "$HARNESS/build_guide.py" "$R/GUIDE.md"
mkdir -p "$R/docs"
cp -r "$REPO/docs/guide" "$R/docs/"
cp "$REPO/docs/cli.md" "$REPO/docs/spitdag.md" "$R/docs/"
cp "$REPO/runner/README.md" "$R/SPIT-BASH.md"
cp "$S/REPORT.md" "$R/"
cat "$S/$brief" "$S/common.md" | sed "s#__SANDBOX__#$R#g" > "$R/TASK.md"

sed -e "s#__REAL__#$PRIVATE/spit-real#" -e "s#__LOG__#$L/spit#" -e "s#__SANDBOX__#$R#" \
  "$HARNESS/shim.sh" > "$R/bin/spit"
# spit-bash finds the real spit, and the fake Slurm's commands, on its own PATH only.
sed -e "s#__REAL__#$PRIVATE/venv/bin/spit-bash#" -e "s#__LOG__#$L/spit-bash#" -e "s#__SANDBOX__#$R#" \
  -e "2i export SPIT=$PRIVATE/spit-real PATH=$PRIVATE/slurm:$PRIVATE/venv/bin:\$PATH FAKE_SLURM_DIR=$PRIVATE/fakeslurm-$tag" \
  "$HARNESS/shim.sh" > "$R/bin/spit-bash"
chmod +x "$R/bin/"*
echo "$R"
