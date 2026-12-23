#!/usr/bin/env bash
# 重放 magpie-dumate 补丁（签到版本头 410105 修复 + 每日额度台账）
# 触发时机：magpie plugin update / add / rm 重装冲掉 index.mjs 后
# 用法：bash reapply-dumate-patches.sh [--force]
#   --force  即使检测已在位也强制写回（用于恢复到这份补丁副本的确定状态）
set -euo pipefail

PLUGIN_DIR="${MAGPIE_DUMATE_DIR:-C:/Users/cuddl/.config/magpie/plugins/node_modules/magpie-dumate}"
PATCHED_DIR="$(cd "$(dirname "$0")" && pwd)"

TARGET="$PLUGIN_DIR/index.mjs"
for f in "$TARGET" "$PATCHED_DIR/index.mjs" "$PATCHED_DIR/test-client-fingerprint.mjs" "$PATCHED_DIR/test-privacy.mjs"; do
  [ -f "$f" ] || { echo "文件不存在: $f" >&2; exit 1; }
done

need=0
if ! grep -q '"dumate-version": desktopClientVersion()' "$TARGET"; then need=1; fi
if ! grep -q 'dailySpendWindow(auth, used)' "$TARGET"; then need=1; fi
if ! grep -q 'H2b' "$PLUGIN_DIR/test-client-fingerprint.mjs"; then need=1; fi
if ! grep -q '"dumate-version"' "$PLUGIN_DIR/test-privacy.mjs"; then need=1; fi

if [ "$need" -eq 0 ] && [ "${1:-}" != "--force" ]; then
  echo "补丁已在位，无需重放（--force 可强制写回）"
  exit 0
fi

echo "重放补丁到 $PLUGIN_DIR ..."
# 用 cat > 原地覆盖，保留 bun 硬链接（cp -p 会断链导致缓存副本不同步）
for name in index.mjs test-client-fingerprint.mjs test-privacy.mjs; do
  cat "$PATCHED_DIR/$name" > "$PLUGIN_DIR/$name"
  node --check "$PLUGIN_DIR/$name"
done

echo "补丁已重放并通过语法检查；重启 magpie 生效。"
echo "提示：若插件上游版本已升级，请确认补丁副本基于的版本仍是当前版本。"
