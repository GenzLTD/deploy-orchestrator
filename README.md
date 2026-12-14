# deploy-orchestrator

106（`106.52.73.17`）的**一层编排入口**。它自己不部署应用代码，只负责按正确顺序调用别人的部署、同步基础设施套件、等到结束、把结果摊成一张表。

**Stack 对齐（2026-11-16）**：见 [`docs/106_STACK_ALIGN_SCOPE.md`](docs/106_STACK_ALIGN_SCOPE.md) 与钉版清单 [`stack/106.stack.json`](stack/106.stack.json)。首期学 SG 的「同版 + 回环」，**仍用 systemd 三件套**（looma + thomas + gfcc），不强制 Docker；支付/mock 冻结。

## 为什么需要它

原来三件事各自为政，靠人脑记顺序：

1. `GenzLTD/looma-zervi` 的 `deploy-106.yml` —— 部署宿主（:5200）
2. `GenzLTD/thomas-core` 的 `deploy-106.yml` —— 部署核（:5300），并在收到 gfcc 钉时**顺手起 gfcc-kernel（:5211）**
3. `106:/home/ubuntu/106-deploy-kit/bootstrap.sh` —— 基础设施（nginx / systemd 单元 / drop-in / .env 骨架）

真实依赖是单向的：

```
gfcc 契约 ──钉进──▶ thomas-core（核 :5300）──被调用──▶ looma（宿主 :5200）──对外──▶ nginx :80
```

所以顺序反过来就会出现「宿主换了、核还没换」的假绿。本仓把这个顺序固化下来。

**gfcc 没有独立部署流水线**：`GenzLTD/gfcc` 的 `deploy.yml` 只向 thomas-core 发 `repository_dispatch`（`gfcc-tag`），gfcc-kernel 由 thomas-core 的部署连带拉起。这不是缺陷，是设计——契约必须先钉进核。

## 边界（重要）

| 谁 | 管什么 | 不管什么 |
|---|---|---|
| 三个项目仓的 CI | 拉码、装依赖、跑测试、切 `current`、重启自己的服务 | 不碰 nginx，不碰别的仓 |
| `infra/`（= 106-deploy-kit v2.1） | nginx、systemd 单元与 drop-in、.env 骨架、账本路径 | 不装代码、不重启业务进程（除非显式 `restart_services`） |
| 本仓 | 顺序、等待、失败即停、汇总 | 不做任何部署动作，不持有应用私钥以外的凭据 |

**不要把部署逻辑搬进这里。** 一旦本仓开始自己 rsync 代码，就会出现第三份“怎么部署”的真相，双源变三源。

## 首次上线

### 1. 建仓并推上来

```bash
cd deploy-orchestrator
git init -b main && git add -A
git commit -m "feat: 106 一键编排入口（契约→核→宿主→基础设施→验收）"
gh repo create GenzLTD/deploy-orchestrator --private --source=. --push
```

### 2. 配 variable 与 secret

本仓需要与两个项目仓**相同**的四项：

| 名称 | 类型 | 值 |
|---|---|---|
| `DEPLOY106_HOST` | Variable | `106.52.73.17` |
| `DEPLOY106_USER` | Variable | `ubuntu`（可留空，默认 ubuntu） |
| `DEPLOY106_SSH_KEY` | Secret | 与 `looma-zervi` / `thomas-core` 同一个部署私钥内容 |
| `DEPLOY106_HOST_FINGERPRINT` | Secret | 同上的主机指纹（SHA256 或 MD5 冒号串均可） |

再加一个跨仓令牌：

| 名称 | 类型 | 说明 |
|---|---|---|
| `ORCH_TOKEN` | Secret | 对 `GenzLTD/thomas-core`、`GenzLTD/looma-zervi` 具备 **Actions: read+write**；**还必须能读 `GenzLTD/conformance`（Contents: read）**，否则发布后置门禁的 checkout 会 403。classic PAT 用 `repo` + `workflow` 两个 scope 即全覆盖；fine-grained PAT 要逐仓勾选并给 conformance 加 `Contents: read` |

`GITHUB_TOKEN` 不能触发别的仓的 workflow，所以必须有 `ORCH_TOKEN`。

一次性导入（从本机，值不落盘到仓库）：

