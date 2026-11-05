#!/bin/sh
# Rebuilds the graphify knowledge graph (code only, no LLM) and refreshes the
# Obsidian vault + HTML view. Doc changes need a full `/graphify . --update`.
set -e
cd "$(git rev-parse --show-toplevel)"

graphify update . "$@"
graphify export obsidian
graphify export html

echo "Vault: $(pwd)/graphify-out/obsidian"
