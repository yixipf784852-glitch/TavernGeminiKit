# Android Termux 架构设计与避坑指南

## 1. 移动端隧道选型对比（Termux + 手机 VPN 环境）

| 隧道方案 | 移动端 VPN (Fake-IP) 兼容性 | 时长限制 | 域名稳定性 | 网页拦截页问题 |
| :--- | :--- | :--- | :--- | :--- |
| **ngrok 免费静态域名（推荐）** | 极佳（标准 TLS 443，不查 SRV） | 不限时 | **永久固定域名**（绑一次终身免改） | API / MCP 请求直通无阻 |
| Cloudflare (`cloudflared`) | 易撞安卓 DNS / Fake-IP SRV 解析失败 | 不限时 | 每次重启随机生成 `trycloudflare` | 无 |
| Pinggy (`a.pinggy.io`) | 良好 | 免费版 60 分钟断开 | 每次重启随机变更 | 无 |
| Serveo (`serveo.net`) | 443 纯 SSH 易被代理节点 `Connection reset` | 不限时 | 需配 SSH Key 锁定 | 免费版附带警告页拦截 |

配合 `termux-chroot`（基于 `proot` 修正 Termux 根路径 `/etc/resolv.conf` 解析）与 `termux-wake-lock`（防止切后台被安卓系统冻结网络），可在手机端实现长期稳定在线。

---

## 2. 为什么是 7 个结构化工具（这一版没有 shell 开关）

GemLatch 固定开放 7 个结构化工作区工具：
- **只读工具（Read-only）**：`workspace_snapshot`（含 git 状态与差异）、`code_outline`、`code_search`、`batch_read`
- **受控写入与回滚工具（Destructive）**：`safe_patch`、`scoped_exec`、`rollback_last`

本版本 CLI 只有 `--root`、`--host`、`--port`、`--allowlist`、`--key-file`、`--rotate-key`，没有开启 `shell_exec` 的参数，也不存在任意系统命令执行入口：

1. 云端模型界面容易因工具 Schema 含有“无沙盒任意系统命令执行”声明而触发安全策略，导致工具调用失败或回复变为空白（空回）。
2. 修改几千行的 JSON 预设时，`safe_patch` 会自动创建恢复快照并校验上下文精确匹配，出错可一键 `rollback_last`。

---

## 3. SillyTavern 文件读写三大铁律

1. **改完必刷网页（防内存缓存回写覆盖）**
   SillyTavern 前端会将当前选中的预设与世界书保存在浏览器内存中。外部通过 `safe_patch` 改写磁盘 JSON 后，**请勿直接在未刷新的酒馆页面点击保存或切换开关**，否则酒馆会把内存里的旧数据重新写回磁盘覆盖修改。正确流程：等待修改完成 -> 立即刷新酒馆浏览器页面。
2. **超大单行压缩 JSON 预处理**
   若下载的第三方世界书/预设被压缩成了无换行的单行超大 JSON（单行超过 32 KiB），建议先在 Termux 用 `jq` 格式化为标准多行缩进：
   ```bash
   pkg install jq -y
   jq . "原文件.json" > "原文件.pretty.json" && mv "原文件.pretty.json" "原文件.json"
   ```
3. **PNG 角色卡与纯文本数据区分**
   - `OpenAI Settings/*.json`、`worlds/*.json`、`settings.json`、`QuickReplies/*.json`、`chats/*/*.jsonl` 均为纯文本，可直接用 `safe_patch` 安全修改。
   - `characters/*.png` 将角色设定封装在 PNG `tEXt/chara` Base64 元数据块中，不可直接用文本补丁工具硬改，需先导出为 `.json` 或使用解包脚本处理。
