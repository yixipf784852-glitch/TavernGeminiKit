# TavernGeminiKit

通过 GemLatch 把本地 SillyTavern（酒馆）的数据目录接入网页版 Gemini 的自定义 MCP，让 Gemini 直接查看和修改预设、世界书、聊天记录和美化配置。

> 仓库地址：https://github.com/yixipf784852-glitch/TavernGeminiKit
> Windows 完整包下载（含 `.exe`）：https://github.com/yixipf784852-glitch/TavernGeminiKit/releases
> 支持平台：Android（Termux，直接修改本地酒馆）/ Windows 10、11（独立沙盒测卡，或直接修改本地酒馆）

> **给 AI 助手的说明**
> 如果用户把本仓库或本文件发给你，请你协助安装：不要一次性贴出全文。先问用户用的是安卓 Termux 还是 Windows，以及 Gemini 网页端左下角齿轮菜单里有没有 `</> Developer Mode`。然后按本文的章节一次只讲一步，给出可以直接复制的命令，等用户确认结果后再继续。最后把第五章的开场词和“改完必须刷新酒馆网页”这条规则交给用户。

---

## 一、功能

GemLatch 是一个用 Rust 编写的本地 MCP 网关。它把酒馆的 `default-user` 目录挂载给网页版 Gemini，之后你用自然语言提需求，Gemini 通过工具读写文件。

1. **清理目录**：盘点 `OpenAI Settings/`、`worlds/`、`characters/` 里的旧预设、重复副本、误放的脚本和冲突插件，生成带 `--` 保护的移入回收站命令，减少旧内容对上下文的干扰。
2. **检查填表数据**：支持 TavernDB / ACU / MVU。读取最新的 `.jsonl` 聊天楼层和数据库模板，找出漏填字段、格式错误和数值异常并修复，也可以按要求精简、重构整套表结构。
3. **修改界面**：编写 CSS（宽屏、护眼配色、可折叠状态栏等）和局部 / 全局正则，直接写入配置文件，刷新网页后生效。
4. **局部修改大型预设和世界书**：按“`code_search` 搜行号 → `batch_read` 分段读取 → `safe_patch` 局部替换”的顺序操作，不会超出单次输出上限。破限词和敏感设定通过工具参数直接写入文件，不在聊天框里复述，可以减少网页端中断回复和空回。
5. **排查报错、修改存档**：遇到空回、正则失效、某楼变量写错时，让 Gemini 读配置和聊天记录定位问题并修复。每次修改都会自动保存快照，用 `rollback_last` 可以撤销上一次修改。
6. **Windows 沙盒测卡**：双击脚本打开与原酒馆隔离的测试窗口，不改动原酒馆的设置和存档。Gemini 会扮演角色回复，用来检查世界书触发和 EJS 模板。

---

## 二、前置准备（只需一次）

### 准备 1：打开 Gemini 的 `</> Developer Mode`

需要一个能使用自定义 MCP 的 Gemini 网页版账号。绑定 MCP 的谷歌账号，必须和你平时用 Gemini 的是同一个账号。推荐使用 Pro 及以上订阅（如 Ultra）的账号；没有订阅时，Gemini 能用的模型能力较弱，改卡效果会差很多。

左下角齿轮菜单里没有 Developer Mode 时，按下面的顺序检查：

1. 代理切到干净的美国（US）节点，避开香港、台湾等受限节点。
2. 打开 `https://myaccount.google.com/language`，把谷歌账号的首选语言改成 `English (United States)`。
3. 打开 `https://gemini.google.com`。浏览器提示翻译成中文时不要翻译，保持英文页面并刷新。
4. 打开开发者面板：
   - 手机浏览器先在右上角菜单 `⋮` 里勾选「桌面版网站（Desktop site）」，显示完整的左右分栏。
   - 点页面左下角账号名旁边的齿轮图标，再点菜单里的 `</> Developer Mode`，右侧滑出 MCP 面板即可。部分账号要从左上角菜单 → `Settings & help` → `Connected Apps` 进入。

