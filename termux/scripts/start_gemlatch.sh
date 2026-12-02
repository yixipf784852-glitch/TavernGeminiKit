#!/data/data/com.termux/files/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TERMUX_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

if [ -f "$TERMUX_ROOT/config/config.env" ]; then
  # shellcheck disable=SC1091
  source "$TERMUX_ROOT/config/config.env"
fi

GEMLATCH_DIR="${GEMLATCH_DIR:-$HOME/gemlatch}"
ST_USER_DIR="${ST_USER_DIR:-$HOME/SillyTavern/data/default-user}"
GEMLATCH_HOST="${GEMLATCH_HOST:-127.0.0.1}"
GEMLATCH_PORT="${GEMLATCH_PORT:-3006}"
ALLOWLIST_FILE="${ALLOWLIST_FILE:-$GEMLATCH_DIR/allowlist.toml}"
KEY_FILE="${KEY_FILE:-$GEMLATCH_DIR/secret.key}"

if [ ! -d "$ST_USER_DIR" ]; then
  echo "错误：找不到 SillyTavern 用户目录：$ST_USER_DIR" >&2
  exit 1
fi

if [ ! -f "$ALLOWLIST_FILE" ]; then
  cp "$TERMUX_ROOT/config/allowlist.example.toml" "$ALLOWLIST_FILE"
  echo "已初始化默认白名单：$ALLOWLIST_FILE"
fi

BIN_PATH="$GEMLATCH_DIR/target/release/gemlatch"
if [ ! -x "$BIN_PATH" ]; then
  if command -v gemlatch >/dev/null 2>&1; then
    BIN_PATH="$(command -v gemlatch)"
  else
    echo "错误：找不到可执行文件 $BIN_PATH，请先在 $GEMLATCH_DIR 下执行 cargo build --release" >&2
    exit 1
  fi
fi

if [ -f "$KEY_FILE" ]; then
  SECRET_VAL="$(tr -d '\r\n ' < "$KEY_FILE")"
  if [ -n "${NGROK_DOMAIN:-}" ] && [ "$NGROK_DOMAIN" != "your-static-domain.ngrok-free.dev" ]; then
    echo "========================================================"
    echo "Gemini MCP 绑定地址（仅首次绑定需填入，请勿外泄）："
    echo "https://${NGROK_DOMAIN}/mcp/${SECRET_VAL}"
    echo "========================================================"
  fi
else
  echo "首次运行：GemLatch 启动后将自动在 $KEY_FILE 生成 43 位私密密钥。"
fi

cd "$GEMLATCH_DIR"
# 默认不传 --enable-shell-exec，保持 8 工具安全模式，规避网页端安全拦截与空回
exec "$BIN_PATH" \
  --root "$ST_USER_DIR" \
  --host "$GEMLATCH_HOST" \
  --port "$GEMLATCH_PORT" \
  --allowlist "$ALLOWLIST_FILE" \
  --key-file "$KEY_FILE"
