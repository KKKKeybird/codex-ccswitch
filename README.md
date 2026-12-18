# Codex + 官方 CC Switch 双容器部署（试验版）

调查日期：2026-12-18。适合飞牛 NAS / Debian / Ubuntu 的 AMD64 Docker 主机。
**这是经过上游源码核查的可部署候选方案，不是已完成端到端实测的成品。** 不承诺手机端第三方模型或额度耗尽后的跨模型发送必定可用。

## 1. 设计

```
手机官方 ChatGPT ── OpenAI Remote Control ── codex 容器
                                              │ 模型请求
                                              ▼
                               http://ccswitch:15721/v1
                                      ccswitch 容器
                                        ├── OpenAI Official（默认）
                                        ├── CLIProxyAPI（第三方接口）
                                        └── DeepSeek / 其他供应商

两个容器共享 /home/codex/.codex（同一个宿主机目录）
CC Switch 独占自己的 HOME（含 .cc-switch、XDG 配置、VNC 密码）
Codex 独占 /workspace（任务工作区）
```

- Codex 采用 icoretech/codex-docker 的原版二进制封装，不 fork Codex。上游最新稳定版 0.179.0；本方案默认使用已核实公开发布镜像的 0.178.0。镜像仓库 main Dockerfile 已推进到 0.179.0，确认新镜像发布再切换。
- CC Switch v4.0.56 官方 Linux .deb，按 CPU 架构下载，经 GitHub Release asset SHA256 校验；仅封装 Xvfb、Openbox、x11vnc、noVNC、D-Bus，不修改 CC Switch 代码。升级时更新版本并重新 build。
- v4.0.56 已实现独立 Connection address（连接地址），不需要 network_mode: service:...、host networking 或第三个共享网络容器。Docker 默认项目 bridge 支持服务 DNS；CC Switch 监听 0.0.0.0，但 **15721 不映射到宿主机**。
- 同 UID/GID 1000、相同绝对路径，保证 CC Switch 生成的 catalog 引用以及 JSONL / SQLite 路径一致。CC Switch 不依赖 CODEX_HOME 来查目录；使用默认 home。
- OpenAI 远控认证与模型路由分离：不替换远控 backend、不设置 chatgpt_base_url、不修改 auth.json、不注入 OPENAI_API_KEY 到 Codex。第三方 key 只填进 CC Switch。
- 共享 auth.json 意味着 CC Switch 是可信软件，并非严格权限隔离。不要装未知分支/插件，不向不可信容器开放代理。
- 默认保持 Docker/Codex 自身沙箱和审批，不使用 privileged、docker.sock、host PID、全 NAS 挂载。Docker 中 bubblewrap 是否可用须实测；若失败先定位宿主机 user namespaces/seccomp/AppArmor，不盲目关闭安全保护。
- noVNC 只映射宿主机 loopback、仍使用 VNC 密码（传统 VNC 认证强度有限，最多 8 字符有效），仅通过可信 SSH 隧道访问；不要暴露 6080 或 15721 到公网。不要在 noVNC URL 中放密码。
- 镜像是最小开发环境，缺少 Python、Node、编译工具时，可在 Codex 镜像上 FROM 已验证版本另建工具链层；不要靠交互 apt 安装维持更新后的环境。
- 两个容器可以独立重建，不代表不中断推理。CC Switch 退出会断开请求且可能暂时写回直连；待任务结束后操作。

## 2. 首次安装（先验证官方远控，再开启聚合）

解压后 cd 到本目录。宿主机需 Docker Compose v2，并能访问 GHCR、OpenAI 官方服务与配置的供应商。

GitHub Actions 每天检查两次 CC Switch 的上游稳定版，按 GitHub Release 提供的 SHA-256 校验 AMD64 安装包，发布版本标签 `ccswitch-v<版本>` 和滚动标签 `ccswitch-latest`。默认 Compose 固定使用已选定的版本。需要跟随最新镜像时，将 `.env` 中的 `CCSWITCH_IMAGE` 设为 `ghcr.io/kkkkeybird/codex-ccswitch:ccswitch-latest`，再按更新步骤拉取和重建。

```sh
./prepare.sh
# 若 NAS 当前 uid 不是 1000 或目录所有权不对，执行：
sudo chown -R 1000:1000 data/codex data/ccswitch-home workspace
sudo chmod 700 data/codex data/ccswitch-home data/ccswitch-home/.vnc
docker compose config -q
docker compose pull codex
docker compose pull ccswitch
```

