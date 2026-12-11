#!/usr/bin/env bash

find_ghostty() {
  if command -v ghostty; then
    return 0
  fi

  local applications
  for applications in "$HOME/Applications" /Applications; do
    if [[ -x "$applications/Ghostty.app/Contents/MacOS/ghostty" ]]; then
      printf '%s\n' "$applications/Ghostty.app/Contents/MacOS/ghostty"
      return 0
    fi
  done
  return 1
}
