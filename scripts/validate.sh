#!/usr/bin/env bash
# Full offline validation of the landing zone. No AWS account or credentials needed.
# Every tool runs in a pinned container, so local runs and CI behave identically.
# Writes evidence to ./evidence/.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
OUT="$ROOT/evidence"
mkdir -p "$OUT"

TF_IMAGE="hashicorp/terraform:1.17.3"
TFLINT_IMAGE="ghcr.io/terraform-linters/tflint:v0.66.0"
CHECKOV_IMAGE="bridgecrew/checkov:3.4.14"
CONFTEST_IMAGE="openpolicyagent/conftest:v0.71.1"

tf() { docker run --rm -v "$ROOT:/w" -w "/w/$1" "$TF_IMAGE" "${@:2}"; }
strip() { sed -r 's/\x1B\[[0-9;]*[mK]//g'; }

echo "== 1/6 terraform fmt"
docker run --rm -v "$ROOT:/w" -w /w "$TF_IMAGE" fmt -check -recursive -diff

echo "== 2/6 terraform validate (all roots + modules)"
: > "$OUT/terraform-validate.txt"
for d in bootstrap environments/* modules/*; do
  tf "$d" init -backend=false -input=false -no-color >/dev/null
  printf '%-32s %s\n' "$d" "$(tf "$d" validate -no-color | head -1)" | tee -a "$OUT/terraform-validate.txt"
done

echo "== 3/6 terraform test (mocked AWS provider)"
: > "$OUT/terraform-test.txt"
for d in modules/* environments/organization; do
  echo "### $d" >> "$OUT/terraform-test.txt"
  tf "$d" test -no-color | tee -a "$OUT/terraform-test.txt"
done
tf environments/organization test -verbose -no-color -filter=tests/landing_zone.tftest.hcl \
  | strip > "$OUT/landing-zone-mock-apply.txt"

echo "== 4/6 tflint (terraform + aws rulesets)"
docker run --rm -v "$ROOT:/data" -w /data -e TFLINT_PLUGIN_DIR=/data/.tflint.d "$TFLINT_IMAGE" --init >/dev/null
docker run --rm -v "$ROOT:/data" -w /data -e TFLINT_PLUGIN_DIR=/data/.tflint.d "$TFLINT_IMAGE" \
  --recursive --config /data/.tflint.hcl --format compact | tee "$OUT/tflint.txt"
[ -s "$OUT/tflint.txt" ] || echo "tflint: 0 issues (terraform recommended preset + aws ruleset)" | tee "$OUT/tflint.txt"

echo "== 5/6 checkov (IaC misconfiguration scan)"
docker run --rm -v "$ROOT:/src" -w /src "$CHECKOV_IMAGE" -d . --framework terraform --quiet \
  --skip-path .tflint.d -o cli -o sarif --output-file-path console,evidence/checkov.sarif \
  | strip | tee "$OUT/checkov.txt" | grep -E "Passed checks|FAILED" || true
grep -q "Failed checks: 0" "$OUT/checkov.txt"

echo "== 6/6 conftest (policy-as-code on SCPs)"
docker run --rm -v "$ROOT:/project" -w /project "$CONFTEST_IMAGE" verify -p policy-tests --no-color | tee "$OUT/conftest.txt"
docker run --rm -v "$ROOT:/project" -w /project "$CONFTEST_IMAGE" test policies/scp -p policy-tests --no-color | tee -a "$OUT/conftest.txt"

echo "All checks passed. Evidence written to $OUT"
