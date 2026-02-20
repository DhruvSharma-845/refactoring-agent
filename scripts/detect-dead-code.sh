#!/usr/bin/env bash
# ──────────────────────────────────────────────────────────────
# Refactoring Agent — Dead Code Detector
# Identifies unused exports, functions, variables, and imports
# across all supported languages.
# Usage: bash scripts/detect-dead-code.sh [--language java|typescript|python]
# ──────────────────────────────────────────────────────────────
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
REPORT_DIR="$PROJECT_ROOT/reports"
TARGET_LANG="all"
TOTAL_DEAD=0

while [[ $# -gt 0 ]]; do
  case $1 in
    --language) TARGET_LANG="$2"; shift 2 ;;
    *) echo "Unknown option: $1"; exit 1 ;;
  esac
done

mkdir -p "$REPORT_DIR"

log() { echo "[dead-code] $*"; }
separator() { echo "────────────────────────────────────────"; }

# ── TypeScript Dead Code ─────────────────────────────────
detect_ts_dead_code() {
  separator
  log "TypeScript / JavaScript"
  separator

  if ! command -v npx &>/dev/null; then
    log "SKIP: npx not available"
    return
  fi

  # Unused exports via ts-prune
  if [ -f "$PROJECT_ROOT/tsconfig.json" ]; then
    log "Scanning for unused exports (ts-prune)..."
    npx ts-prune --project "$PROJECT_ROOT/tsconfig.json" 2>/dev/null \
      | grep -v "(used in module)" \
      > "$REPORT_DIR/ts-unused-exports.txt" || true

    local count
    count=$(wc -l < "$REPORT_DIR/ts-unused-exports.txt" | tr -d ' ')
    log "  Unused exports: $count"
    TOTAL_DEAD=$((TOTAL_DEAD + count))

    if [ "$count" -gt 0 ]; then
      log "  Top 10:"
      head -10 "$REPORT_DIR/ts-unused-exports.txt" | sed 's/^/    /'
    fi
  else
    log "SKIP: No tsconfig.json found"
  fi

  # Unused dependencies via depcheck
  log "Scanning for unused npm dependencies..."
  npx depcheck "$PROJECT_ROOT" --json 2>/dev/null \
    > "$REPORT_DIR/ts-unused-deps.json" || true

  local unused_deps
  unused_deps=$(python3 -c "
import json, sys
try:
    data = json.load(open('$REPORT_DIR/ts-unused-deps.json'))
    deps = data.get('dependencies', [])
    print(len(deps))
    for d in deps[:10]:
        print(f'    {d}')
except:
    print('0')
" 2>/dev/null || echo "0")
  log "  Unused dependencies: $(echo "$unused_deps" | head -1)"
  echo "$unused_deps" | tail -n +2
}

# ── Python Dead Code ─────────────────────────────────────
detect_python_dead_code() {
  separator
  log "Python"
  separator

  if ! command -v vulture &>/dev/null; then
    log "SKIP: vulture not installed. Install with: pip install vulture"
    return
  fi

  local py_files
  py_files=$(find "$PROJECT_ROOT" -type f -name "*.py" \
    -not -path "*/venv/*" -not -path "*/.venv/*" \
    -not -path "*/__pycache__/*" -not -path "*/node_modules/*" 2>/dev/null)

  if [ -z "$py_files" ]; then
    log "No Python files found"
    return
  fi

  log "Scanning with vulture (confidence >= 80%)..."
  vulture "$PROJECT_ROOT" \
    --min-confidence 80 \
    --exclude "venv,.venv,__pycache__,node_modules,.git" \
    > "$REPORT_DIR/python-dead-code.txt" 2>&1 || true

  local count
  count=$(wc -l < "$REPORT_DIR/python-dead-code.txt" | tr -d ' ')
  TOTAL_DEAD=$((TOTAL_DEAD + count))
  log "  Dead code candidates: $count"

  if [ "$count" -gt 0 ]; then
    log "  Breakdown:"
    grep -o "unused [a-z]*" "$REPORT_DIR/python-dead-code.txt" \
      | sort | uniq -c | sort -rn | sed 's/^/    /'
    echo ""
    log "  Top 10:"
    head -10 "$REPORT_DIR/python-dead-code.txt" | sed 's/^/    /'
  fi
}

# ── Java Dead Code ───────────────────────────────────────
detect_java_dead_code() {
  separator
  log "Java"
  separator

  local java_files
  java_files=$(find "$PROJECT_ROOT/src" -type f -name "*.java" 2>/dev/null)

  if [ -z "$java_files" ]; then
    log "No Java files found in src/"
    return
  fi

  # Heuristic: find unused imports and private methods never called
  log "Scanning for unused imports..."
  local unused_imports=0
  while IFS= read -r file; do
    local imports
    imports=$(grep "^import " "$file" 2>/dev/null || true)
    while IFS= read -r imp; do
      local class_name
      class_name=$(echo "$imp" | sed 's/import .*\.\([A-Za-z]*\);/\1/')
      if ! grep -q "$class_name" <(grep -v "^import" "$file") 2>/dev/null; then
        echo "$file: $imp" >> "$REPORT_DIR/java-unused-imports.txt"
        unused_imports=$((unused_imports + 1))
      fi
    done <<< "$imports"
  done <<< "$java_files"

  TOTAL_DEAD=$((TOTAL_DEAD + unused_imports))
  log "  Unused imports: $unused_imports"
  log "  (For deeper analysis, configure SpotBugs or IntelliJ inspections)"
}

# ── Run ──────────────────────────────────────────────────
echo ""
log "=========================================="
log " Dead Code Detection Report"
log "=========================================="
echo ""

case "$TARGET_LANG" in
  all)
    detect_ts_dead_code
    echo ""
    detect_python_dead_code
    echo ""
    detect_java_dead_code
    ;;
  typescript) detect_ts_dead_code ;;
  python)     detect_python_dead_code ;;
  java)       detect_java_dead_code ;;
  *)          log "Unknown language: $TARGET_LANG"; exit 1 ;;
esac

echo ""
separator
log "TOTAL dead code candidates: $TOTAL_DEAD"
log "Reports saved to: $REPORT_DIR/"
separator