```bash
gh variable set DEPLOY106_HOST -R GenzLTD/deploy-orchestrator --body 106.52.73.17
gh variable set DEPLOY106_USER -R GenzLTD/deploy-orchestrator --body ubuntu
gh secret set DEPLOY106_SSH_KEY -R GenzLTD/deploy-orchestrator < ~/.ssh/id_ed25519_newcloud
gh secret set DEPLOY106_HOST_FINGERPRINT -R GenzLTD/deploy-orchestrator --body "SHA256:..."
gh secret set ORCH_TOKEN -R GenzLTD/deploy-orchestrator   # 交互粘贴
```

### 3. 先只验收，别全量

```bash
gh workflow run deploy-all.yml -R GenzLTD/deploy-orchestrator -f verify_only=true
gh run watch -R GenzLTD/deploy-orchestrator
```

跑通说明：凭据齐、指纹对得上、sudo 通、106 上的套件在。**这一步不碰任何东西**。

### 4. 再全量

```bash
gh workflow run deploy-all.yml -R GenzLTD/deploy-orchestrator
```

## 典型用法

```bash
# 只换宿主（核不动）
gh workflow run deploy-all.yml -R GenzLTD/deploy-orchestrator -f skip_core=true

# 只换核
gh workflow run deploy-all.yml -R GenzLTD/deploy-orchestrator -f skip_looma=true

# 钉一个新 gfcc 版本（契约 → 核 → 宿主 全走一遍）
gh workflow run deploy-all.yml -R GenzLTD/deploy-orchestrator -f gfcc_ref=v1.4.0

# 部署完顺手重启，让新单元/新内核进进程
gh workflow run deploy-all.yml -R GenzLTD/deploy-orchestrator -f restart_services=true

# 指定 commit（跳过该仓的测试门禁，慎用）
gh workflow run deploy-all.yml -R GenzLTD/deploy-orchestrator \
  -f looma_sha=<40位sha> -f core_sha=<40位sha>
```

`sha` 留空 = 用分支头并**先跑该仓的测试**。填了 sha = 直接部署，不跑测试（原仓 CI 的行为，不是本仓加的）。

## 节点说明

| job | 做什么 | 失败时 |
|---|---|---|
| `preflight` | 配置自检、跨仓互斥检查（别的部署在跑就退出）、线上现状 + 套件 sha 核对 | 立即停，不触发任何部署 |
| `core` | 触发 `thomas-core/deploy-106.yml` 并轮询到结束 | 停，不部署宿主（避免宿主指向旧核） |
| `looma` | 触发 `looma-zervi/deploy-106.yml` 并轮询到结束 | 停，不进 infra |
| `infra` | ssh 执行 `bootstrap.sh infra`（幂等：内容一致则不动） | 停，但仍进验收（看现场） |
| `verify` | 套件 `verify` + 服务/门户/队列/绑定汇总 | 失败即整条红，`::error::` 点名 |
| `conformance` | 发布后置只读契约验收（L0/L7）：两轨 `/health` + 401/403 信封 | 失败即整条红；报告进 job summary 与 artifact |

## 发布后置契约验收（只读）

`deploy-all.yml` 末尾的 `conformance` job 只跑 conformance 仓的 **L0/L7**：两轨 `/health` + 无授权 401/403 信封逐字比对。
不部署、不写库、不读本机源码树；失败即整条红，`verify_only` 跑法也会执行。

| 输入 / 变量 | 作用 |
|---|---|
| `conformance_gate`（默认 `true`） | 关掉则完全跳过 |
| `conformance_tracks`（`cn` / `both`，默认 `cn`） | `cn` 只验 106；`both` 要求两轨 pin 已对齐，否则 `looma_sha` 必然红 |
| `CONFORMANCE_OVERSEAS_BASE`（Variable，可选） | 海外轨地址，默认 `https://api.szbolent.com`（2026-12 起，`api.genz.ltd` 已废弃） |
| `DEPLOY106_HOST`（Variable） | 复用，拼成 `http://<host>` 作为大陆轨 |
| `ORCH_TOKEN` | 需能读私仓 `GenzLTD/conformance`（classic PAT 的 `repo` 已覆盖；fine-grained 需加该仓 `Contents: read`） |

本地等价（两仓并列 clone，在 `deploy-orchestrator` 根目录）：

```bash
./scripts/conformance-gate.sh
CONFORMANCE_TRACKS=both ./scripts/conformance-gate.sh
```

**单轨是默认不是妥协**：106 单独发布后 SG 通常还钉在旧版本，`same_keys` 会红——那属于发布节奏，不是缺陷。
双轨发布时显式 `-f conformance_tracks=both`。

本 job 从 `GenzLTD/conformance@main` 取验收器：**两仓改动要一起进 main**，或把 workflow 里的 `ref` 改成 tag。
`both` 时两轨区域期望（`vultr/openai/qcc_configured=false`）与 `cn` 不同，把海外轨指错地址会立刻红——这是预期。

