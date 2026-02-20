# Intelligent Refactoring Agent

An automated code quality and refactoring system for polyglot teams (Java, TypeScript/Node.js, Python). It operates across three layers — from individual developer tooling in VS Code to team-wide CI pipelines that catch code smells, apply safe fixes, and manage dependency health.

## Architecture

```
Layer 1 (Individual)          Layer 2 (Team CI)              Layer 3 (Dependency Health)
┌──────────────────┐    ┌───────────────────────────┐    ┌──────────────────────────┐
│ VS Code Settings │    │ PR Quality Gate (GH Action)│    │ Dependabot (auto-update) │
│ Copilot Instruct.│    │ Weekly Refactor Bot        │    │ Security Audit (weekly)  │
│ Linter Configs   │    │ Analysis Scripts           │    │ License Compliance       │
│ Tasks & Snippets │    │ Auto-fix + PR creation     │    │ Staleness Reports        │
└──────────────────┘    └───────────────────────────┘    └──────────────────────────┘
```

## Quick Start

### 1. Copy into your repository

```bash
# From this project, copy the relevant files into your repo:
cp -r .github/ /path/to/your-repo/.github/
cp -r .vscode/ /path/to/your-repo/.vscode/
cp -r config/  /path/to/your-repo/config/
cp -r scripts/ /path/to/your-repo/scripts/
```

### 2. Install local tools

```bash
# TypeScript / JavaScript
npm install --save-dev eslint @typescript-eslint/parser @typescript-eslint/eslint-plugin prettier

# Python
pip install ruff vulture

# Java (download Checkstyle JAR)
mkdir -p lib
curl -Lo lib/checkstyle.jar https://github.com/checkstyle/checkstyle/releases/download/checkstyle-10.12.5/checkstyle-10.12.5-all.jar
```

### 3. Install VS Code extensions

Open VS Code in the repo and accept the recommended extensions prompt, or run:

```bash
code --install-extension github.copilot
code --install-extension github.copilot-chat
code --install-extension dbaeumer.vscode-eslint
code --install-extension charliermarsh.ruff
code --install-extension sonarsource.sonarlint-vscode
code --install-extension esbenp.prettier-vscode
```

### 4. Configure GitHub Actions secrets

| Secret | Required For | How to Get |
|--------|-------------|------------|
| `GITHUB_TOKEN` | All workflows | Automatically available |
| `SONAR_TOKEN` | SonarQube (future) | SonarCloud > My Account > Security |

### 5. Customize for your team

- **`.github/copilot-instructions.md`** — Edit the refactoring conventions to match your team's style guide
- **`.github/dependabot.yml`** — Replace `your-team-slug` with your GitHub team's slug
- **`config/sonar-project.properties`** — Uncomment and fill in when SonarQube is ready

---

## File Structure

```
.github/
├── copilot-instructions.md          # Copilot behavior for refactoring
├── dependabot.yml                   # Automated dependency updates
└── workflows/
    ├── pr-quality-gate.yml          # Runs on every PR (lint + complexity)
    ├── refactoring-bot.yml          # Weekly auto-fix bot
    └── dependency-health.yml        # Weekly dependency audit

.vscode/
├── settings.json                    # Editor + linter configuration
├── extensions.json                  # Recommended extensions
└── tasks.json                       # One-click analysis tasks

config/
├── .eslintrc.json                   # ESLint rules (TypeScript/JS)
├── ruff.toml                        # Ruff rules (Python)
├── checkstyle.xml                   # Checkstyle rules (Java)
└── sonar-project.properties         # SonarQube placeholder

scripts/
├── analyze-code-smells.sh           # Run full analysis locally
├── detect-dead-code.sh              # Find unused code
└── generate-refactor-pr.sh          # Apply fixes and open PR

templates/
└── pr-comment-template.md           # PR comment format
```

---

## Layer 1: VS Code (Individual Developer)

### What it does

- **Format on save** with language-specific formatters (Prettier, Ruff, google-java-format)
- **Auto-fix on save** — ESLint and Ruff automatically fix safe issues when you save
- **Copilot refactoring guidance** — When you ask Copilot to refactor, it follows your team's conventions
- **SonarLint** — Real-time code smell detection in the editor

### VS Code Tasks

Run via `Terminal > Run Task...` or `Cmd+Shift+P > Tasks: Run Task`:

