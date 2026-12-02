#!/data/data/com.termux/files/usr/bin/env bash
# 安全移动冗余 SillyTavern 预设到 ~/st_trash/presets 回收站（带 -- 防连字符报错保护）
set -euo pipefail

ST_PRESETS="${ST_PRESETS:-$HOME/SillyTavern/data/default-user/OpenAI Settings}"
TRASH="${TRASH:-$HOME/st_trash/presets}"
DRY_RUN="${1:-}"

if [ ! -d "$ST_PRESETS" ]; then
  echo "找不到预设目录：$ST_PRESETS" >&2
  exit 1
fi

mkdir -p "$TRASH"
MOVED=0

cd "$ST_PRESETS"
for f in *.json; do
  [ -e "./$f" ] || continue
  case "$f" in
    -0*|-_ver_*|*罪恶的喵*|双人成行*|*命定*|常夜灯*|*邦邦专属*|奏明*|TG*|Kemini*|*繁花*|写实世界*|"Freaky Frankenstein"*|RONG*|Ny-*|"咩咩预设 - ver "[35]*)
      if [ "$DRY_RUN" = "--dry-run" ]; then
        echo "[预览将移入回收站] $f"
      else
        mv -- "./$f" "$TRASH/"
        echo "[已移入回收站] $f"
      fi
      MOVED=$((MOVED + 1))
      ;;
  esac
done

echo "=== 处理完成：共匹配 $MOVED 个预设文件，回收站位置：$TRASH ==="
echo "=== 当前目录剩余 $(ls -1 *.json 2>/dev/null | wc -l) 个 JSON 文件 ==="
