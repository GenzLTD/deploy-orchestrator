# deploy-orchestrator 交接单

**日期**：2026-11-10（正文） / **2026-11-16 续**（stack 对齐迭代）  
**仓库**：https://github.com/GenzLTD/deploy-orchestrator  
**状态**：仓已建；2026-11-16 起在本仓落地 stack 清单、sync-kit、门面限源（kit 2.4.0）  
**范围**：[`docs/106_STACK_ALIGN_SCOPE.md`](docs/106_STACK_ALIGN_SCOPE.md)

### 2026-12-27 续（发布口径与默认护栏）

| 项 | 状态 |
|---|---|
| 发布口径 | ✅ 日常发布**不走本仓**：应用仓 `push main` 自动触发各自 `deploy-106.yml`；`deploy-all` 仅换机 / 灾备 / 全链路回归显式调用（README 文首 + 用法段、workflow 头注释已写） |
| `looma_ref` 默认 | ✅ `feat/core-selfcontained` → **`main`**（旧默认指向 `62cfa10`，照文档跑一次会回滚现网 `5866c7a`） |
| `run_infra` 默认 | ✅ `true` → **`false`**（`bootstrap.sh infra` 会按仓内模板覆盖机器上手工改过的 nginx 站点，含 12-27 新增的 `/j/` 段） |
| `preflight` 陈旧性检查 | ✅ 新增：读现网 `/health` 完整 sha，与 `looma_ref`/`looma_sha` 目标做 `compare`；`behind`/`diverged` 即 `::error::` 阻断，`identical`/`ahead` 放行 |

依据（12-27 只读盘点）：`deploy-all` 最后一次 `2026-12-14T08:16:19Z`，此后 13 天 0 次；同期 `looma-zervi/deploy-106` 自主 `push main` 17 次（15 绿 / 2 红）。`README.md` 已知边界亦载「手动跑某一仓 deploy 时编排层看不见」。⇒ 编排层缺的不是部署权，是观测 / 事后验收权；发布后置 `conformance` 门禁目前仍绑在 `deploy-all` 上，解绑属后续批次。

本批**走 PR**，未跑任何流水线、未部署、未连 106 写操作。

### 2026-11-16 续（编排仓迭代，未改项目仓）

| 项 | 状态 |
|---|---|
| `stack/106.stack.json` 钉 looma/thomas/gfcc tip | ✅ 已入仓（as_of 现网） |
| `scripts/stack-status.sh` / `sync-kit.sh` | ✅ |
| infra 段先 sync-kit 再 bootstrap | ✅ workflow 已改 |
| nginx 门面回环限源 | ✅ `looma.conf.in` + kit 2.4.0 |
| thomas `:5300` → `127.0.0.1` | ⏳ **仍属 thomas-core 代码改动**；编排只 warn |
| 支付 / mock | 冻结，见 followup |

建议下一刀：`verify_only=true` 干跑 → 确认 sync-kit 后 kit=2.4.0；thomas 回环另开核仓 PR。

---

### 2026-12-14 发布后置只读门禁（L0/L7）

