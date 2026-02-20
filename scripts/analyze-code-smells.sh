#!/usr/bin/env bash
# ──────────────────────────────────────────────────────────────
# Refactoring Agent — Code Smell Analyzer
# Runs all language linters and produces a unified report.
# Usage: bash scripts/analyze-code-smells.sh [--json] [--language java|typescript|python]
# ──────────────────────────────────────────────────────────────
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
REPORT_DIR="$PROJECT_ROOT/reports"
JSON_OUTPUT=false
TARGET_LANG="all"
EXIT_CODE=0

while [[ $# -gt 0 ]]; do
  case $1 in
    --json) JSON_OUTPUT=true; shift ;;
    --language) TARGET_LANG="$2"; shift 2 ;;
    *) echo "Unknown option: $1"; exit 1 ;;
  esac
done

mkdir -p "$REPORT_DIR"

log() { echo "[$(date '+%H:%M:%S')] $*"; }

# ── TypeScript / JavaScript ──────────────────────────────
analyze_typescript() {
  log "Analyzing TypeScript/JavaScript..."
  local report_file="$REPORT_DIR/eslint-report.txt"

  if ! command -v npx &>/dev/null; then
    log "SKIP: npx not found. Install Node.js to analyze TypeScript."
    return 0
  fi

  local ts_files
  ts_files=$(find "$PROJECT_ROOT/src" -type f \( -name "*.ts" -o -name "*.tsx" -o -name "*.js" -o -name "*.jsx" \) 2>/dev/null | head -500)

  if [ -z "$ts_files" ]; then
    log "No TypeScript/JavaScript files found in src/."
    return 0
  fi

  npx eslint --config "$PROJECT_ROOT/config/.eslintrc.json" \
    --format stylish \
    $ts_files > "$report_file" 2>&1 || true

  local error_count
  error_count=$(grep -c "error" "$report_file" 2>/dev/null || echo "0")
  local warning_count
  warning_count=$(grep -c "warning" "$report_file" 2>/dev/null || echo "0")

  log "TypeScript: $error_count errors, $warning_count warnings"
  if [ "$error_count" -gt 0 ]; then EXIT_CODE=1; fi

  # Dead code detection
  log "Detecting dead TypeScript exports..."
  npx ts-prune --project "$PROJECT_ROOT/tsconfig.json" 2>/dev/null \
    > "$REPORT_DIR/ts-dead-code.txt" || true
  local dead_exports
  dead_exports=$(wc -l < "$REPORT_DIR/ts-dead-code.txt" 2>/dev/null || echo "0")
  log "Potentially unused exports: $dead_exports"
}

# ── Python ────────────────────────────────────────────────
analyze_python() {
  log "Analyzing Python..."

  if ! command -v ruff &>/dev/null; then
    log "SKIP: ruff not found. Install with: pip install ruff"
    return 0
  fi

  local py_files
  py_files=$(find "$PROJECT_ROOT" -type f -name "*.py" -not -path "*/venv/*" -not -path "*/.venv/*" -not -path "*/__pycache__/*" 2>/dev/null | head -500)

  if [ -z "$py_files" ]; then
    log "No Python files found."
    return 0
  fi

  ruff check --config "$PROJECT_ROOT/config/ruff.toml" \
    --output-format text \
    "$PROJECT_ROOT" > "$REPORT_DIR/ruff-report.txt" 2>&1 || true

  local issue_count
  issue_count=$(wc -l < "$REPORT_DIR/ruff-report.txt" 2>/dev/null || echo "0")
  log "Python: $issue_count issues found"
  if [ "$issue_count" -gt 10 ]; then EXIT_CODE=1; fi

  # Dead code detection
  if command -v vulture &>/dev/null; then
    log "Detecting dead Python code..."
    vulture "$PROJECT_ROOT" --min-confidence 80 \
      --exclude "venv,.venv,__pycache__,node_modules" \
      > "$REPORT_DIR/python-dead-code.txt" 2>&1 || true
    local dead_count
    dead_count=$(wc -l < "$REPORT_DIR/python-dead-code.txt" 2>/dev/null || echo "0")
    log "Potentially dead Python code: $dead_count items"
  fi
}

# ── Java ──────────────────────────────────────────────────
analyze_java() {
  log "Analyzing Java..."

  local java_files
  java_files=$(find "$PROJECT_ROOT/src" -type f -name "*.java" 2>/dev/null | head -500)

  if [ -z "$java_files" ]; then
    log "No Java files found in src/."
    return 0
  fi

  if command -v java &>/dev/null && [ -f "$PROJECT_ROOT/lib/checkstyle.jar" ]; then
    java -jar "$PROJECT_ROOT/lib/checkstyle.jar" \
      -c "$PROJECT_ROOT/config/checkstyle.xml" \
      "$PROJECT_ROOT/src/" > "$REPORT_DIR/checkstyle-report.txt" 2>&1 || true

    local violation_count
    violation_count=$(grep -c "\[WARN\]" "$REPORT_DIR/checkstyle-report.txt" 2>/dev/null || echo "0")
    log "Java: $violation_count checkstyle warnings"
  else
    log "SKIP: Checkstyle JAR not found at lib/checkstyle.jar."
    log "  Download: https://github.com/checkstyle/checkstyle/releases"
  fi
}

# ── Run analyses ─────────────────────────────────────────
log "=========================================="
log "Refactoring Agent — Code Smell Analysis"
log "=========================================="
log "Project root: $PROJECT_ROOT"
log "Target: $TARGET_LANG"
log ""

case "$TARGET_LANG" in
  all)
    analyze_typescript
    analyze_python
    analyze_java
    ;;
  typescript) analyze_typescript ;;
  python)     analyze_python ;;
  java)       analyze_java ;;
  *)          log "Unknown language: $TARGET_LANG"; exit 1 ;;
esac

log ""
log "=========================================="
log "Reports saved to: $REPORT_DIR/"
log "=========================================="
ls -la "$REPORT_DIR/" 2>/dev/null

exit $EXIT_CODE
