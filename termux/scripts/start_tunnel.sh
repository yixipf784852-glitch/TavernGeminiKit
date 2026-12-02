#!/data/data/com.termux/files/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TERMUX_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

if [ -f "$TERMUX_ROOT/config/config.env" ]; then
  # shellcheck disable=SC1091
  source "$TERMUX_ROOT/config/config.env"
fi

GEMLATCH_PORT="${GEMLATCH_PORT:-3006}"
NGROK_DOMAIN="${1:-${NGROK_DOMAIN:-}}"

if [ -z "$NGROK_DOMAIN" ] || [ "$NGROK_DOMAIN" = "your-static-domain.ngrok-free.dev" ]; then
  echo "错误：请先在 termux/config/config.env 中设置 NGROK_DOMAIN，或在命令行传入域名：" >&2
  echo "  bash termux/scripts/start_tunnel.sh 你的固定域名.ngrok-free.dev" >&2
  exit 1
fi

if command -v termux-wake-lock >/dev/null 2>&1; then
  termux-wake-lock
  echo "已开启 Termux 唤醒锁 (termux-wake-lock)，防止切后台断网。"
fi

exec termux-chroot "$PREFIX/bin/ngrok" http --url="$NGROK_DOMAIN" "$GEMLATCH_PORT"
