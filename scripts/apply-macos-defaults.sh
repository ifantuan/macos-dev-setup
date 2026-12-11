#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DRY_RUN="${DRY_RUN:-0}"
RESTART_APPS="${RESTART_APPS:-0}"
BACKUP_ROOT="$HOME/.macos-dev-setup-backup"
BACKUP_DIR="${BACKUP_DIR:-}"

usage() {
  cat <<'EOF'
用法：scripts/apply-macos-defaults.sh [选项]

选项：
  --dry-run       只打印将执行的操作，不写入系统设置
  --restart-apps  写入后重启 Finder / Dock / SystemUIServer 使部分设置立即生效
  -h, --help      显示帮助

环境变量：
  DRY_RUN=1
  RESTART_APPS=1
  BACKUP_DIR      指定本次备份目录，默认 ~/.macos-dev-setup-backup/<时间戳>.<随机后缀>
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    --restart-apps)
      RESTART_APPS=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "未知参数：$1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

# shellcheck source=scripts/lib/logging.sh
source "$REPO_ROOT/scripts/lib/logging.sh"
setup_script_logging "apply-macos-defaults"

run() {
  if [[ "$DRY_RUN" == "1" ]]; then
    printf '[dry-run]'
    printf ' %s' "$@"
    printf '\n'
  else
    "$@"
  fi
}

backup_domain() {
  local domain="$1"
  local backup_file="$2"

  echo "==> 备份 defaults 域：$domain"
  if [[ "$DRY_RUN" == "1" ]]; then
    printf '[dry-run] defaults export %s - > %s，并校验 plist\n' "$domain" "$backup_file"
    return
  fi

  # macOS 会把尚未设置的域导出为空字典。真实导出错误不能当作域不存在。
  if ! defaults export "$domain" - > "$backup_file"; then
    echo "备份 $domain 失败，未写入系统设置。" >&2
    return 1
  fi
}

write_default() {
  local domain="$1"
  local key="$2"
  local type="$3"
  local value="$4"

  echo "==> $domain $key = $value"
  case "$type" in
    bool)
      run defaults write "$domain" "$key" -bool "$value"
      ;;
    int)
      run defaults write "$domain" "$key" -int "$value"
      ;;
    float)
      run defaults write "$domain" "$key" -float "$value"
      ;;
    string)
      run defaults write "$domain" "$key" -string "$value"
      ;;
    *)
      echo "未知 defaults 类型：$type" >&2
      exit 1
      ;;
  esac
}

echo "==> 应用可审计的 macOS 默认设置"
if [[ "$DRY_RUN" == "1" ]]; then
  BACKUP_DIR="${BACKUP_DIR:-$BACKUP_ROOT/<独立批次>}"
else
  umask 077
  if [[ -z "$BACKUP_DIR" ]]; then
    mkdir -p "$BACKUP_ROOT"
    BACKUP_DIR="$(mktemp -d "$BACKUP_ROOT/$(date +%Y%m%d-%H%M%S).XXXXXX")"
  else
    mkdir -p "$BACKUP_DIR"
  fi
fi
snapshot="$BACKUP_DIR/macos-defaults"
if [[ "$DRY_RUN" == "1" ]]; then
  run mkdir -p "$snapshot"
else
  if ! mkdir "$snapshot"; then
    echo "无法创建独立备份目录：${snapshot}。已有快照不会被覆盖。" >&2
    exit 1
  fi
  trap 'rm -rf -- "$snapshot"' EXIT
fi
echo "==> 备份目录：$BACKUP_DIR"

domains=(NSGlobalDomain com.apple.finder com.apple.dock com.apple.screencapture com.apple.desktopservices)
backup_files=()
for domain in "${domains[@]}"; do
  backup_file="$snapshot/$domain.plist"
  backup_domain "$domain" "$backup_file"
  backup_files+=("$backup_file")
done
if [[ "$DRY_RUN" != "1" ]]; then
  if ! python3 - "${backup_files[@]}" <<'PY'
import plistlib
import sys
from pathlib import Path

for name in sys.argv[1:]:
    path = Path(name)
    try:
        with path.open("rb") as source:
            if not isinstance(plistlib.load(source), dict):
                raise ValueError("根节点应为字典")
    except (OSError, ValueError, plistlib.InvalidFileException) as error:
        raise SystemExit(f"{path.name} 的备份无效：{error}")
PY
  then
    echo "系统偏好备份未通过校验，未写入系统设置。" >&2
    exit 1
  fi
fi
trap - EXIT

echo "==> 全局行为"
write_default "NSGlobalDomain" "AppleShowAllExtensions" "bool" "true"
write_default "NSGlobalDomain" "ApplePressAndHoldEnabled" "bool" "false"
write_default "NSGlobalDomain" "KeyRepeat" "int" "2"
write_default "NSGlobalDomain" "InitialKeyRepeat" "int" "15"
write_default "NSGlobalDomain" "NSAutomaticCapitalizationEnabled" "bool" "false"
write_default "NSGlobalDomain" "NSAutomaticDashSubstitutionEnabled" "bool" "false"
write_default "NSGlobalDomain" "NSAutomaticPeriodSubstitutionEnabled" "bool" "false"
write_default "NSGlobalDomain" "NSAutomaticQuoteSubstitutionEnabled" "bool" "false"
write_default "NSGlobalDomain" "NSAutomaticSpellingCorrectionEnabled" "bool" "false"
write_default "NSGlobalDomain" "NSDocumentSaveNewDocumentsToCloud" "bool" "false"
write_default "NSGlobalDomain" "NSWindowResizeTime" "float" "0.001"

echo "==> Finder"
write_default "com.apple.finder" "AppleShowAllFiles" "bool" "true"
write_default "com.apple.finder" "FXDefaultSearchScope" "string" "SCcf"
write_default "com.apple.finder" "FXEnableExtensionChangeWarning" "bool" "false"
write_default "com.apple.finder" "ShowPathbar" "bool" "true"
write_default "com.apple.finder" "ShowStatusBar" "bool" "true"
write_default "com.apple.finder" "_FXSortFoldersFirst" "bool" "true"
write_default "com.apple.finder" "_FXSortFoldersFirstOnDesktop" "bool" "true"

echo "==> Dock"
write_default "com.apple.dock" "autohide" "bool" "true"
write_default "com.apple.dock" "show-recents" "bool" "false"
write_default "com.apple.dock" "tilesize" "int" "44"
write_default "com.apple.dock" "mru-spaces" "bool" "false"

echo "==> 截图与桌面服务"
write_default "com.apple.screencapture" "disable-shadow" "bool" "true"
write_default "com.apple.screencapture" "type" "string" "png"
write_default "com.apple.desktopservices" "DSDontWriteNetworkStores" "bool" "true"
write_default "com.apple.desktopservices" "DSDontWriteUSBStores" "bool" "true"

if [[ "$RESTART_APPS" == "1" ]]; then
  echo "==> 重启相关系统进程"
  run killall Finder
  run killall Dock
  run killall SystemUIServer
else
  if [[ "$DRY_RUN" == "1" ]]; then
    echo "==> 预演完成。确认无误后去掉 --dry-run，或加 --restart-apps 立即重启相关系统进程。"
  else
    echo "==> 已写入。重新登录，或使用 --restart-apps 重启 Finder / Dock / SystemUIServer。"
  fi
fi