### 准备 2：申请 ngrok 免费固定域名

手机端推荐用 ngrok 固定域名。安卓开着 VPN（Fake-IP 模式）时，其他几种隧道都有问题：

- `cloudflared` 临时隧道容易出现 DNS SRV 解析错误，生成的地址无法访问；
- `Pinggy` 免费版每 60 分钟断线一次，地址会变；
- `Serveo` 的 SSH 流量容易被代理节点重置（`Connection reset by peer`），免费版还带拦截警告页。

ngrok 走标准 TLS 443 端口，可以穿过手机 VPN，免费账号还带 1 个固定域名。在 Gemini 里绑定一次后，以后重开 Termux 不用再换地址。

申请步骤：

1. 打开 `https://dashboard.ngrok.com/`，点 `Sign up with Google`，用谷歌账号登录。
2. 复制认证令牌（Authtoken）：打开 `https://dashboard.ngrok.com/get-started/your-authtoken`，点 `Copy`，保存好备用。
3. 领取固定域名：打开 `https://dashboard.ngrok.com/domains`。
   - 列表里已经有域名就直接复制；列表为空时，点右上角的 `+ New Domain`（或 `Create Domain`）免费生成一个。
   - 复制后缀为 `.ngrok-free.dev` 或 `.ngrok-free.app` 的域名，形如 `xxx-xxx-xxx.ngrok-free.dev`。

注意：

- 要复制的是分配给你的域名，不是浏览器地址栏里的 `dashboard.ngrok.com/domains`。
- 之后往配置文件里填域名时，只填域名本身，前面不带 `https://`，后面不带 `/`。

免费额度：ngrok 免费版每个账单月重置 20,000 次 HTTP 请求和 1 GB 流量，固定域名挂着在线不计时长。改预设和世界书都是纯文本，一下午大约几十次请求、几百 KB。超出额度后当月暂停转发，不会产生欠费。新账号显示的 `$5 remaining` 是额外赠送的体验额度，用完或过期后，每月的免费额度照常刷新。

---

## 三、部署（按设备二选一）

### 路线 A：安卓 Termux（推荐）

#### 第 0 步：确认酒馆和 GemLatch

1. 确认 Termux 里已经装好酒馆，默认用户目录是 `~/SillyTavern/data/default-user`。路径不同的话，稍后在配置文件里改 `ST_USER_DIR`。
2. 检查 GemLatch 是否已经编译：

   ```bash
   ls -lh ~/gemlatch/target/release/gemlatch
   ```

   - 文件存在，直接进入第 1 步。
   - 还没编译的话，先准备好 GemLatch 的 Rust 源码目录（如 `~/gemlatch`），安装工具链后编译一次：

     ```bash
     pkg update -y
     pkg install rust git clang make pkg-config openssl -y
     cd ~/gemlatch && cargo build --release
     ```

#### 第 1 步：拉取套件，填写固定域名（只需一次）

在 Termux 里依次运行：

```bash
pkg install git nano -y
git clone https://github.com/yixipf784852-glitch/TavernGeminiKit.git ~/TavernGeminiKit
cd ~/TavernGeminiKit

cp termux/config/config.env.example termux/config/config.env
nano termux/config/config.env
```

在编辑器里：

- 把 `NGROK_DOMAIN="your-static-domain.ngrok-free.dev"` 改成准备 2 领到的域名（不带 `https://`）。
- 检查 `GEMLATCH_DIR`（默认 `$HOME/gemlatch`）和 `ST_USER_DIR`（默认 `$HOME/SillyTavern/data/default-user`）是否和手机上的实际路径一致。
- 按 `Ctrl + O`、回车保存，再按 `Ctrl + X` 退出。

如果没有用 `git clone`，而是把压缩包下载到了手机的 Download 目录，可以用下面的命令解压出 `~/TavernGeminiKit`：