报告：`conformance/report.md`（同时追加到 job summary）与 `report.json`（artifact）。每类 FAIL 的处置见 conformance 仓 `docs/POST_RELEASE_GATE.md` §五。

### 首次上线前的三项确认

不需要新配 runner（`ubuntu-latest` + `actions/setup-python@v5` 由 GitHub 托管），也不需要新变量。只需确认：

```bash
# ① ORCH_TOKEN 能读验收器仓（用同一个 PAT 在本机跑，输出应为 GenzLTD/conformance）
GH_TOKEN=<ORCH_TOKEN> gh api repos/GenzLTD/conformance --jq '.full_name + " private=" + (.private|tostring)'

# ② 合并顺序：conformance 先于 deploy-orchestrator 进 main
#    （job 取 conformance@main；main 上还没有 --prod 时，job 会以 "unrecognized arguments" 失败）

# ③ 合并后先跑一次只验不部署（门禁会跟着跑）
gh workflow run deploy-all.yml -R GenzLTD/deploy-orchestrator -f verify_only=true -f conformance_tracks=cn
gh run watch -R GenzLTD/deploy-orchestrator
```

可选：只有海外轨地址**不是**默认 `https://api.szbolent.com` 时才需要设变量。

```bash
gh variable set CONFORMANCE_OVERSEAS_BASE -R GenzLTD/deploy-orchestrator --body https://api.szbolent.com
```

## Stack 清单与本地探测

```bash
# 对照 stack/106.stack.json 只读探测（tip / kit / 绑定）
./scripts/stack-status.sh

# 仅把仓内 infra/ 同步到机器套件目录（备份后覆盖；不跑 infra、不重启）
./scripts/sync-kit.sh
```

`deploy-all` 的 **infra 段会先 `sync-kit`**，再 `bootstrap.sh infra`，消除「仓新、机器旧」双源。

门面私密通道（nginx 仅回环放行 `/` 与 `/v1/endpoints`）：本机 `ssh -L 18080:127.0.0.1:80 …` 后打开 `http://127.0.0.1:18080/`。

## 已知缺口（本仓不掩盖）

| 缺口 | 现状 | 影响 |
|---|---|---|
| looma → gfcc 信号腿断 | `signal_outbox` dlq/pending，常见 `missing_gfcc_secret` | `verify` 只 `::warning::`，不判死 |
| 核绑 `0.0.0.0:5300` | **stack 对齐项 A**：需 `thomas-core` 改回环；编排层只告警 | 公网边界现靠安全组 |
| 跨仓互斥只在编排层 | 三仓 CI 的 `concurrency` 不互通 | 手动跑某一仓 deploy 时编排层看不见 |
| 支付 / mock | 口径冻结，见 followup 指南 | 不在本仓解决 |

### 套件版本

`infra/` = kit **v2.4.0**（门面限源 + 绑定探测）。机器应以 `sync-kit` / infra 段与仓一致。

## 本地干跑（不上 GitHub 也能验）

```bash
export DEPLOY106_HOST=106.52.73.17 DEPLOY106_USER=ubuntu
export DEPLOY106_SSH_KEY=~/.ssh/<部署私钥>
export DEPLOY106_HOST_FINGERPRINT="SHA256:..."

./scripts/106.sh 'hostname; systemctl is-active looma-backend'
./scripts/106.sh --sudo 'cd /home/ubuntu/106-deploy-kit && ./bootstrap.sh verify'
```

`scripts/106.sh` 会先扫主机公钥、与指纹逐字比对、再锁定算法（ECDSA / ED25519 / RSA 按匹配到的那类），**不会** `StrictHostKeyChecking=no`。指纹对不上直接 `exit 2`，连都不连。

## 变更记录

- v1.2（2026-12-14）：发布后置只读门禁——`conformance` job（L0/L7：双轨 `/health` + 401/403 信封）、`scripts/conformance-gate.sh`、`conformance_gate` / `conformance_tracks` 输入。单轨默认 `cn`，避免 SG 旧 pin 造成假红。
- v1.1（2026-11-16）：stack 对齐迭代——`stack/106.stack.json`、`stack-status` / `sync-kit`、infra 段先同步套件、nginx 门面回环限源（kit 2.4.0）、验收增加 `:5300` 绑定与门面探测；范围文档入仓。
- v1（2026-11-10）：首版。preflight → core（含 gfcc 钉）→ looma → infra → verify。
