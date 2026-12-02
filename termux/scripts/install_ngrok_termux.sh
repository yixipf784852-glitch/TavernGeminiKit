#!/data/data/com.termux/files/usr/bin/env bash
set -euo pipefail

echo "==> [1/4] 安装 Termux 必要依赖 (curl, tar, proot, resolv-conf)..."
pkg update -y
pkg install curl tar proot resolv-conf -y

ARCH="$(uname -m)"
case "$ARCH" in
  aarch64|arm64)
    NGROK_URL="https://bin.equinox.io/c/bNyj1mQVY4c/ngrok-v3-stable-linux-arm64.tgz"
    ;;
  x86_64|amd64)
    NGROK_URL="https://bin.equinox.io/c/bNyj1mQVY4c/ngrok-v3-stable-linux-amd64.tgz"
    ;;
  arm*)
    NGROK_URL="https://bin.equinox.io/c/bNyj1mQVY4c/ngrok-v3-stable-linux-arm.tgz"
    ;;
  *)
    echo "错误：未识别的设备架构 $ARCH" >&2
    exit 1
    ;;
esac

echo "==> [2/4] 下载并解压 ngrok ($ARCH)..."
TMP_TGZ="$(mktemp "${TMPDIR:-/tmp}/ngrok.XXXXXX.tgz")"
curl -fSL -o "$TMP_TGZ" "$NGROK_URL"
tar -xvzf "$TMP_TGZ" -C "$PREFIX/bin"
chmod +x "$PREFIX/bin/ngrok"
rm -f "$TMP_TGZ"

echo "==> [3/4] 配置 ngrok Authtoken..."
if [ "${1:-}" != "" ]; then
  AUTHTOKEN="$1"
else
  read -r -s -p "请粘贴你的 ngrok Authtoken (输入内容不回显，粘贴后按回车): " AUTHTOKEN
  echo ""
fi

if [ -z "$AUTHTOKEN" ]; then
  echo "提示：未输入 Authtoken。稍后可手动运行："
  echo "  termux-chroot "\$PREFIX/bin/ngrok" config add-authtoken <你的Token>"
  exit 0
fi

termux-chroot "$PREFIX/bin/ngrok" config add-authtoken "$AUTHTOKEN"

echo "==> [4/4] 安装完成！版本信息："
termux-chroot "$PREFIX/bin/ngrok" version