| 项 | 状态 |
|---|---|
| `conformance` job | ✅ 挂在 `deploy-all.yml` 末尾（`needs: [preflight, verify]`、`always()`、`preflight` 必须 success 才跑、默认开） |
| 输入 | `conformance_gate`（bool）/ `conformance_tracks`（`cn` / `both`） |
| 本地等价 | `scripts/conformance-gate.sh`（`CONFORMANCE_DIR` 指向验收器仓） |
| 验收器改动 | conformance 仓：`${VAR:-默认值}` 插值、`--tracks`、`--prod`、`--print-config` |
| 实测 | 2026-12-14 `--only L0,L7 --prod --tracks cn` → PASS；106 `looma_sha=6a92b85`、`llm_provider=deepseek` |
| 域名迁移 | 2026-12-14：`api.genz.ltd` → `api.szbolent.com`（旧域名已无 A 记录），两仓默认值/文档已统一 |
| 待确认 | `api.szbolent.com` 当前 A 记录指向 **106.52.73.17**（境内轨）。**106 侧 443 已就绪**：`sites-enabled/api.szbolent.com.conf` → `sites-available/`（2026-11-16 起），腾讯云 TrustAsia DV，CN=`api.szbolent.com`，有效期 2026-11-16→2027-02-14，链验证通过，回环 `/health` 200。缺的不是 443，而是**这条 A 记录指向了境内机**（应指 SG）或 **SG 侧没有对应站点**——从本机测海外轨时 SNI=`api.szbolent.com` 会被本地出口重置（`curl: (35)`），属本地网络，不是 106 的故障 |
| 上线前 | ①`ORCH_TOKEN` 能读 `GenzLTD/conformance`；②conformance 先合进 main（job 取 `main`）；③`verify_only=true` 跑一次确认门禁绿 |

**边界**：门禁只证明"服务在 + 鉴权边界在"，不证明业务成功路径；L1–L6 仍只在联调态跑。
**不用改 expectation 变绿**：`manifest.tracks.expect` 是产品口径，改它等于把门禁改成橡皮图章。

---

### 2026-12-14 续（真 CI 两轮回归 + 两项口径收紧）

两仓都已进 `main`（conformance `a283e4d`、deploy-orchestrator `main`，本轮回归 head `5e76ebe`），并在真 CI 跑过三轮：`49233270955`（`verify_only=true`，门禁 12 PASS）、`49234047295`（全链路 6/6 绿，core `7288053`、looma `62cfa101`、kit 2.4.0 无漂移）、`49242542562`（全链路 + `restart_services=true`，6/6 绿，见下）。

| 项 | 状态 |
|---|---|
| CI-only bug：`conformance-gate.sh` 找 `../conformance` | ✅ 已修。`actions/checkout` 用 `path: conformance`，目录在 `$GITHUB_WORKSPACE` 里而不是同级；改为三级解析（`CONFORMANCE_DIR` → `../conformance` → `./conformance`），workflow 显式给 `CONFORMANCE_DIR` |
| 读窗口竞态：verify 取到旧 SHA | ✅ 已修。`/health` 改为**连续两次一致**才认（12 × 5s，最长 60s），未稳定 `STABLE_*=0` 由 CI 判红；SHA 对错仍归门禁判 |
| `BOARD=404` 只打印不断言 | ✅ 已定口径。80 的 `default_server` 是 `looma.conf`（`server_name _`），`/` 仅回环反代 `:5200`，其余 `return 404` → `404` = 未泄漏门户（预期）、`200` = 团队看板上线（仅回环）；`403`/`5xx`/`000` 判红。**实测两值都出现且都放行**：`07:22` 那次 `404`（旧进程，`/` 无路由），`49242542562` 是 `200`（新构建带看板，且预检 `08:16` 就已 `200`，换进程发生在两轮之间，不在 CI 里）——断言任一固定值都会误红 |
| `restart_services=true` 那条路 | ✅ 已验（`49242542562`）。`按需重启` 步 `systemctl restart` 三服务 + `sleep 5` 后 `is-active` 全 `active`；验收 `INACTIVE=(none)`、`STABLE_LOOMA=1`/`STABLE_CORE=1`、`WAIT_*=5s`（结论：阻塞式重启让 verify 看不到 `activating` 抖动，稳定等待只兜"CI 报成功但进程没换"那一档） |
| `thomas` 监听口径 | ✅ stack 对齐项 A 已落：`BIND=127.0.0.1:5300 127.0.0.1:5211 127.0.0.1:5200`，verify 不再打 `0.0.0.0:5300` warning |
| `conformance_tracks=both` | ⏳ 仍红且属预期，但**原因不是缺 443**（106 侧 443 已就绪，见上一表「待确认」行）：`api.szbolent.com` 的 A 指向境内 106，而海外轨期望 SG 的 `vultr / openai / qcc_configured=false / join_pin` 口径；实测 106 的 443 `/health` 返回 `looma / deepseek / qcc_configured=true / looma_sha_kind=deploy_tip`，两边口径不同源。要么把 A 改指 SG，要么显式重定义海外轨。不在验收器里放宽 |
| `api.szbolent.com` 站点归属 | ✅ 已收进套件：`infra/nginx/api.szbolent.com.conf.in`（v2.5）。端口/ACME 根/证书目录/日志格式占位符化，443 段与 80→443 跳转按「crt+key 在位」条件渲染；`/circle` 反代 `@GFCC_PORT@`。此前该文件只存在于 106 的 `/etc/nginx/sites-available/`，换机即丢 |
| Actions Node20 弃用告警 | ⏳ 3 仓 9 处（`checkout@v4` / `setup-python@v5` / `upload-artifact@v4`），现在只是 warning，到期会红 |