如果宿主机登录用户不是 1000，需要用能读写这些目录的授权用户处理备份或导入。不要对 NAS 根目录 chown。SQLite 目录放 NAS 本地文件系统，而非 SMB/NFS 网络挂载。保持 .env、data、workspace、backups 私有。

在 Codex 尚未运行、CC Switch 未接管时完成官方登录。这里显式覆盖启动入口，因为 Compose 中默认入口是守护启动脚本。

```sh
docker compose run --rm --no-deps --entrypoint codex-bootstrap codex device-auth
docker compose run --rm --no-deps --entrypoint codex codex login status
WAIT_FOR_PROXY=0 docker compose up -d --no-deps codex
docker compose logs --tail=60 codex
docker compose exec codex codex remote-control pair
```

按 CLI 给出的链接/配对码在同一 ChatGPT 账号的手机 App 中配对（可能需要设备授权，或手机账号已开放 Remote Control）。不需要公开 websocket 端口。不要分享短时配对码、登录码或日志中的隐私信息。

手机新建 /workspace 中的测试任务：确认能发送、执行只读命令、接收审批、断线重连、续聊；如果失败先停在这一步，不引入 CC Switch。Linux CLI 远控仍是实验性功能；官方 App 的可用性依赖平台、账号及服务端。

任务完成后：
```sh
docker compose stop codex
docker compose run --rm --no-deps --entrypoint x11vnc ccswitch -storepasswd /home/codex/.vnc/passwd
docker compose up -d ccswitch
docker compose logs --tail=60 ccswitch
```

在自己电脑运行（替换 NAS 地址和 SSH 用户）：
```sh
ssh -N -L 6080:127.0.0.1:6080 USER@NAS_IP
```
打开 http://127.0.0.1:6080/vnc.html ，输入 VNC 密码。可在可信局域网或 Tailscale 上 SSH；不建议将 VNC 端口暴露到 LAN。

CC Switch 原生 GUI 里操作：
1. 设置 → 应用配置 → Codex，确认目录为 /home/codex/.codex；开启「保留官方登录」。
2. 设置 → 本地路由 → 服务，监听地址 0.0.0.0，端口 15721，**连接地址填 ccswitch（仅主机名，不要写 http 或端口）**。保存。端口不公开。
3. Codex 页面添加 OpenAI Official 与自己授权使用的第三方供应商。官方为默认；其余添加到聚合成员，每家配置真实模型 ID、上游 API 格式、能力和上下文窗口。CLIProxyAPI 在其他机器时填实际可达地址，不能填 Codex 容器的 localhost。
4. 实际点击「切换到聚合」而不是只点聚合标签。保留官方登录，暂停官方登录保持关闭，默认保留官方额度保护。
5. 初步先不开会话合一，测试聚合+官方远控（此时带官方登录的聚合一般保持 openai provider 桶）。
6. 确认 .env 中 WAIT_FOR_PROXY=1，重建 Codex：
   ```sh
   docker compose up -d --force-recreate codex
   docker compose logs --tail=60 codex
   ./check.sh
   ```
7. 在同一账号手机端重新连接（必要时重新配对），测试官方及第三方模型。CLI 也可 `docker compose exec codex codex` 后通过 /model 查看，CLI 应连接共享 daemon，不要使用 --no-daemon 启动并行独立会话。
8. 确认 CC Switch 记录显示请求实际流向所选供应商，而不只是模型名显示正确。测试无敏感内容，第三方模型会收到所需的提示、历史与工具输出。
9. 再实施下一节的会话迁移。

WAIT_FOR_PROXY=1 是基本冷启动防护：代理 TCP 可达且 config.toml 已指向 ccswitch、catalog 非空后再启动远控。它不是完整功能健康检查；不检测模型调用、不确认实际路由生效、也不能完全消除启动竞争。若配置格式在新版本变化、启动卡住，检查 GUI 状态和生成配置路径，不要直接禁用检查上线。临时回到官方直连时把它改回 0 并重建。Docker 自动重启两服务不保证顺序，检查日志。

## 3. 会话合一迁移（不要手工改 SQLite）

确认所有任务已结束，做完整备份：
```sh
./backup.sh
docker compose up -d ccswitch
```
如需读取 1000 UID 私有目录，以授权用户执行备份脚本；脚本会停止两个容器，保留停机状态。

在 CC Switch 里开启「统一 Codex 会话历史」，如需导入现有官方会话，同时选迁移已有历史；等待迁移提示完成。保持聚合模式及官方认证；不启用暂停官方登录。此时预期统一使用 custom provider ID，而原先 openai 记录迁入 custom。官方镜像 provider 仍需 ChatGPT auth。具体 config 由 CC Switch 生成，勿照抄一份手工 TOML 覆盖它。

