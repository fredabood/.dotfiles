#!/usr/bin/env bash
# sync-agent-skills.sh — expose dotfiles custom skills across all installed agent harnesses
# via ~/.agents/skills (the cross-harness Agent Skills hub).
#
#   sync-agent-skills.sh [--check | --dry-run]
#
# Source of truth: claude/skills (sibling to this script in dotfiles).
# Canonical hub:   ${AGENT_SKILLS_HUB:-$HOME/.agents/skills}
# Targets:         codex, gemini/antigravity, cursor, pi, hermes, and any existing Orca bots
#                  under ~/.orca/bots/*/skills.
# (~/.claude/skills is already linked whole to claude/skills by claude/install.sh.)
#
# Written for macOS /bin/bash 3.2; idempotent and non-destructive (never replaces a real
# non-symlink file or directory).
set -uo pipefail

TAG="sync-agent-skills"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
SKILLS_SRC="$(cd "$HERE/../skills" && pwd -P)"
HUB="${AGENT_SKILLS_HUB:-$HOME/.agents/skills}"

MODE=install
case "${1:-}" in
    "")        ;;
    --check)   MODE=check ;;
    --dry-run) MODE=dry-run ;;
    -h|--help) sed -n '2,14p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *)         printf '%s: unknown option %s\n' "$TAG" "$1" >&2; exit 2 ;;
esac

TARGETS=(
    "$HOME/.codex/skills"
    "$HOME/.gemini/config/skills"
    "$HOME/.cursor/skills"
    "$HOME/.pi/agent/skills"
    "$HOME/.hermes/skills"
)
if [ -d "$HOME/.orca/bots" ]; then
    for bot_dir in "$HOME/.orca/bots"/*; do
        [ -d "$bot_dir" ] || continue
        TARGETS+=("$bot_dir/skills")
    done
fi

PROBLEMS=0
CHANGED=0

is_skipped_skill() {
    case "$1" in
        .trash|synced|orca-cli|.DS_Store) return 0 ;;
        *) return 1 ;;
    esac
}

ensure_link() {
    local src="$1" dest="$2"
    if [ -L "$dest" ] && [ "$(readlink "$dest")" = "$src" ]; then
        return 0
    fi
    if [ -e "$dest" ] && [ ! -L "$dest" ]; then
        return 0
    fi
    if [ "$MODE" = "check" ]; then
        printf '  ! %s is not linked to %s\n' "$dest" "$src" >&2
        PROBLEMS=$((PROBLEMS + 1))
        return 0
    fi
    if [ "$MODE" = "dry-run" ]; then
        printf '  would link %s -> %s\n' "$dest" "$src"
        CHANGED=$((CHANGED + 1))
        return 0
    fi
    mkdir -p "$(dirname "$dest")"
    ln -sfn "$src" "$dest"
    CHANGED=$((CHANGED + 1))
}

[ "$MODE" = "install" ] && mkdir -p "$HUB"

# 1. Link custom skills from dotfiles/claude/skills into ~/.agents/skills
for src in "$SKILLS_SRC"/*; do
    [ -d "$src" ] || continue
    name="$(basename "$src")"
    is_skipped_skill "$name" && continue
    ensure_link "$src" "$HUB/$name"
done

# 2. Link every skill in ~/.agents/skills into each harness directory
if [ -d "$HUB" ]; then
    for tdir in "${TARGETS[@]}"; do
        for src in "$HUB"/*; do
            [ -e "$src" ] || continue
            name="$(basename "$src")"
            [ "$name" = ".DS_Store" ] && continue
            ensure_link "$src" "$tdir/$name"
        done
    done
fi

if [ "$MODE" = "check" ]; then
    if [ "$PROBLEMS" -gt 0 ]; then
        printf '%s: %s link(s) out of sync — run %s/sync-agent-skills.sh\n' "$TAG" "$PROBLEMS" "$HERE" >&2
        exit 1
    fi
    printf '%s: all harness skill links current\n' "$TAG"
    exit 0
fi

printf '%s: %s link(s) changed\n' "$TAG" "$CHANGED"
exit 0
