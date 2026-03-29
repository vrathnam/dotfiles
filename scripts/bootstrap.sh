#!/bin/bash
# Homi Environment Bootstrap
# Idempotent — safe to run multiple times.
# Called by devcontainer on Codespace creation, or run manually anytime.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SKILL_DIR="$HOME/.claude/skills"
STARTER_REPO="https://github.com/smith-horn/product-builder-starter.git"
EXPECTED_SKILLS="claude-md-optimizer docker governance hive-workers-skill launchpad linear plan-review-skill session-cleanup varlock wave-planner worktree-manager"

echo ""
echo "=== Homi Environment Bootstrap ==="
echo ""

# --- 1. Project dependencies ---
echo "--- npm dependencies ---"
cd "$REPO_ROOT"
if [ -d "node_modules" ] && [ -f "package-lock.json" ]; then
  echo "[OK] node_modules exists — running npm install for any updates"
fi
npm install
echo ""

# --- 2. Global CLI tools ---
echo "--- Global CLI tools ---"

if command -v claude >/dev/null 2>&1 || [ -x "/usr/local/share/npm-global/bin/claude" ]; then
  CLAUDE_VER=$(claude --version 2>/dev/null || /usr/local/share/npm-global/bin/claude --version 2>/dev/null)
  echo "[OK] Claude Code: $CLAUDE_VER"
else
  echo "[INSTALL] Installing Claude Code..."
  npm install -g @anthropic-ai/claude-code
fi

if command -v vercel >/dev/null 2>&1; then
  echo "[OK] Vercel CLI: $(vercel --version 2>&1 | head -1)"
else
  echo "[INSTALL] Installing Vercel CLI..."
  npm install -g vercel
fi

if command -v varlock >/dev/null 2>&1; then
  echo "[OK] Varlock: $(varlock --version 2>/dev/null)"
else
  echo "[INSTALL] Installing Varlock..."
  npm install -g varlock
fi
echo ""

# --- 3. Product Builder Starter skills ---
echo "--- Claude Code Skills ---"
TEMP_DIR=$(mktemp -d)
trap "rm -rf $TEMP_DIR" EXIT

CLONE_OK=true
if ! git clone --depth 1 "$STARTER_REPO" "$TEMP_DIR/starter" 2>/dev/null; then
  echo "[WARN] Could not clone product-builder-starter — skipping skills update"
  CLONE_OK=false
fi

mkdir -p "$SKILL_DIR"

if [ "$CLONE_OK" = true ]; then
  for skill in $EXPECTED_SKILLS; do
    SOURCE="$TEMP_DIR/starter/skills/$skill"
    TARGET="$SKILL_DIR/$skill"

    if [ ! -d "$SOURCE" ]; then
      echo "[WARN] Skill '$skill' not found in starter repo"
      continue
    fi

    if [ ! -d "$TARGET" ]; then
      echo "[INSTALL] Installing skill: $skill"
      cp -rp "$SOURCE" "$TARGET"
    else
      SOURCE_VER=$(grep -oP 'version:\s*"?\K[\d.]+' "$SOURCE/SKILL.md" 2>/dev/null || echo "0")
      TARGET_VER=$(grep -oP 'version:\s*"?\K[\d.]+' "$TARGET/SKILL.md" 2>/dev/null || echo "0")
      if [ "$SOURCE_VER" != "$TARGET_VER" ]; then
        echo "[UPDATE] $skill: v$TARGET_VER -> v$SOURCE_VER"
        rm -rf "$TARGET"
        cp -rp "$SOURCE" "$TARGET"
      else
        echo "[OK] $skill (v$TARGET_VER)"
      fi
    fi
  done
else
  # Just check if skills exist
  for skill in $EXPECTED_SKILLS; do
    if [ -d "$SKILL_DIR/$skill" ]; then
      echo "[OK] $skill (installed, version check skipped)"
    else
      echo "[MISSING] $skill — clone failed, cannot install"
    fi
  done
fi
echo ""

# --- 4. Environment file ---
echo "--- Environment ---"
if [ -f "$REPO_ROOT/.env" ]; then
  echo "[OK] .env file exists"
else
  echo ""
  echo "  ============================================"
  echo "  ACTION REQUIRED: Create .env file"
  echo "  ============================================"
  echo "  In a SEPARATE terminal (not Claude Code), run:"
  echo ""
  echo "    cp .env.example .env"
  echo ""
  echo "  Then edit .env and add your actual keys:"
  echo "    - LINEAR_API_KEY=lin_api_..."
  echo "    - VITE_SUPABASE_URL=..."
  echo "    - VITE_SUPABASE_ANON_KEY=..."
  echo ""
  echo "  After saving .env, re-run: bash scripts/bootstrap.sh"
  echo "  ============================================"
  echo ""
fi

# --- 5. Linear MCP ---
echo "--- Linear MCP ---"
if [ -f "$REPO_ROOT/.env" ]; then
  LINEAR_KEY=$(grep '^LINEAR_API_KEY=' "$REPO_ROOT/.env" 2>/dev/null | cut -d'=' -f2- | tr -d '[:space:]' || true)
  if [ -n "$LINEAR_KEY" ] && [ "$LINEAR_KEY" != "your_linear_api_key_here" ]; then
    CLAUDE_CMD="claude"
    command -v claude >/dev/null 2>&1 || CLAUDE_CMD="/usr/local/share/npm-global/bin/claude"

    if $CLAUDE_CMD mcp list 2>/dev/null | grep -q "linear-server"; then
      echo "[OK] Linear MCP already configured"
    else
      echo "[SETUP] Adding Linear MCP server..."
      $CLAUDE_CMD mcp add --transport http linear-server \
        "https://mcp.linear.app/mcp" \
        --header "Authorization: Bearer $LINEAR_KEY" 2>/dev/null
      echo "[OK] Linear MCP configured"
    fi
  else
    echo "[SKIP] LINEAR_API_KEY not set in .env"
  fi
else
  echo "[SKIP] No .env file — create it first"
fi
echo ""

# --- 6. Varlock ---
echo "--- Varlock ---"
if [ -f "$REPO_ROOT/.env" ] && [ -f "$REPO_ROOT/.env.schema" ]; then
  cd "$REPO_ROOT"
  if npx varlock load 2>/dev/null; then
    echo "[OK] Varlock loaded successfully"
  else
    echo "[WARN] Varlock load failed — check .env values against .env.schema"
  fi
elif [ ! -f "$REPO_ROOT/.env.schema" ]; then
  echo "[WARN] No .env.schema — run 'npx varlock init' after creating .env"
else
  echo "[SKIP] No .env file yet"
fi
echo ""

# --- 7. Run verification ---
echo "=== Running verification ==="
bash "$REPO_ROOT/scripts/verify-environment.sh"