```bash
pkg install unzip -y && unzip -q ~/storage/downloads/TavernGeminiKit-CrossPlatform-Full-v2.zip -d ~
```

#### 第 2 步：安装 ngrok 并写入令牌（只需一次）

```bash
bash ~/TavernGeminiKit/termux/scripts/install_ngrok_termux.sh
```

- 脚本会安装 `curl`、`tar`、`proot`、`resolv-conf`（安卓系统缺少 `/etc/resolv.conf`，不装会连不上隧道），并按手机 CPU 架构把 `ngrok` 安装到 `$PREFIX/bin/ngrok`。
- 出现 `请粘贴你的 ngrok Authtoken` 时，粘贴准备 2 复制的令牌并回车。输入时屏幕不显示字符，这是正常的。
- 看到 `ngrok version 3.x.x` 就是安装成功。

#### 第 3 步：获取 MCP 地址，启动和关闭

1. **首次运行，获取完整 MCP 地址**：

   ```bash
   bash ~/TavernGeminiKit/termux/scripts/start_gemlatch.sh
   ```

   首次运行会自动在 `$GEMLATCH_DIR`（默认 `~/gemlatch`）下生成 43 位密钥 `secret.key` 和只读白名单 `allowlist.toml`。再运行一次，或查看终端顶部的横幅，复制打印出的完整地址：

   ```text
   https://你的固定域名.ngrok-free.dev/mcp/你的43位密钥
   ```

   复制好后按 `Ctrl + C` 停止。之后统一用下面的一键脚本启动。

2. **日常启动**：

   ```bash
   bash ~/TavernGeminiKit/termux/scripts/start_all_background.sh
   ```

   这个脚本会：
   - 开启 `termux-wake-lock` 唤醒锁，避免切到浏览器后 Termux 被系统断网或杀掉；
   - 在后台启动 7 工具模式的 GemLatch，日志写在 `termux/logs/gemlatch.log`；
   - 在前台通过 `termux-chroot` 启动固定域名隧道。屏幕出现绿色的 `Session Status   online` 就是启动成功。

3. **关闭**（不改卡时省电）：先按 `Ctrl + C` 退出前台隧道，再运行：

   ```bash
   bash ~/TavernGeminiKit/termux/scripts/stop_all.sh
   ```

   它会关闭后台网关并释放唤醒锁。

### 路线 B：Windows 10 / 11

本仓库即全量包，`gateway/gemlatch.exe` 和 `gateway/cloudflared.exe` 已内置，克隆下来就能用。只想拿压缩包的话，到 Releases 下载 23.4 MB 的 `TavernGeminiKit-CrossPlatform-Full-v2.zip`：

https://github.com/yixipf784852-glitch/TavernGeminiKit/releases

把完整包解压到任意有写入权限的目录（如 `D:\TavernGeminiKit`），`app`、`assets`、`gateway` 三个文件夹的相对位置不要改。电脑上需要已有能正常启动的桌面版 SillyTavern 和 Node.js。

#### 用法 1：隔离沙盒测卡

1. 双击 `01 启动测试酒馆.vbs`（系统禁用了 `.vbs` 时，双击 `备用启动菜单.cmd`，输入 `1` 回车）。脚本会找到本机的酒馆目录，在浏览器打开独立的 `tavern-bridge.localhost` 测试窗口，Cookie 和存档都与原酒馆隔离。
2. 本地自检（可选）：在测试酒馆右下角点「桥接测试」→「用测试卡发一条」，再依次双击 `03 本地试回一句.vbs` 和 `04 验收最近请求.vbs`，确认本地回路正常。
3. 双击 `02 连接 Gemini 或复制地址.vbs`。内置的网关和隧道完成 HTTPS 握手后，完整 MCP 地址会被复制到剪贴板。
4. 按第四章在 Gemini 里绑定这个地址。回到测试酒馆，点「桥接测试」→「用测试卡发一条」（测自己的卡就先导入，再点「用当前卡发一条」），把根目录的 `Gemini开场词.txt` 全文发给 Gemini。之后每轮发“处理下一条”，Gemini 会扮演角色回复，并核对世界书触发、变量展开和 EJS 模板的计算结果。
5. 测完双击 `05 关闭并核对原设置.vbs`。它会关闭本包启动的后台服务，并核对原酒馆文件的指纹有没有变化。