源码 `codex_history_migration.rs` 使用 SQLite Backup 与 JSONL + state DB 迁移，备份位置在 ~/.cc-switch/backups/；不是仅修改一个 config.toml。它可能在后续 CC Switch 启动时再次迁移新出现的官方会话。避免多容器/宿主机其他 Codex 同时写共享状态。迁移使用上游提供的机制，但仍安排离线窗口。

```sh
docker compose up -d codex
./check.sh
```
手机确认旧会话可见、可以发送新一轮，并在同一 thread 中分别选官方和第三方，再切回官方；不仅看会话列表，必须实际续聊。加密推理、压缩上下文、工具调用历史仍可能导致跨供应商失败。CC Switch 有协议转换、推理桥接等兼容机制，但无法保证任意后端的私有加密内容跨供应商有效。不要手工删 encrypted_content 或强改数据库。新建会话携带必要摘要是安全退路。

## 4. 运营与更新

每次操作前确认手机任务全部结束；先备份（包括共享历史、认证、CC Switch DB、配置和 .env；workspace 单独备份）。
推荐工作流：
- `./backup.sh` 冷备份，停止双方。
- 仅升级 Codex：修改 .env 的 CODEX_IMAGE 为确认已发布的版本；`docker compose pull codex`。先启动原 CC Switch，确认聚合恢复，再 `docker compose up -d codex`。CC Switch 镜像不变。
- 仅升级 CC Switch：修改 .env 的 CCSWITCH_IMAGE；`docker compose pull ccswitch`，`docker compose up -d ccswitch`；等聚合恢复、任何自动迁移完成后 `docker compose up -d codex`。Codex 镜像不变。
- 仅添加/删除聚合模型：先停 Codex，再在 CC Switch 修改，确认配置及目录更新，启动 Codex。不要在 GUI 内点“重启 Codex daemon”，它与实际 Codex 服务分属不同容器、PID namespace。
- 已加载目录中选择另一模型：通常不用重新启动；验证手机 picker 实际支持。路由模式的供应商热切换不等同于聚合目录热加载。
- 独立更新在技术上可 `docker compose up -d --no-deps codex` 或 `docker compose up -d --no-deps ccswitch`；但因为共享文件与可能的自动历史迁移，不建议在另一方有任务时热重建。
- 不在容器中点击内置更新，不使用自动无测试滚动更新；以 Compose 版本为准。
- CC Switch 正常退出时可能还原 Codex 直连配置，重启恢复接管。再次确认聚合状态；若模型目录或配置变化，重启 Codex。
- 回退：停双方，保留当前失败状态的独立备份，再恢复升级前整套 data + .env 到空目录（不要混合新旧 SQLite/WAL、认证与 rollout），恢复权限，并先起 CC Switch 再起 Codex。备份过期 OAuth 可能需要重新官方登录。不要把备份发给他人或提交 Git。

## 5. 证据、已知边界和验收

| 能力 | 当前证据 | 本部署验收 |
|---|---|---|
| 官方 CLI Remote Control Linux | OpenAI 贡献者确认、Linux/iOS/Android 社区复现 | 配对、重连、审批、任务恢复待测 |
| Codex 容器包装 | 镜像 Dockerfile 和 compose 示例支持 remote-control start | 镜像取用 / 容器运行待测 |
| 原版 CC Switch 聚合 | v4.0.56 源码、官方文档、模型前缀 | .deb 安装、GUI 及代理待测 |
| Docker 服务名地址 | v4.0.56 commands/proxy.rs 与 browser_guard.rs 支持 | 验证 config 生成、TCP 及真实请求 |
| 官方 OAuth 保留 | 官方文档确认路由/聚合保留，源码区分登录与 API key | 测试切换及 token 刷新、远控保留 |
| 历史合一 | 上游 migration 对 JSONL 和 SQLite 执行备份与迁移 | 旧会话跨模型续聊待测 |
| 手机模型列表 | app-server 有 model/list，支持 provider selector | 官方手机是否展示完整第三方目录未证实 |
| 官方余额用完后仍使用第三方 | 上游记录客户端锁发送按钮/模型列表 | **不能承诺**，暂停官方登录与远控存在冲突 |
| 跨供应商工具/压缩 | 上游有 reasoning_bridge、codex_compaction | 400、加密历史、工具恢复待测 |
| 自动故障转移 | 官方文档明确聚合不做 failover | 如需要由自己的第三方网关合理调度 |
| 独立升级 | Compose 无网络命名空间依赖 | 两种升级各做一次，并检查配对与历史 |

