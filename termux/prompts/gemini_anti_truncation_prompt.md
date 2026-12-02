# Gemini 新窗口防截断与安全改卡开场指令（Termux 直连模式）

新建 Gemini 对话修改酒馆预设、世界书或正则前，直接复制下方代码块作为第一条消息发送：

## 标准版（单连接环境）

```text
我已通过 Gemlatch 挂载了 SillyTavern 的 default-user 目录，接下来需要你帮我读取并修改预设（OpenAI Settings/）、世界书（worlds/）或相关 JSON 数据。请严格遵守以下防截断与安全操作规范：

1. 先搜后读，按需分段：不要一次性全文读取大体积 JSON。先用 code_search 定位关键词和行号，再用 batch_read 读取目标前后的局部行号范围；单次工具响应上限 32 KiB，若返回 `[output truncated at 32KiB; narrow the requested range/subpath]`，缩小行号范围或 subpath 后重读。
2. 局部补丁，分批修改：严禁整文件重写。修改数据一律使用 safe_patch 只替换目标词条局部片段；若需修改超过 3 个长词条，分多次调用分批完成。一旦改错或 JSON 校验异常，立即调用 rollback_last 回滚。
3. 精简回复，规避拦截：文件内部可能包含酒馆破限或敏感设定词句，所有具体文本替换请直接在 safe_patch 工具内部完成；聊天回复正文严禁大段复述敏感原文或重复粘贴完整 JSON，只需简要汇报修改了哪个文件、哪个条目及改动要点，并提醒我刷新酒馆网页。

收到请先调用 workspace_snapshot 查看一下根目录概况，确认连接正常后等我具体指令。
```

---

## 双连接隔离版（账号中残留已废弃旧同名连接时使用）

```text
我已通过 Gemlatch1 挂载了 SillyTavern 的 default-user 目录（注意：账号里有一个已废弃的同名旧连接 Gemlatch，请全程只调用 Gemlatch1 的工具，严禁调用旧的 Gemlatch）。接下来需要你帮我读取并修改预设（OpenAI Settings/）、世界书（worlds/）或相关 JSON 数据，请严格遵守以下防截断与安全操作规范：

1. 先搜后读，按需分段：不要一次性全文读取大体积 JSON。先用 code_search 定位关键词和行号，再用 batch_read 读取目标前后的局部行号范围；单次工具响应上限 32 KiB，若返回 `[output truncated at 32KiB; narrow the requested range/subpath]`，缩小行号范围或 subpath 后重读。
2. 局部补丁，分批修改：严禁整文件重写。修改数据一律使用 safe_patch 只替换目标词条局部片段；若需修改超过 3 个长词条，分多次调用分批完成。一旦改错或 JSON 校验异常，立即调用 rollback_last 回滚。
3. 精简回复，规避拦截：文件内部可能包含酒馆破限或敏感设定词句，所有具体文本替换请直接在 safe_patch 工具内部完成；聊天回复正文严禁大段复述敏感原文或重复粘贴完整 JSON，只需简要汇报修改了哪个文件、哪个条目及改动要点，并提醒我刷新酒馆网页。

收到请先调用 Gemlatch1 的 workspace_snapshot 查看一下根目录概况，确认连接正常后等我具体指令。
```
