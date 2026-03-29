#!/bin/bash
# GitHub Codespaces dotfiles entry point
# This file is auto-run when a Codespace is created.
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
bash "$SCRIPT_DIR/scripts/bootstrap.sh"
