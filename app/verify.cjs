'use strict';
const fs = require('node:fs');
const path = require('node:path');

function normalized(s) { return typeof s === 'string' ? s.replace(/\r\n?/g, '\n').trim() : ''; }
function checkChat(chatDir, tag, reply, started = 0) {
    if (!chatDir || !tag || !normalized(reply)) return null;
    function visit(dir) {
        let entries;
        try { entries = fs.readdirSync(dir, { withFileTypes: true }); } catch { return null; }
        for (const entry of entries) {
            if (entry.isSymbolicLink()) continue;
            const p = path.join(dir, entry.name);
            if (entry.isDirectory()) {
                const found = visit(p);
                if (found) return found;
                continue;
            }
            if (!entry.name.endsWith('.jsonl') || !entry.isFile()) continue;
            try {
                const stat = fs.statSync(p);
                if (stat.mtimeMs < started - 5000) continue;
                const lines = fs.readFileSync(p, 'utf8').split(/\r?\n/);
                let userLine = 0;
                for (const [i, line] of lines.entries()) {
                    if (!line.trim()) continue;
                    const message = JSON.parse(line);
                    if (message.is_user === true) { userLine = typeof message.mes === 'string' && message.mes.includes(tag) ? i + 1 : 0; continue; }
                    if (!userLine || message.is_system || message.is_user !== false) continue;
                    if (normalized(message.mes) === normalized(reply)) return { matched: true, file: path.relative(chatDir, p), userLine, replyLine: i + 1 };
                    userLine = 0;
                }
            } catch { /* SillyTavern can be in the middle of saving. Try again on the next poll. */ }
        }
        return null;
    }
    return visit(chatDir);
}
module.exports = { checkChat };
if (require.main === module) {
    const [mode, shared, chats, selected] = process.argv.slice(2);
    const base = path.join(shared, 'TavernQueue');
    const read = p => JSON.parse(fs.readFileSync(p, 'utf8'));
    try {
        if (mode === 'demo') {
            const matches = read(path.join(base, 'QUEUE.json')).pending.filter(j => j.tag);
            const job = selected ? matches.find(j => j.id === selected) : matches.length === 1 ? matches[0] : null;
            if (!job) throw Error(matches.length > 1 ? '有多条测试在等。请在对应的 Gemini 对话按编号处理，避免回错。' : '没有等待回复的带标记测试。先在测试酒馆按「发测试句」。');
            if (!/^[a-f0-9-]{36}$/.test(job.id)) throw Error('无效的请求编号。');
            const target = path.join(base, 'responses', job.id + '.txt');
            if (fs.readFileSync(target, 'utf8') !== '__PENDING__') throw Error('这条请求已有回复。');
            // A separate slot keeps a local click from overwriting an MCP patch for the same request.
            const localReply = path.join(path.dirname(shared), 'local-demo', job.id + '.txt');
            fs.writeFileSync(localReply, '这是本地自检回复。排练室已收到本次测试。', { flag: 'wx' });
            console.log('本地自检回复已写入。回酒馆看回复，再点「验收最近请求」。');
        } else {
            const dir = path.join(base, 'receipts');
            const files = [];
            for (const name of fs.readdirSync(dir).filter(n => /^[a-f0-9-]{36}\.json$/.test(n))) {
                try {
                    const r = read(path.join(dir, name));
                    if (r?.id + '.json' === name && r.tag && typeof r.created === 'string') files.push(r);
                } catch { /* A damaged historical receipt should not hide a newer valid one. */ }
            }
            files.sort((a,b) => b.created.localeCompare(a.created));
            const r = files[0];
            if (!r) throw Error('还没有带测试编号的请求。');
            const delivered = path.join(path.dirname(shared), 'delivered', r.id + '.txt');
            const answer = fs.existsSync(delivered) ? fs.readFileSync(delivered, 'utf8') : '';
            const hit = r.status === 'sent' && checkChat(chats, r.tag, answer, Date.parse(r.created));
            console.log('请求 ' + r.id + '\n状态 ' + r.status + '\n' + (hit ? '验收通过。测试句和完整回复均已保存。\n聊天文件 ' + hit.file + '\n用户行 ' + hit.userLine + '，回复行 ' + hit.replyLine : '尚未匹配聊天文件。等酒馆显示完整回复后再验收。'));
            if (!hit) process.exitCode = 2;
        }
    } catch (error) { console.error(error.message); process.exitCode = 1; }
}
