#!/bin/sh
# Install OpenCode x zsh integration into the current user's dotfiles.
set -eu

REPO_DIR=$(cd "$(dirname "$0")" && pwd)
CUSTOM="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"

mkdir -p "$CUSTOM/completions" "$HOME/.config/opencode/agents" "$HOME/.local/bin" "$HOME/.local/state/opencode-zsh"

cp "$REPO_DIR/opencode.zsh" "$CUSTOM/opencode.zsh"
cp "$REPO_DIR/agents/ask.md" "$HOME/.config/opencode/agents/ask.md"
cp "$REPO_DIR/bin/mac-health" "$HOME/.local/bin/mac-health"
cp "$REPO_DIR/bin/htop" "$HOME/.local/bin/htop"
chmod +x "$HOME/.local/bin/mac-health" "$HOME/.local/bin/htop"

if command -v opencode >/dev/null 2>&1; then
  opencode --completions zsh > "$CUSTOM/completions/_opencode" 2>/dev/null || true
else
  echo "warning: 'opencode' not found in PATH; completions not generated" >&2
fi

if [ -f "$HOME/.zshrc" ]; then
  if ! grep -q 'compdef _opencode opencode' "$HOME/.zshrc"; then
    [ -f "$HOME/.zshrc.bak-opencode" ] || cp "$HOME/.zshrc" "$HOME/.zshrc.bak-opencode"
    printf '\n# opencode completions (registered after compinit)\n(( $+functions[compdef] )) && compdef _opencode opencode\n' >> "$HOME/.zshrc"
    echo "Added completion registration to ~/.zshrc (backup: ~/.zshrc.bak-opencode)"
  fi
else
  echo "warning: ~/.zshrc not found" >&2
fi

case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) echo "note: add ~/.local/bin to PATH so 'mac-health' is available" >&2 ;;
esac

if [ -d "$HOME/.oh-my-zsh" ]; then
  echo "Installed. Open a new terminal tab or run: source ~/.zshrc"
else
  echo "Installed OpenCode config, agent and bin scripts."
  echo "Oh My Zsh not found: add this line to ~/.zshrc manually:"
  echo "  source \"$CUSTOM/opencode.zsh\""
fi