| Task | What it does |
|------|-------------|
| `Lint: ESLint Fix All` | Auto-fix all ESLint issues in `src/` |
| `Lint: Ruff Fix All (Python)` | Auto-fix all Ruff issues |
| `Lint: Checkstyle (Java)` | Run Checkstyle analysis |
| `Refactor: Detect Dead Code (TypeScript)` | Find unused exports |
| `Refactor: Detect Dead Code (Python)` | Find unused code with vulture |
| `Refactor: Run Full Analysis` | Run complete code smell analysis |
| `Refactor: Format All Files` | Format TS/JS and Python in parallel |

---

## Layer 2: CI Pipeline (Team-wide)

### PR Quality Gate (`pr-quality-gate.yml`)

Triggers on every PR to `main` or `develop`. Runs in parallel:

1. **Language detection** — Only runs checks for languages present in the diff
2. **ESLint** (TS/JS) — Lints changed files, uploads JSON report
3. **Ruff** (Python) — Lints changed files, uploads report
4. **Checkstyle** (Java) — Posts review comments directly on the PR
5. **Complexity report** — Posts a summary comment with diff stats and flags large PRs

### Weekly Refactoring Bot (`refactoring-bot.yml`)

Runs every Monday at 6 AM UTC (or on-demand via `workflow_dispatch`):

1. **Analyze** — Runs all linters across the full codebase, detects dead code
2. **Auto-fix** — Applies safe auto-fixes (ESLint `--fix`, Ruff `--fix`, Prettier)
3. **Test** — Runs the full test suite to verify nothing broke
4. **PR** — Opens a PR with the fixes (only if tests pass)

Manual trigger options:
- **`dry_run`** — Report-only mode, creates a GitHub issue instead of a PR
- **`target_language`** — Focus on a specific language (java, typescript, python, or all)

### Local Scripts

```bash
# Full code smell analysis
bash scripts/analyze-code-smells.sh
bash scripts/analyze-code-smells.sh --language python

# Dead code detection
bash scripts/detect-dead-code.sh
bash scripts/detect-dead-code.sh --language typescript

# Generate a refactoring PR (runs fixes, tests, pushes, opens PR)
bash scripts/generate-refactor-pr.sh
bash scripts/generate-refactor-pr.sh --dry-run
bash scripts/generate-refactor-pr.sh --language python
```

---

## Layer 3: Dependency Health

### Dependabot (`dependabot.yml`)

- Checks npm, pip, Maven, and GitHub Actions for updates weekly (Tuesdays)
- Groups minor/patch updates to reduce PR noise
- Labels PRs with `dependencies` and `automated`

### Dependency Health Workflow (`dependency-health.yml`)

Runs every Tuesday at 8 AM UTC:

1. **Security audit** — `npm audit`, `pip-audit`, OWASP dependency-check
2. **Staleness check** — Lists outdated packages across all ecosystems
3. **License compliance** — Flags GPL/AGPL dependencies in production
4. **Report** — Creates or updates a GitHub issue with findings

---

## SonarQube Integration (Future)

When SonarQube/SonarCloud is available:

1. Uncomment the connection settings in `config/sonar-project.properties`
2. Add `SONAR_TOKEN` to your repo's GitHub Secrets
3. Add a SonarQube step to `pr-quality-gate.yml`:

```yaml
- name: SonarQube Scan
  uses: SonarSource/sonarqube-scan-action@v3
  env:
    SONAR_TOKEN: ${{ secrets.SONAR_TOKEN }}
    SONAR_HOST_URL: ${{ secrets.SONAR_HOST_URL }}
```

---

## Customization

### Adjusting thresholds

| Config | File | Key settings |
|--------|------|-------------|
| Max method length | `config/checkstyle.xml` | `MethodLength > max` (default: 50) |
| Max complexity | `config/.eslintrc.json` | `complexity` (default: 10) |
| Max nesting depth | `config/.eslintrc.json` | `max-depth` (default: 3) |
| Python complexity | `config/ruff.toml` | `lint.mccabe > max-complexity` (default: 10) |
| Dead code confidence | `scripts/detect-dead-code.sh` | `--min-confidence` (default: 80%) |

### Adding new rules

- **ESLint**: Add rules to `config/.eslintrc.json` under `rules`
- **Ruff**: Add rule codes to `config/ruff.toml` under `[lint] > select`
- **Checkstyle**: Add modules to `config/checkstyle.xml` under `TreeWalker`
- **Copilot**: Add conventions to `.github/copilot-instructions.md`