---

**原交接（2026-11-10）**：以下 5 项修复与真链路验证由 Mac 侧执行，Dell 侧不再跟进。

---

## 一、方案结论（已实证，不需要再讨论）

Looma 部署段**不需要先把 8 个提交合进 main**。

- `looma-zervi` 的 `deploy-106.yml` 在 Actions 注册表里是 `active`
- 它的 `push.branches` 只监听 `feat/core-selfcontained`
- 手动触发用 `--ref feat/core-selfcontained`，部署的是该分支头，与 main 无关
- 实证：run `42645153307`，`headSha=62cfa10`，结论 `success`

**合 main 只解决另一件事**：让 main 本身也能被选作 `workflow_dispatch` 的 ref。当前不需要。

### 三条禁令

1. **不要**为了消 `diverged` 把 main 上落后的 3 个提交并回 `feat/core-selfcontained`。它们是 `7f112dc`（merge PR#53）、`6f1fde2`（retire Tianyi mainland deploy）、`97b0606`（deploy-sg 注释），与部署段无关，且并回会触发一次真实部署。
2. **不要**从 main 触发 looma 部署。main 上没有 `deploy-106.yml`，且 main 头是 `6e3d329`，触发等于把线上回退。
3. **不要**在 `feat/core-selfcontained` 上推任何碰 `scripts/**` 或 `.github/workflows/**` 的提交做"试验"。`deploy-106.yml` 的 push 监听会直接向 106 发一版。

---

## 二、新仓已配好的五项

| 名称 | 类型 | 说明 |
|---|---|---|
| `DEPLOY106_HOST` | Variable | 与 `thomas-core` 同源读取 |
| `DEPLOY106_USER` | Variable | `ubuntu` |
| `DEPLOY106_SSH_KEY` | Secret | 本地 `~/.ssh/id_ed25519_newcloud`（注释 `gh-actions-looma-mainland-20261107`），实测可登 106 |
| `DEPLOY106_HOST_FINGERPRINT` | Secret | ECDSA `SHA256:BtFQ…ggtk`，与 106 实机 `ssh-keyscan` 一致 |
| `ORCH_TOKEN` | Secret | **临时**：`szpeter2026` 的 OAuth token（`repo`+`workflow`），跨仓读 actions 已实测可用 |

**待办**：`ORCH_TOKEN` 换成 fine-grained PAT，只授 `GenzLTD/thomas-core` 与 `GenzLTD/looma-zervi` 的 Actions read+write，避免 OAuth 授权失效后编排静默挂掉。

---

## 三、首次运行结果（run 42822485115）

触发：`gh workflow run deploy-all.yml -R GenzLTD/deploy-orchestrator -f verify_only=true`

