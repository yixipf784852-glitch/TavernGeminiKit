'use strict';
const fs = require('node:fs');
const path = require('node:path');
const http = require('node:http');
const { randomUUID, createHash } = require('node:crypto');
const { TextDecoder } = require('node:util');
const { checkChat } = require('./verify.cjs');

const model = 'tavern-file-bridge';
const pendingText = '__PENDING__';
const maxBody = 8 * 1024 * 1024;
const maxReply = 2 * 1024 * 1024;

function writeJson(file, object) {
    const temp = file + '.' + randomUUID() + '.tmp';
    fs.writeFileSync(temp, JSON.stringify(object, null, 2) + '\n', 'utf8');
    fs.renameSync(temp, file);
}

function makeParts(raw) {
    const parts = [];
    const buffer = Buffer.from(raw);
    for (let start = 0; start < buffer.length;) {
        let end = Math.min(start + 9000, buffer.length);
        while (end < buffer.length && (buffer[end] & 0xc0) === 0x80) end--;
        parts.push(JSON.stringify(buffer.toString('utf8', start, end)));
        start = end;
    }
    return parts;
}

function json(res, status, body) {
    res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' });
    res.end(JSON.stringify(body));
}

function errorMessage(message) { return { error: { message, type: 'bridge_error' } }; }
function streamHeaders(res) {
    res.writeHead(200, { 'Content-Type': 'text/event-stream; charset=utf-8', 'Cache-Control': 'no-cache, no-transform', 'X-Accel-Buffering': 'no' });
    res.write(': connected\n\n');
}
function complete(res, streaming, id, answer) {
    const base = { id: 'chatcmpl-' + id, model, created: Math.floor(Date.now() / 1000) };
    if (!streaming) {
        json(res, 200, { ...base, object: 'chat.completion', choices: [{ index: 0, message: { role: 'assistant', content: answer }, finish_reason: 'stop' }] });
        return;
    }
    const chunk = (delta, reason) => res.write('data: ' + JSON.stringify({ ...base, object: 'chat.completion.chunk', choices: [{ index: 0, delta, finish_reason: reason }] }) + '\n\n');
    chunk({ role: 'assistant' }, null);
    for (const piece of answer.matchAll(/[\s\S]{1,256}/gu)) chunk({ content: piece[0] }, null);
    chunk({}, 'stop');
    res.end('data: [DONE]\n\n');
}
function tagOf(messages) {
    const last = messages.filter(m => m?.role === 'user').at(-1)?.content;
    const text = typeof last === 'string' ? last : Array.isArray(last) ? last.map(p => p?.text || '').join('\n') : '';
    return text.match(/\[GLTEST:[a-f0-9-]{36}\]/i)?.[0] || null;
}
function localOrigin(value) {
    try { const u = new URL(value); return u.protocol === 'http:' && ['127.0.0.1','localhost','[::1]'].includes(u.hostname); }
    catch { return false; }
}
function createBridge(shared, options = {}) {
    const queue = path.join(shared, 'TavernQueue');
    const requests = path.join(queue, 'requests'), responses = path.join(queue, 'responses'), receipts = path.join(queue, 'receipts');
    const localReplies = path.join(path.dirname(shared), 'local-demo'), delivered = path.join(path.dirname(shared), 'delivered');
    for (const dir of [requests, responses, receipts, localReplies, delivered]) fs.mkdirSync(dir, { recursive: true });
    const index = path.join(queue, 'QUEUE.json');
    const live = new Map(), checking = new Map();
    // Historical evidence stays in receipts. Expired requests must never accept a later reply.
    for (const name of fs.readdirSync(receipts).filter(n => /^[a-f0-9-]{36}\.json$/.test(n))) {
        const file = path.join(receipts, name);
        let old;
        try { old = JSON.parse(fs.readFileSync(file, 'utf8')); } catch { continue; }
        if (old?.id + '.json' === name && old.status === 'pending') writeJson(file, { ...old, status: 'interrupted', finished: new Date().toISOString() });
    }
    const updateIndex = () => writeJson(index, { pending: [...live.values()].map(j => ({ id: j.id, created: j.record.created, tag: j.record.tag, parts: j.record.parts })) });
    updateIndex();
    function settle(job, status) {
        if (!live.delete(job.id)) return;
        job.record.status = status;
        job.record.finished = new Date().toISOString();
        writeJson(job.receipt, job.record);
        updateIndex();
    }
    function fail(job, status, message) {
        settle(job, status);
        if (job.res.destroyed) return;
        if (job.streaming) job.res.end('data: ' + JSON.stringify(errorMessage(message)) + '\n\ndata: [DONE]\n\n');
        else json(job.res, 503, errorMessage(message));
    }
    const poll = setInterval(() => {
        for (const j of live.values()) {
            try {
                if (Date.now() - j.started > (options.timeoutMs || 30 * 60_000)) { fail(j, 'expired', '等待文件回复超时。请重新发送这条消息。'); continue; }
                if (j.streaming && Date.now() - j.lastBeat >= (options.beatMs || 10_000)) { j.res.write(': waiting\n\n'); j.lastBeat = Date.now(); }
                if (fs.statSync(j.answer).size > maxReply) { fail(j, 'failed', '回复超出 2 MiB。'); continue; }
                let answer = fs.readFileSync(j.answer, 'utf8');
                let source = 'file-reply';
                if (!answer.trim() || answer.trim() === pendingText) {
                    const demo = path.join(localReplies, j.id + '.txt');
                    if (!fs.existsSync(demo)) continue;
                    answer = fs.readFileSync(demo, 'utf8');
                    source = 'local-test';
                }
                fs.writeFileSync(path.join(delivered, j.id + '.txt'), answer, { flag: 'wx' });
                complete(j.res, j.streaming, j.id, answer);
                j.record.source = source;
                settle(j, 'sent');
                if (j.record.tag && options.chatDir) checking.set(j.id, { j, answer, since: Date.now(), last: 0 });
            } catch (e) { fail(j, 'failed', String(e.message)); }
        }
        for (const [id, probe] of checking) {
            if (Date.now() - probe.last < 1800) continue;
            probe.last = Date.now();
            const hit = checkChat(options.chatDir, probe.j.record.tag, probe.answer, probe.j.started);
            if (hit || Date.now() - probe.since > 180_000) {
                probe.j.record.jsonl = hit || { matched: false };
                writeJson(probe.j.receipt, probe.j.record);
                checking.delete(id);
            }
        }
    }, options.pollMs || 350);
    async function handler(req, res) {
        const route = (req.url || '').split('?')[0];
        if (!/^(127\.0\.0\.1|localhost|\[::1\])(:\d+)?$/i.test(req.headers.host || '') || (req.headers.origin && !localOrigin(req.headers.origin))) {
            return json(res, 403, errorMessage('仅允许本机请求。'));
        }
        if (req.method === 'GET' && route === '/health') return json(res, 200, { app: 'tavern-file-bridge', session: options.session, pending: live.size });
        if (req.method === 'GET' && route === '/v1/models') return json(res, 200, { object: 'list', data: [{ id: model, object: 'model', created: 0, owned_by: 'local' }] });
        if (req.method !== 'POST' || route !== '/v1/chat/completions') return json(res, 404, errorMessage('使用 /v1/models 或 /v1/chat/completions。'));
        let queued;
        try {
            const buffers = [];
            let size = 0;
            for await (const block of req) {
                size += block.length;
                if (size > maxBody) return json(res, 413, errorMessage('请求超出 8 MiB。'));
                buffers.push(block);
            }
            const bytes = Buffer.concat(buffers);
            const raw = new TextDecoder('utf-8', { fatal: true, ignoreBOM: true }).decode(bytes);
            let body;
            try { body = JSON.parse(raw); } catch { return json(res, 400, errorMessage('请求需要有效的 JSON。')); }
            if (!Array.isArray(body?.messages) || !body.messages.length) return json(res, 400, errorMessage('缺少 messages。'));
            const id = randomUUID(), streaming = body.stream === true;
            if (body.messages.length === 1 && body.messages[0]?.role === 'user' && body.messages[0]?.content === 'Hi' && !body.tools?.length) {
                if (streaming) streamHeaders(res);
                return complete(res, streaming, id, 'Local bridge OK');
            }
            if (live.size >= 12) return json(res, 429, errorMessage('已有 12 条等待回复的请求。'));
            const dir = path.join(requests, id);
            fs.mkdirSync(dir);
            fs.writeFileSync(path.join(dir, 'request.json'), bytes);
            const parts = makeParts(raw);
            for (const [i, part] of parts.entries()) fs.writeFileSync(path.join(dir, 'part-' + String(i + 1).padStart(4, '0') + '.txt'), part);
            const tag = tagOf(body.messages);
            const record = { id, status: 'pending', created: new Date().toISOString(), tag, parts: parts.length, bytes: size, sha256: createHash('sha256').update(bytes).digest('hex'), messages: body.messages.length, tools: Array.isArray(body.tools) ? body.tools.length : null };
            writeJson(path.join(dir, 'manifest.json'), record);
            const answer = path.join(responses, id + '.txt'), receipt = path.join(receipts, id + '.json');
            fs.writeFileSync(answer, pendingText, { flag: 'wx' });
            writeJson(receipt, record);
            if (res.destroyed) { writeJson(receipt, { ...record, status: 'cancelled' }); return; }
            queued = { id, res, streaming, answer, receipt, record, started: Date.now(), lastBeat: Date.now() };
            live.set(id, queued);
            res.once('close', () => { if (!res.writableEnded) settle(queued, 'cancelled'); });
            updateIndex();
            if (streaming) streamHeaders(res);
        } catch (e) {
            if (queued && live.has(queued.id)) fail(queued, 'failed', e.message);
            else if (!res.headersSent && !res.destroyed) json(res, 400, errorMessage(e.message));
        }
    }
    const server = http.createServer(handler);
    server.requestTimeout = 120_000;
    server.timeout = 0;
    function close() {
        clearInterval(poll);
        for (const j of [...live.values()]) fail(j, 'interrupted', '本地桥接已停止。');
        server.close();
    }
    return { server, close };
}
module.exports = { createBridge, model, makeParts, pendingText, writeJson };
if (require.main === module) {
    const [shared, port, chatDir, session, stopFile] = process.argv.slice(2);
    const app = createBridge(shared, { chatDir, session });
    const end = () => { clearInterval(watch); app.close(); setTimeout(() => process.exit(0), 1800).unref(); };
    const watch = setInterval(() => { if (fs.existsSync(stopFile)) end(); }, 450);
    app.server.on('error', e => { console.error(e.message); process.exit(1); });
    app.server.listen(Number(port), '127.0.0.1', () => fs.writeFileSync(stopFile + '.ready', session));
    process.on('SIGTERM', end);
}
