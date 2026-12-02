# TavernGeminiKit — SillyTavern × GemLatch × Gemini 跨平台套件（Windows & Android Termux）

将本地 **SillyTavern（酒馆）** 通过 **GemLatch**（Rust 本地 MCP 网关）安全接入 **Gemini Connected Apps** 的双平台工具箱，同时支持 **Windows 桌面端隔离沙盒角色卡桥接测试** 与 **Android Termux + ngrok 静态域名长期直连热改预设/世界书**。

---

## 两种工作模式一览

| 维度 | 模式一：Windows 角色卡桥接测试包（根目录原版） | 模式二：Android Termux 直连改卡套件（`termux/` 目录） |
| :--- | :--- | :--- |
| **适用系统** | Windows 10 / 11 (x64) | Android + Termux (ARM64 / x86_64) |
| **核心用途** | 隔离测试窗口运行酒馆，由 Gemini 通过文件队列亲自扮演角色回消息、验收世界书/EJS 模板与工具触发 | 直接挂载 `SillyTavern/data/default-user`，让 Gemini 无损精调大型预设、重构世界书、写正则与热补丁 |
| **公网穿透** | 内置 `cloudflared.exe` 一键临时快速隧道 | `ngrok` 永久免费静态域名 + `termux-chroot`（兼容手机 VPN，绑一次终身免改链接） |
| **安全边界** | 仅挂载 `session/shared` 交换队列，不影响原酒馆配置与存档 | 8 工具安全模式（禁用 `shell_exec`），局部 `safe_patch` + `rollback_last` 快照回滚 |

---

## 仓库目录结构

```text
TavernGeminiKit/
├── 01 启动测试酒馆.vbs ~ 06 重新选择酒馆.vbs  # [Windows] 一键图形化操作入口
├── 备用启动菜单.cmd                           # [Windows] 命令行交互菜单
├── 先看我.txt                                 # [Windows] 详细使用与排障说明
├── Gemini开场词.txt                           # [Windows] 队列桥接测试专用开场提示词
├── app/                                       # [Windows] PowerShell 启动器与 Node 文件队列桥接服务
│   ├── launch.ps1
│   ├── bridge.cjs
│   ├── prepare.cjs
│   └── verify.cjs
├── assets/                                    # [Windows] 内置测试卡、世界书与酒馆桥接测试前端扩展
│   ├── TestCard.json
│   ├── BridgeRoomBook.json
│   └── bridge-assistant/
├── gateway/                                   # [Windows] 预编译网关、白名单与开源许可声明
│   ├── gemlatch.exe                           # 全量包内置（Lite 网页直传版省略此文件）
│   ├── cloudflared.exe                        # 全量包内置（Lite 网页直传版省略此文件）
│   ├── allowlist.toml
│   ├── LICENSE-GemLatch.txt
│   ├── LICENSE-cloudflared.txt
│   └── NOTICE.txt
├── termux/                                    # [Android Termux] 手机端固定域名直连与预设热改套件
│   ├── config/
│   │   ├── config.env.example                 # 路径、端口与 ngrok 静态域名模板
│   │   └── allowlist.example.toml             # 最小只读白名单配置
│   ├── scripts/
│   │   ├── install_ngrok_termux.sh            # 自动识别架构安装 ngrok 并写入 Token
│   │   ├── start_gemlatch.sh                  # 启动 8 工具安全模式并打印绑定地址
│   │   ├── start_tunnel.sh                    # 开启唤醒锁并启动 ngrok 静态域名隧道
│   │   ├── start_all_background.sh            # 单窗口一键后台启动
│   │   ├── stop_all.sh                        # 一键停止服务并释放唤醒锁
│   │   └── clean_st_presets.sh                # 带回收站保护的酒馆冗余预设清理脚本
│   ├── prompts/
│   │   └── gemini_anti_truncation_prompt.md   # 防截断、防网页端空回专用开场指令
│   └── docs/
│       └── TERMUX_ARCHITECTURE_AND_TIPS.md    # 移动端 VPN 穿透选型对比与防缓存覆盖指南
├── .gitignore                                 # 自动排除 session/、secret.key、config.env 等敏感数据
└── LICENSE                                    # MIT License
```

---

## 快速开始（Windows 桌面端）

1. 确保本机已有可正常启动的桌面版 **SillyTavern** 与 **Node.js**。本仓库即全量包，`gateway/gemlatch.exe` 与 `gateway/cloudflared.exe` 已内置；若使用 Lite 网页直传版，请从 Releases 页下载全量包，或把这两个 exe 补回 `gateway/` 目录。
2. 双击 **`01 启动测试酒馆.vbs`**（或运行 `备用启动菜单.cmd`），浏览器会自动打开独立的 `tavern-bridge.localhost` 测试窗口。
3. 双击 **`02 连接 Gemini 或复制地址.vbs`**，脚本会自动完成公网 MCP 握手并将完整连接地址复制到剪贴板。
4. 在 Gemini 网页端添加该 MCP 服务器 URL，回到测试酒馆点击右下角 **「桥接测试」→「用测试卡发一条」**，随后将 `Gemini开场词.txt` 发给 Gemini 即可完成端到端角色卡测试与 `.jsonl` 落盘验收。
5. 详细细节请参阅根目录下的 **`先看我.txt`**。

---

## 快速开始（Android Termux 移动端）

### 1. 准备本地 GemLatch 与 ngrok 静态域名（仅需一次）
- 在 Termux 编译好 `~/gemlatch`（`cargo build --release`）。
- 登录 [ngrok Dashboard](https://dashboard.ngrok.com/) 复制 **Authtoken**，并在 **Domains** 页面免费领取一个永久专属静态域名（如 `xxx-xxx.ngrok-free.dev`）。

### 2. 初始化配置与隧道环境
```bash
cp termux/config/config.env.example termux/config/config.env
nano termux/config/config.env   # 填入你的 NGROK_DOMAIN

bash termux/scripts/install_ngrok_termux.sh
```

### 3. 启动并绑定 Gemini（永久免换链接）
```bash
# 单窗口一键启动（后台运行 GemLatch + 前台显示 ngrok 隧道）
bash termux/scripts/start_all_background.sh
```
首次绑定时，复制 `termux/logs/gemlatch.log`（或分屏运行 `bash termux/scripts/start_gemlatch.sh`）打印出的 `https://<你的固定域名>/mcp/<43位密钥>` 填入 Gemini **Connected Apps**，识别出 **8 个工具**后点击 Connect。后续每次新建对话，发送 `termux/prompts/gemini_anti_truncation_prompt.md` 中的防截断指令即可安全读写预设与世界书。

---

## 安全与第三方许可说明

- **严禁提交运行时私钥**：`.gitignore` 已默认忽略 Windows 端的 `session/` 目录及 Termux 端的 `secret.key`、`termux/config/config.env`。完整 MCP 地址等同于工作区访问口令，切勿公开泄露。
- **第三方组件声明**：
  - **GemLatch**：Copyright (c) 2026 DicSeek，采用 MIT License（详见 `gateway/LICENSE-GemLatch.txt`）。
  - **cloudflared**：Cloudflare，采用 Apache License 2.0（详见 `gateway/LICENSE-cloudflared.txt`）。