最关键的冲突：Codex Remote Control auth.rs 要求 ChatGPT backend auth 和 account id，API key 不能替代；CC Switch 的暂停官方登录会让 Codex 不使用官方认证。就算 auth.json 文件尚在，也不能推导远控一定可用。官方客户端在订阅额度耗尽时可能在请求抵达代理前就禁止发送。这是产品限制，不能靠 Compose 解决；保持暂停关闭，只在官方允许的使用范围内使用。若手机不显示第三方模型，CLI /model 可作为诊断和备用操作方式，不承诺手机无缝切换。不要修改远控认证、伪造额度或绕过服务端限制。

建议实际验收表（均未跑）：
- A：纯官方登录；手机配对成功；发送、审批、只读任务、两端恢复同一 thread。
- B：聚合（未合一）；官方请求与两个第三方各一轮；手机/CLI picker、CC Switch 用量记录相符。
- C：合一迁移；先备份、停 Codex、迁移；原官方和原第三方各一会话可见且续聊；同 thread 官方→第三方→官方。
- D：工具测试（创建无害文件、读回、删除测试文件），长上下文压缩测试（注意消耗）；跨模型子 agent 先使用官方 CC Switch 默认经典工具策略，必要时同供应商。
- E：重启 NAS；等待两容器启动、聚合态恢复、手机重连，无需重新授权或按需重配；完成 Codex 单独更新和 CC Switch 单独更新的演练。
- F：若官方额度自然耗尽观察客户端提示，不尝试绕过限制；记录此时远控是否保留。
- G：安全检查：宿主机端口仅 loopback 6080，15721/5900/4500 无发布；不要从第三方页面访问 proxy；检查测试上游没有收到官方 bearer token 或 account-id。只通过脱敏日志和可信上游确认，永不输出真实凭据。

## 6. 上游证据链接

- Codex 最新 release：https://github.com/openai/codex/releases/tag/rust-v0.179.0
- Codex daemon lifecycle：https://github.com/openai/codex/blob/main/codex-rs/app-server-daemon/README.md
- Remote Control auth 源码（检索时 main 49dad74）：https://github.com/openai/codex/blob/49dad74aec68465a50ba7e15f0ed85ee939e1112/codex-rs/app-server-transport/src/transport/remote_control/auth.rs
- App server model/list：https://github.com/openai/codex/blob/main/codex-rs/app-server/README.md
- OpenAI 工程师确认 CLI 远控：https://github.com/openai/codex/issues/61627
- Linux/mobile 社区实测与限制：https://github.com/openai/codex/issues/38115
- 实际镜像：https://github.com/icoretech/codex-docker/pkgs/container/codex-docker
- 镜像 Dockerfile / 入口：https://github.com/icoretech/codex-docker/blob/main/Dockerfile 、https://github.com/icoretech/codex-docker/blob/main/scripts/docker-entrypoint.sh
- CC Switch 版本及 .deb：https://github.com/farion1231/cc-switch/releases/tag/v4.0.56
- 连接地址源码：https://github.com/farion1231/cc-switch/blob/v4.0.56/src-tauri/src/commands/proxy.rs
- 私有代理 browser guard：https://github.com/farion1231/cc-switch/blob/v4.0.56/src-tauri/src/proxy/browser_guard.rs
- 会话迁移源码：https://github.com/farion1231/cc-switch/blob/v4.0.56/src-tauri/src/codex_history_migration.rs
- 官方配置说明：https://github.com/farion1231/cc-switch/blob/v4.0.56/docs/user-manual/en/4-proxy/4.1-service.md
- 聚合说明：https://github.com/farion1231/cc-switch/blob/v4.0.56/docs/user-manual/en/4-proxy/4.6-aggregation.md
- 认证及历史限制：https://github.com/farion1231/cc-switch/blob/main/docs/release-notes/v4.0.28-en.md
- 官方 headless 请求仍开放：https://github.com/farion1231/cc-switch/issues/7658
- 其他镜像：Laliet/cc-switch-web、zuoliangyu/cc-switch-web、SaladDay/cc-switch-cli 是不同移植实现；未确认精准同步 v4.0.56 聚合、登录保留和迁移。因此不选作基准版本，而是复用官方桌面 .deb。

AMD64 镜像已经通过 GitHub Actions 构建并发布。账号授权、远控配对及跨供应商请求仍需在部署后验证。
