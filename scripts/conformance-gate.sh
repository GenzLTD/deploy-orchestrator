#!/usr/bin/env bash
# ============================================================================
# 发布后置只读契约验收（L0 / L7）
#
# 只调用 conformance 仓的 run.py，不部署、不读本机源码树、不写库。
# 为什么只跑 L0/L7、每个 FAIL 怎么读：见 conformance/docs/POST_RELEASE_GATE.md
#
# 用法：
#   ./scripts/conformance-gate.sh                        # 默认验收 106 单轨
#   CONFORMANCE_TRACKS=both ./scripts/conformance-gate.sh
#   CONFORMANCE_DIR=/path/to/conformance ./scripts/conformance-gate.sh
#
# 环境：
#   CONFORMANCE_DIR            验收器仓路径（默认自动找：先 ../conformance 并列 clone，再 ./conformance
#                              —— 后者是 CI 里 actions/checkout 到仓库内的排布）
#   CONFORMANCE_TRACKS         cn | both（默认 cn；both 要求两轨 pin 已对齐）
#   CONFORMANCE_CN_BASE        默认 http://${DEPLOY106_HOST:-106.52.73.17}
#   CONFORMANCE_OVERSEAS_BASE  默认 https://api.szbolent.com
#   PYTHON                     解释器（默认 python3）
# 退出码：0=通过，1=有 FAIL，2=参数/环境错误
# ============================================================================
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "${here}/.." && pwd)"
# 验收器仓定位：显式 CONFORMANCE_DIR > 兄弟目录（本地两仓并列）> 仓库内子目录（CI checkout 到 path: conformance）
if [ -n "${CONFORMANCE_DIR:-}" ]; then
  conf_dir="${CONFORMANCE_DIR}"
elif [ -f "${repo_root}/../conformance/run.py" ]; then
  conf_dir="${repo_root}/../conformance"
else
  conf_dir="${repo_root}/conformance"
fi
tracks="${CONFORMANCE_TRACKS:-cn}"
py="${PYTHON:-python3}"

case "$tracks" in
  cn)   py_tracks="cn" ;;
  both) py_tracks="cn,overseas" ;;
  *) echo "::error::CONFORMANCE_TRACKS 只接受 cn / both（收到 ${tracks}）" >&2; exit 2 ;;
esac

if [ ! -f "${conf_dir}/run.py" ]; then
  echo "::error::找不到 ${conf_dir}/run.py（用 CONFORMANCE_DIR 指定验收器仓；或把两仓并列 clone；或 checkout 到本仓 conformance/ 子目录）" >&2
  exit 2
fi
command -v "$py" >/dev/null 2>&1 || { echo "::error::找不到解释器 ${py}" >&2; exit 2; }

export CONFORMANCE_CN_BASE="${CONFORMANCE_CN_BASE:-http://${DEPLOY106_HOST:-106.52.73.17}}"
export CONFORMANCE_OVERSEAS_BASE="${CONFORMANCE_OVERSEAS_BASE:-https://api.szbolent.com}"

echo "── 发布后置契约验收（只读）"
echo "   验收器：${conf_dir}/run.py"
echo "   大陆轨：${CONFORMANCE_CN_BASE}"
if [ "$tracks" = "both" ]; then
  echo "   海外轨：${CONFORMANCE_OVERSEAS_BASE}"
fi
echo "   轨模式：${tracks}"

start=$SECONDS
set +e
"$py" "${conf_dir}/run.py" --only L0,L7 --prod --tracks "$py_tracks"
rc=$?
set -e

# report.md 固定落在验收器目录；CI 里再追加到 job summary（脚本自身不打印表格）
if [ -f "${conf_dir}/report.md" ] && [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo
    echo "### 发布后置契约验收（L0/L7，${tracks}）"
    echo
    sed -n '1,200p' "${conf_dir}/report.md"
  } >> "$GITHUB_STEP_SUMMARY"
fi

echo "   耗时 $((SECONDS - start))s，退出码 ${rc}"
exit "$rc"
