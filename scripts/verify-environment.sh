#!/bin/bash
# Environment Verification Script for Homi
# Run this at the start of each Claude Code session

PASS=0
FAIL=0
WARN=0

check() {
  local label="$1"
  local cmd="$2"
  local result
  result=$(eval "$cmd" 2>/dev/null)
  if [ $? -eq 0 ] && [ -n "$result" ]; then
    echo "  [PASS] $label: $result"
    ((PASS++))
  else
    echo "  [FAIL] $label"
    ((FAIL++))
  fi
}

warn_check() {
  local label="$1"
  local cmd="$2"
  local result
  result=$(eval "$cmd" 2>/dev/null)
  if [ $? -eq 0 ] && [ -n "$result" ]; then
    echo "  [PASS] $label: $result"
    ((PASS++))
  else
    echo "  [WARN] $label"
    ((WARN++))
  fi
}

echo ""
echo "=== Homi Environment Verification ==="
echo ""

# --- CLI Tools ---
echo "CLI Tools:"
check "Node.js" "node -v"
check "npm" "npm -v"
check "Claude Code" "command -v claude >/dev/null 2>&1 && claude --version 2>/dev/null || /usr/local/share/npm-global/bin/claude --version 2>/dev/null"
check "Vercel CLI" "vercel --version 2>&1 | head -1"
check "Varlock" "varlock --version 2>/dev/null || npx varlock --version 2>/dev/null"
echo ""

# --- Environment Files ---
echo "Environment Files:"
if [ -f "/workspaces/homi/.env" ]; then
  echo "  [PASS] .env file exists"
  ((PASS++))
else
  echo "  [FAIL] .env file missing — create it in project root"
  ((FAIL++))
fi

if [ -f "/workspaces/homi/.env.schema" ]; then
  echo "  [PASS] .env.schema (Varlock) exists"
  ((PASS++))
else
  echo "  [WARN] .env.schema missing — run 'npx varlock init'"
  ((WARN++))
fi

if grep -q "^\.env$" /workspaces/homi/.gitignore 2>/dev/null; then
  echo "  [PASS] .env is in .gitignore"
  ((PASS++))
else
  echo "  [FAIL] .env NOT in .gitignore — secrets at risk!"
  ((FAIL++))
fi
echo ""

# --- Skills ---
echo "Claude Code Skills:"
EXPECTED_SKILLS="claude-md-optimizer docker governance hive-workers-skill launchpad linear plan-review-skill session-cleanup varlock wave-planner worktree-manager"
SKILL_DIR="$HOME/.claude/skills"
if [ -d "$SKILL_DIR" ]; then
  for skill in $EXPECTED_SKILLS; do
    if [ -d "$SKILL_DIR/$skill" ]; then
      version=$(grep -oP 'version:\s*\K[\d.]+' "$SKILL_DIR/$skill/SKILL.md" 2>/dev/null || echo "unknown")
      echo "  [PASS] $skill (v$version)"
      ((PASS++))
    else
      echo "  [FAIL] $skill — missing from ~/.claude/skills/"
      ((FAIL++))
    fi
  done
else
  echo "  [FAIL] Skills directory missing (~/.claude/skills/)"
  ((FAIL++))
fi
echo ""

# --- Linear MCP ---
echo "Linear MCP:"
CLAUDE_CMD="claude"
command -v claude >/dev/null 2>&1 || CLAUDE_CMD="/usr/local/share/npm-global/bin/claude"
if command -v $CLAUDE_CMD >/dev/null 2>&1 || [ -x "$CLAUDE_CMD" ]; then
  if $CLAUDE_CMD mcp list 2>/dev/null | grep -q "linear-server"; then
    echo "  [PASS] Linear MCP server configured"
    ((PASS++))
  else
    echo "  [FAIL] Linear MCP not configured — run: bash scripts/bootstrap.sh"
    ((FAIL++))
  fi
else
  echo "  [WARN] Claude CLI not available — cannot check MCP"
  ((WARN++))
fi
echo ""

# --- Git ---
echo "Git Status:"
check "Git repo" "git -C /workspaces/homi rev-parse --abbrev-ref HEAD"
check "Remote origin" "git -C /workspaces/homi remote get-url origin 2>/dev/null"
echo ""

# --- Summary ---
echo "=== Summary ==="
echo "  Passed: $PASS"
echo "  Failed: $FAIL"
echo "  Warnings: $WARN"
echo ""

if [ $FAIL -gt 0 ]; then
  echo "Fix the failures above before starting work."
  exit 1
else
  echo "Environment is ready!"
  exit 0
fi