更多说明和排障见包里的 `先看我.txt`。

#### 用法 2：直接修改电脑上的正式酒馆

1. **启动网关（PowerShell 窗口 1）**：在 `D:\TavernGeminiKit` 打开 PowerShell，运行：

   ```powershell
   .\gateway\gemlatch.exe --root "你的正式酒馆路径\data\default-user" --host 127.0.0.1 --port 3006 --allowlist .\gateway\allowlist.toml --key-file .\secret.key
   ```

2. **启动隧道（另开 PowerShell 窗口 2，二选一）**：
   - 临时隧道，不用注册，直接用包里自带的程序：

     ```powershell
     .\gateway\cloudflared.exe tunnel --no-autoupdate --protocol http2 --url http://127.0.0.1:3006
     ```

     复制窗口里出现的 `https://xxxx-xxxx.trycloudflare.com` 域名。每次启动，这个域名都会变。
   - 固定域名（长期使用推荐，不用重新绑定）：到 ngrok 官网下载 Windows 版 `ngrok.exe`，运行 `ngrok config add-authtoken 你的Token` 后执行：

     ```powershell
     ngrok http --url=你的固定域名.ngrok-free.dev 3006
     ```

3. **拼接地址**：用记事本打开自动生成的 `secret.key`，复制里面的 43 位密钥，拼成 `https://你的隧道域名/mcp/你的43位密钥`，按第四章填进 Gemini。

---

## 四、在 Gemini 里绑定 MCP 并核对工具

1. 绑定前确认：`gemlatch` 正在监听 `3006` 端口，`ngrok`（或 `cloudflared`）显示在线（`Session Status   online`）。
2. 在 Gemini 右侧的 `</> Developer Mode` 面板（或 `Connected Apps` 页面）添加 MCP 服务器：
   - `MCP Server URL`：粘贴完整地址 `https://你的固定域名/mcp/你的43位密钥`。检查开头是 `https://`，中间有 `/mcp/`，末尾没有多余的空格或换行。
   - `Authentication`：保持默认的 `None`，鉴权已经包含在地址末尾的 43 位密钥里。
   - 点 `Next`，识别出工具列表后点 `Connect`。
3. 核对工具：
   - **应该是 7 个工具**：`workspace_snapshot`、`code_outline`、`code_search`、`batch_read`、`safe_patch`、`scoped_exec`、`rollback_last`。没有 `git_diff`（git 状态与差异由 `workspace_snapshot` 一并返回），也没有 `shell_exec`——这一版的 CLI 根本没有开启任意命令执行的开关（`--help` 里只有 `--root`、`--host`、`--port`、`--allowlist`、`--key-file`、`--rotate-key`）。
   - **红色 `Destructive` 标签保持原样**：`safe_patch`、`scoped_exec`、`rollback_last` 三个工具标着 `Destructive`（开了中文翻译会显示为“破坏性的”）。MCP 协议里，不改文件的工具标 `Read-only`，会修改、写入或恢复文件的工具都标 `Destructive`。修改文件和回滚快照都要用到这个权限，不要关。
   - **之前绑过失效的同名旧连接**：可以在 `Connected Apps` 里删掉或关闭旧连接，也可以使用第五章的“双连接隔离版”开场词，指定新连接的名称。

---

## 五、开场词

每次在 Gemini 新建对话（New chat）准备改预设、修表、查世界书或写美化时，第一条消息先发下面这段。它要求 Gemini 先搜行号、分段读取、局部修改，敏感文本只通过工具参数写入文件。

### 标准版（账号里只有一个有效连接时使用）

