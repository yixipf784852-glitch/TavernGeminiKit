#!/data/data/com.termux/files/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TERMUX_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
LOG_DIR="$TERMUX_ROOT/logs"
mkdir -p "$LOG_DIR"

if command -v termux-wake-lock >/dev/null 2>&1; then
  termux-wake-lock
fi

if pgrep -f "gemlatch.*--root" >/dev/null 2>&1; then
  echo "GemLatch 已在后台运行中。"
else
  nohup bash "$SCRIPT_DIR/start_gemlatch.sh" > "$LOG_DIR/gemlatch.log" 2>&1 &
  sleep 1
  echo "已后台启动 GemLatch（日志：$LOG_DIR/gemlatch.log）"
fi

echo "正在前台启动 ngrok 静态域名隧道（按 Ctrl+C 结束隧道，运行 stop_all.sh 可一键全关）..."
exec bash "$SCRIPT_DIR/start_tunnel.sh" "$@"
