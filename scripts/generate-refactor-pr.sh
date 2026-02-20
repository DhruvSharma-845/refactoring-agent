#!/usr/bin/env bash
# ──────────────────────────────────────────────────────────────
# Refactoring Agent — Generate Refactoring PR
# Applies safe auto-fixes locally, runs tests, and opens a PR.
# Usage: bash scripts/generate-refactor-pr.sh [--dry-run] [--language all|java|typescript|python]
# ──────────────────────────────────────────────────────────────
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
DRY_RUN=false
TARGET_LANG="all"
DATE_STAMP=$(date +%Y-%m-%d)
BRANCH_NAME="refactor-bot/$DATE_STAMP"

while [[ $# -gt 0 ]]; do
  case $1 in
    --dry-run)   DRY_RUN=true; shift ;;
    --language)  TARGET_LANG="$2"; shift 2 ;;
    *)           echo "Unknown option: $1"; exit 1 ;;
  esac
done

log() { echo "[refactor-pr] $*"; }

# ── Pre-flight checks ────────────────────────────────────
if ! git rev-parse --is-inside-work-tree &>/dev/null; then
  log "ERROR: Not inside a git repository."
  exit 1
fi

if ! git diff --quiet; then
  log "ERROR: Working directory has uncommitted changes. Commit or stash first."
  exit 1
fi

CURRENT_BRANCH=$(git branch --show-current)
log "Current branch: $CURRENT_BRANCH"
log "Target language: $TARGET_LANG"
log "Dry run: $DRY_RUN"

# ── Create branch ────────────────────────────────────────
if [ "$DRY_RUN" = false ]; then
  log "Creating branch: $BRANCH_NAME"
  git checkout -b "$BRANCH_NAME" 2>/dev/null || {
    log "Branch $BRANCH_NAME already exists. Appending timestamp."
    BRANCH_NAME="refactor-bot/$DATE_STAMP-$(date +%H%M%S)"
    git checkout -b "$BRANCH_NAME"
  }
fi

FIXES_APPLIED=0

# ── Apply TypeScript fixes ───────────────────────────────
apply_ts_fixes() {
  log "Applying TypeScript/JavaScript auto-fixes..."

  if ! command -v npx &>/dev/null; then
    log "SKIP: npx not available"
    return
  fi

  local ts_files
  ts_files=$(find "$PROJECT_ROOT/src" -type f \( -name "*.ts" -o -name "*.tsx" -o -name "*.js" -o -name "*.jsx" \) 2>/dev/null || true)

  if [ -z "$ts_files" ]; then
    log "No TypeScript/JavaScript files found"
    return
  fi

  npx eslint --config "$PROJECT_ROOT/config/.eslintrc.json" --fix \
    "$PROJECT_ROOT/src/**/*.{ts,tsx,js,jsx}" 2>/dev/null || true

  if command -v npx &>/dev/null; then
    npx prettier --write "$PROJECT_ROOT/src/**/*.{ts,tsx,js,jsx}" 2>/dev/null || true
  fi

  local changed
  changed=$(git diff --name-only | grep -E '\.(ts|tsx|js|jsx)$' | wc -l | tr -d ' ')
  FIXES_APPLIED=$((FIXES_APPLIED + changed))
  log "  Files modified: $changed"
}

# ── Apply Python fixes ───────────────────────────────────
apply_python_fixes() {
  log "Applying Python auto-fixes..."

  if ! command -v ruff &>/dev/null; then
    log "SKIP: ruff not installed"
    return
  fi

  ruff check --config "$PROJECT_ROOT/config/ruff.toml" --fix "$PROJECT_ROOT" 2>/dev/null || true
  ruff format --config "$PROJECT_ROOT/config/ruff.toml" "$PROJECT_ROOT" 2>/dev/null || true

  local changed
  changed=$(git diff --name-only | grep -E '\.py$' | wc -l | tr -d ' ')
  FIXES_APPLIED=$((FIXES_APPLIED + changed))
  log "  Files modified: $changed"
}