| 段 | 结论 | 说明 |
|---|---|---|
| 体检 | ✅ success（7 步） | 配置齐全、SSH 用户 `ubuntu`、主机身份已钉（指纹锁 ECDSA） |
| 核 | skipped | `verify_only` 不部署 |
| 宿主 | skipped | 同上 |
| 基础设施 | skipped | 同上 |
| 验收 | ✅ success（5 步） | 见下表 |

### 线上实测值

| 项 | 值 |
|---|---|
| 未 active | `(none)` |
| looma sha | `62cfa10` |
| core sha | `35f0465` |
| 门户 | `200` |
| 信号队列 | `dlq:3,pending:2` |
| 回环绑定 | `127.0.0.1:5211` `127.0.0.1:5200` |
| 套件 verify | 宿主 `:5200` ok ✅ / 门户 200 ✅ / 核日志 `POST /v1/auth/wechat (400)` 已落到核 ✅ |

### 两条被降级的 warning（不会让 run 变红，但是真缺口）

1. `套件版本不一致：仓内 7676443b / 机器 40d9c09d` —— 机器上是 v2.1，仓里是 v2.3
2. `looma→gfcc 队列未清：dlq:3,pending:2` —— `missing_gfcc_secret`

---

## 四、交接待办（按顺序）

### 1. ~~把 106 上的套件升到 v2.3~~ ✅ 已完成（2026-11-10 22:14，Dell 侧）

原风险是：`infra` 段执行 `cd /home/ubuntu/106-deploy-kit && ./bootstrap.sh infra`，用的是**机器上那份 v2.1**，仓里的 v2.3 只参与比 sha。已处理：

| 项 | 结果 |
|---|---|
| `bootstrap.sh` | `40d9c09d…` → **`7676443b25c40515…`**，原文件备份为 `bootstrap.sh.bak-20261110-221427` |
| `tests/` | 已补到 `~/106-deploy-kit/tests/`（机器上原本没有） |
| selfcheck | **8/8 通过**（在 106 上，bash 5.1.16） |
| preflight | **exit 0**，三单元 + 三 drop-in 全部识别 |
| 模板一致性 | systemd / nginx / env-templates / snapshots **全部与仓内逐字节一致**（只有 `kit.conf.example` 示例文件不同，不影响执行） |
| 线上产物 | **零改动**（只换脚本，未跑 infra/secrets） |

验证证据：run `42832181952` 的体验段已打印 `套件版本不一致` warning 消失，验收段输出 `[bootstrap] === verify（v2.3.0）===`。

**这一步不用再做了。**

### 2. 改 infra 段：不再信机器上的脚本（可选，已缓解）

第 1 项做完后，机器上的脚本已与仓内一致，**当前不阻塞部署**。但这是靠手动同步维持的，下次改 `bootstrap.sh` 又会漂移。可选改进：infra 段执行前先用仓内 `infra/bootstrap.sh` 覆盖远端（加 `sha256sum` 比对，不一致才传）。需要改 `.github/workflows/deploy-all.yml` 并推一版 —— 只改编排仓，不碰项目仓。

### 3. 修断腿：looma → gfcc 信号

- 在 `106:/home/ubuntu/looma/.env` 补 `SIGNAL_INGEST_SECRET`（取 gfcc 那 64 字符）+ `GFCC_SIGNAL_INGEST_URL`
- 然后 `python3 replay_dlq.py` 重放 5 条
- 完成后重跑 `verify_only`，`OUTBOX` 应变为 `ok:N` 且无 dlq

### 4. 真链路验证（最后做，会真部署）

前三步完成后再跑全链，`restart_services` 必须显式打开：

```bash
gh workflow run deploy-all.yml -R GenzLTD/deploy-orchestrator \
  -f verify_only=false -f restart_services=true
```

预期：核 → 宿主 → 基础设施 → 验收 四段全绿；looma 段会 `dispatch --ref feat/core-selfcontained`，**这是一次真实部署**。

---

