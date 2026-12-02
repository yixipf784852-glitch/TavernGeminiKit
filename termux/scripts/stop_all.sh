#!/data/data/com.termux/files/usr/bin/env bash
set -u

echo "正在停止 ngrok 与 GemLatch 进程..."
pkill -f "ngrok http" 2>/dev/null || true
pkill -f "gemlatch.*--root" 2>/dev/null || true

if command -v termux-wake-lock >/dev/null 2>&1; then
  termux-wake-unlock 2>/dev/null || true
fi

echo "已全部停止并释放唤醒锁。"