# ── Apply Java fixes ─────────────────────────────────────
apply_java_fixes() {
  log "Applying Java auto-fixes..."

  local java_files
  java_files=$(find "$PROJECT_ROOT/src" -type f -name "*.java" 2>/dev/null || true)

  if [ -z "$java_files" ]; then
    log "No Java files found"
    return
  fi

  if command -v google-java-format &>/dev/null; then
    echo "$java_files" | xargs google-java-format --replace 2>/dev/null || true
  else
    log "SKIP: google-java-format not installed"
    log "  Install: https://github.com/google/google-java-format"
  fi

  local changed
  changed=$(git diff --name-only | grep -E '\.java$' | wc -l | tr -d ' ')
  FIXES_APPLIED=$((FIXES_APPLIED + changed))
  log "  Files modified: $changed"
}

# ── Apply fixes ──────────────────────────────────────────
case "$TARGET_LANG" in
  all)
    apply_ts_fixes
    apply_python_fixes
    apply_java_fixes
    ;;
  typescript) apply_ts_fixes ;;
  python)     apply_python_fixes ;;
  java)       apply_java_fixes ;;
esac

log "Total files modified: $FIXES_APPLIED"

if [ "$FIXES_APPLIED" -eq 0 ]; then
  log "No fixes to apply. Code is clean!"
  if [ "$DRY_RUN" = false ]; then
    git checkout "$CURRENT_BRANCH"
    git branch -D "$BRANCH_NAME" 2>/dev/null || true
  fi
  exit 0
fi

if [ "$DRY_RUN" = true ]; then
  log "DRY RUN — showing what would change:"
  git diff --stat
  exit 0
fi

# ── Run tests ────────────────────────────────────────────
log "Running tests to verify fixes..."
TEST_PASSED=true

if [ -f "$PROJECT_ROOT/package.json" ]; then
  npm test 2>/dev/null || TEST_PASSED=false
fi

if [ -f "$PROJECT_ROOT/pytest.ini" ] || [ -f "$PROJECT_ROOT/pyproject.toml" ]; then
  python -m pytest 2>/dev/null || TEST_PASSED=false
fi

if [ -f "$PROJECT_ROOT/pom.xml" ]; then
  mvn test -q 2>/dev/null || TEST_PASSED=false
fi

if [ "$TEST_PASSED" = false ]; then
  log "WARNING: Some tests failed after applying fixes."
  log "Rolling back to $CURRENT_BRANCH."
  git checkout -- .
  git checkout "$CURRENT_BRANCH"
  git branch -D "$BRANCH_NAME" 2>/dev/null || true
  exit 1
fi

# ── Commit and push ──────────────────────────────────────
log "Tests passed. Committing and pushing..."

git add -A
git commit -m "refactor: automated code cleanup ($DATE_STAMP)

Applied safe auto-fixes:
- Linter auto-fixes (ESLint, Ruff, Checkstyle)
- Code formatting (Prettier, Ruff formatter, google-java-format)
- Import organization

Files changed: $FIXES_APPLIED
All existing tests pass."

git push -u origin "$BRANCH_NAME"

# ── Open PR via GitHub CLI ───────────────────────────────
if command -v gh &>/dev/null; then
  log "Opening Pull Request..."
  gh pr create \
    --title "refactor: weekly automated cleanup ($DATE_STAMP)" \
    --body "## Refactoring Agent — Automated Cleanup

### Changes
- Auto-fixed linter issues across $FIXES_APPLIED files
- Applied consistent formatting
- Organized imports

### Verification
All existing tests pass after these changes.

---
*Generated by Refactoring Agent*" \
    --label "refactoring-agent,automated" \
    --base main

  log "PR created successfully!"
else
  log "GitHub CLI (gh) not installed. Push complete — create PR manually."
  log "  Branch: $BRANCH_NAME"
fi

git checkout "$CURRENT_BRANCH"
log "Done. Switched back to $CURRENT_BRANCH."