## 五、悬着的状态（需要决策，不属本次交接执行范围）

`LOOMA=62cfa10` 说明 106 上跑的是那 8 个提交构建的版本，而 `main` 头仍是 `6e3d329`。**代码已在生产跑，主线里没有**。短期无碍（部署走分支 ref），长期隐患：任何人从 main 触发部署会把线上回退。是否合 main 另行决策，**不要为消 diverged 而合**。

---

## 六、关于"首次 dispatch 失败"——不是配额问题

曾出现 job `steps=0`、`runner` 空、4 秒失败，容易被误判成 Actions 配额耗尽。**实测不是**：

| run | 情形 | attempt 1 | attempt 2 |
|---|---|---|---|
| `42822485115` | 仓创建后 6 分钟触发 | failure（steps=0） | **success** |
| `42829779973` | 改 visibility 后 1 分钟触发 | failure（steps=0） | **success** |
| `42832181952` | 仓稳定后触发 | **success（一次过）** | — |

规律：仓库**刚创建**或**刚改可见性**之后的首次 dispatch 会瞬时调度失败，重跑或等几分钟即恢复。看到 `steps=0` 不要先怀疑代码或配额，先重跑一次。

配额数据仅作参考：11 月 Actions Linux 用量 2347 分钟，Free 组织额度 2000 分钟，但 Linux 单价 $0.008 分钟、`netAmount` 为 0，未构成阻断——上面的实测已经证伪了"配额锁死"。

---

## 七、当前可部署状态（**2026-12-12 复核，推翻 11 月的「幂等」结论**）

2026-12-12 在 106 上用 `/health` 的 `git_commit` 实测：

| 组件 | 线上实际 | 编排/钉版原值 | 结论 |
|---|---|---|---|
| looma | `f920b96f`（main 头，12-12 07:41） | 钉 `61a99245`；workflow 默认 ref `feat/core-selfcontained`=`62cfa10`（11-09） | **默认参数跑 = 生产回退 33 提交 / 105 文件** |
| thomas | `72880537`（main 头，12-07） | 钉 `c2e854ce` | 钉版过期 9 提交；默认 `core_ref=main` 恰好等于线上，属幂等 |

looma 的 `main` 现在有 `push: [main] + paths: backend/**` 自动部署（今天 03:52/05:55/07:16/07:41 四次 push 均 success），**代码已在线上，不需要再走编排**。

### 三条禁令（替代原来的「按默认参数触发即为真部署」）

1. **不要**再按默认参数触发 `deploy-all.yml`——`looma_ref` 默认值指向 11 月分支，会回退生产。
2. 真要跑编排，必须显式 `-f looma_ref=main`；`skip_core` 按需（thomas 已等于 main 头，跳过可缩小面）。
3. **不要**用 `run_infra=false` 换重启——`restart_services` 挂在 infra job 里，`run_infra=false` 会连重启一起跳过，新代码不进进程。

### 招聘会（jobfair）开关

jobfair 的 8 组蓝图由 `looma.env` 的 `JOBFAIR_ENABLED` 门控（`app.py` 里 `if app.config.get("JOBFAIR_ENABLED")` 才注册）。默认 `false` 时全部 404，代码在场也像「未部署」。模板已补该键，见 `infra/env-templates/looma.env.example`。

内测期已知限制：短信无供应商许可，`send-code` 只入库 + 打日志，生产不回 `dev_code`；真机自测从 `sms_code_sessions` 的 sha256 反解 6 位码（已实测可行）。

```bash
# 只验收不部署（唯一安全的默认用法）
gh workflow run deploy-all.yml -R GenzLTD/deploy-orchestrator -f verify_only=true

# 真要部署 looma（会真换版本，先确认线上 sha 与目标 ref 一致）
gh workflow run deploy-all.yml -R GenzLTD/deploy-orchestrator \
  -f looma_ref=main -f skip_core=true -f restart_services=true
```