```text
我已通过 Gemlatch 挂载了 SillyTavern 的 default-user 目录，接下来请你当我的酒馆全能管家，帮我检查并修改预设（OpenAI Settings/）、世界书（worlds/）、聊天存档与表格变量（chats/）、自定义美化与全局配置（settings.json / themes/）。请严格遵守以下防截断与安全操作规范：

1. 先搜后读，按需分段：严禁一次性全文读取大体积 JSON / JSONL。先用 code_search 定位关键词和行号，再用 batch_read 读取目标前后的局部行号范围；单次工具响应上限是 32 KiB，若返回 `[output truncated at 32KiB; narrow the requested range/subpath]`，缩小行号范围或 subpath 后重读。
2. 局部微创，分批修改：严禁整文件重写。修改任何文件一律使用 safe_patch 精确替换目标局部片段；若需修改超过 3 个长条目，分多次调用分批完成。一旦改错或 JSON 结构异常，立即调用 rollback_last 无损回滚。
3. 后台落盘，规避拦截：文件内部可能包含酒馆破限词或敏感剧情设定，所有具体文本写入请直接在 safe_patch 工具参数内完成；聊天回复正文严禁大段复述敏感原文或重复粘贴完整 JSON，只需用简明中文汇报改了哪个文件、哪个条目及改动要点，并在每次改完后提醒我刷新酒馆网页。

收到请先调用 workspace_snapshot 查看一下根目录概况，确认连接正常后等我发号施令。
```

### 双连接隔离版（账号里残留删不掉的旧连接 `Gemlatch`、新连接叫 `Gemlatch1` 时使用）

```text
我已通过 Gemlatch1 挂载了 SillyTavern 的 default-user 目录（注意：账号里有一个已废弃的同名旧连接 Gemlatch，请全程只调用 Gemlatch1 的工具，严禁调用旧的 Gemlatch）。接下来请你当我的酒馆全能管家，帮我检查并修改预设（OpenAI Settings/）、世界书（worlds/）、聊天存档与表格变量（chats/）、自定义美化与全局配置（settings.json / themes/）。请严格遵守以下防截断与安全操作规范：

1. 先搜后读，按需分段：严禁一次性全文读取大体积 JSON / JSONL。先用 code_search 定位关键词和行号，再用 batch_read 读取目标前后的局部行号范围；单次工具响应上限是 32 KiB，若返回 `[output truncated at 32KiB; narrow the requested range/subpath]`，缩小行号范围或 subpath 后重读。
2. 局部微创，分批修改：严禁整文件重写。修改任何文件一律使用 safe_patch 精确替换目标局部片段；若需修改超过 3 个长条目，分多次调用分批完成。一旦改错或 JSON 结构异常，立即调用 rollback_last 无损回滚。
3. 后台落盘，规避拦截：文件内部可能包含酒馆破限词或敏感剧情设定，所有具体文本写入请直接在 safe_patch 工具参数内完成；聊天回复正文严禁大段复述敏感原文或重复粘贴完整 JSON，只需用简明中文汇报改了哪个文件、哪个条目及改动要点，并在每次改完后提醒我刷新酒馆网页。

收到请先调用 Gemlatch1 的 workspace_snapshot 查看一下根目录概况，确认连接正常后等我发号施令。
```

---

## 六、常见问题

### 1. Gemini 说改好了，必须马上刷新酒馆网页

酒馆会把当前打开的预设、世界书和全局设置缓存在浏览器内存里。Gemini 用 `safe_patch` 改好磁盘上的 JSON 后，如果你没刷新网页，就在酒馆界面上点了某个词条开关或切换按钮，酒馆自动保存时会把内存里的旧数据写回硬盘，覆盖刚改好的内容。

所以 Gemini 修改期间不要操作酒馆网页，等它报告完成后立刻刷新。

### 2. 点 `Next` 后报 `The MCP server could not be reached. Check the URL.` 或 `Verify the URL`

按顺序检查：

1. **本地网关有没有启动**：只开了 `ngrok` 隧道、后台没运行 `gemlatch`（3006 端口没有服务）时，转发过去一定报错。运行 `bash ~/TavernGeminiKit/termux/scripts/start_all_background.sh`，让网关和隧道一起启动。
2. **隧道是不是绿色的 `online`**：手机开着 VPN 时自己用 `trycloudflare.com`，即使生成了网址，只要下面没有出现 `Registered tunnel connection`，而是不断出现 `ERR` 的 DNS SRV 报错，这个网址就无法访问。请换回 ngrok 固定域名。
3. **地址是否完整**：必须是 `https://你的固定域名/mcp/你的43位密钥`，不能只填域名而漏掉 `/mcp/密钥`，域名也不能填成 `dashboard.ngrok.com`。
4. **刚启动时稍等**：隧道刚显示 `online` 时，等 3～5 秒再点 `Next`。

### 3. Termux 提示 `sh: 1: ngrok: not found` 或 DNS 解析失败

还没运行安装脚本，或者缺少 `proot` / `resolv-conf`。运行：

```bash
bash ~/TavernGeminiKit/termux/scripts/install_ngrok_termux.sh
```

脚本会把 ngrok 装进 `$PREFIX/bin/ngrok`，并通过 `termux-chroot` 运行，解决找不到命令和 DNS 报错的问题。

### 4. 世界书或预设是压缩成一整行的 JSON

GemLatch 单次工具响应的上限是 32 KiB（32,768 字节）。第三方预设如果被压缩成没有换行的单行超大 JSON，按行号分段读取会受限。在 Termux 里把它格式化成多行缩进即可（每个文件只需一次）：

```bash
pkg install jq -y
jq . "原文件.json" > "原文件.pretty.json" && mv "原文件.pretty.json" "原文件.json"
```

### 5. 怎么修改 `.png` 角色卡，或者删除多余文件

- **`.png` 角色卡**：设定数据以 Base64 形式存在图片的 `tEXt/chara` 元数据块里，不能用文本补丁直接改。先在酒馆角色页把卡导出为 `.json`（或导入测试沙盒），让 Gemini 改好 `.json` 后再导回酒馆。
- **删除旧预设或旧文件**：安全模式禁用了 `shell_exec`，Gemini 不能直接删除文件。可以让它读取目录、列出清单，再生成一条带 `--` 保护的 Termux 命令，例如 `mv -- "./文件名" ~/st_trash/`（`--` 用来防止 `-0.2.6.json` 这类以连字符开头的文件名被当成命令选项而跳过）。把命令粘进 Termux 执行，文件会移到临时回收站；确认酒馆一切正常后，再运行 `rm -rf ~/st_trash` 清空。

---

## 七、兼容性

| 项目 | 要求 |
|---|---|
| Android | Termux，CPU 为 ARM64 或 x86_64（ngrok 安装脚本按架构自动下载） |
| Windows | Windows 10 / 11 x64；本机已有能正常启动的桌面版 SillyTavern 和 Node.js（沙盒测卡会复用本机的酒馆和 Node） |
| Gemini | 网页版账号能打开 `</> Developer Mode` 并添加自定义 MCP 服务器；推荐 Pro 及以上订阅 |

---

## 八、安全与开源许可

- **不要公开完整 MCP 地址**：`.gitignore` 默认排除了 Windows 端的 `session/` 目录，以及 Termux 端的 `secret.key` 和 `termux/config/config.env`。任何人同时拿到你的固定域名和 `secret.key`，就能读写你挂载的酒馆目录。万一泄露，删除本地的 `secret.key`，重启网关生成新密钥，再到 Gemini 更新地址。
- **许可证**：
  - 本套件的脚本和文档：MIT License。
  - GemLatch：Copyright (c) 2026 DicSeek，MIT License（见 `gateway/LICENSE-GemLatch.txt`）。
  - cloudflared：Cloudflare，Apache License 2.0（见 `gateway/LICENSE-cloudflared.txt`）。
