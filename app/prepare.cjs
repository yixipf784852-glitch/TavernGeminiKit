'use strict';
const fs = require('node:fs');
const path = require('node:path');
const { createRequire } = require('node:module');
const { pathToFileURL } = require('node:url');
const { createHash } = require('node:crypto');
const { writeJson, model } = require('./bridge.cjs');

const read = p => fs.readFileSync(p, 'utf8').replace(/^\uFEFF/, '');
const assets = path.resolve(__dirname, '..', 'assets');
function fingerprint(p) {
    try { return createHash('sha256').update(fs.readFileSync(p)).digest('hex'); }
    catch (e) { if (e.code === 'ENOENT') return null; throw e; }
}
function originalApiStamp(settings) {
    const api = settings.oai_settings || {};
    const keys = Object.keys(api).filter(k => /model|^chat_completion_source$|^custom_(url|include_headers|include_body|exclude_body)$|^reverse_proxy$|^proxy_password$/.test(k)).sort();
    return createHash('sha256').update(JSON.stringify([settings.main_api, ...keys.map(k => [k, api[k]])])).digest('hex');
}
async function prepare(st, session, bridgePort, tavernPort) {
    const start = read(path.join(st, 'Start.bat'));
    const y = createRequire(path.join(st, 'package.json'))('yaml');
    const configFile = path.join(st, 'config.yaml');
    const original = y.parse(read(configFile)) || {};
    const config = y.parse(read(path.join(st, 'default', 'config.yaml')));
    const data = path.join(session, 'data'), user = path.join(data, 'default-user');
    const origData = path.resolve(st, original.dataRoot || './data');
    if (path.resolve(data).toLowerCase() === origData.toLowerCase()) throw Error('请把套件解压到单独的目录。');
    fs.mkdirSync(user, { recursive: true });
    const originalSettings = path.join(origData, 'default-user', 'settings.json');
    let summary = {};
    if (fs.existsSync(originalSettings)) {
        try {
            const s = JSON.parse(read(originalSettings));
            const name = v => typeof v === 'string' && /^[a-z0-9_-]{1,40}$/i.test(v) ? v : null;
            summary = { apiType: name(s.main_api), chatSource: name(s.oai_settings?.chat_completion_source), chatApiSHA256: originalApiStamp(s) };
        } catch { summary = { readable: false }; }
    }
    writeJson(path.join(session,'original-api.json'), {
        recorded: new Date().toISOString(), originalSettings, profile: 'default-user',
        startUsesPause: /^\s*@?pause\b/im.test(start), configFile, configSHA256: fingerprint(configFile),
        settingsSHA256: fingerprint(originalSettings), ...summary,
    });
    // Start with distribution defaults, keeping all API credentials and reverse proxies outside the test profile.
    config.dataRoot = data;
    config.port = Number(tavernPort); config.listen = false;
    config.listenAddress = { ipv4: '127.0.0.1', ipv6: '::1' };
    config.protocol = { ipv4: true, ipv6: false };
    config.browserLaunch = { ...config.browserLaunch, enabled: false };
    config.enableServerPlugins = false; config.enableServerPluginsAutoUpdate = false;
    config.enableUserAccounts = false; config.allowKeysExposure = false;
    config.extensions = { ...config.extensions, enabled: true, autoUpdate: false, models: { ...config.extensions?.models, autoDownload: false } };
    config.requestProxy = { ...config.requestProxy, enabled: false };
    fs.writeFileSync(path.join(session,'config.yaml'), y.stringify(config));
    const settingsPath = path.join(user, 'settings.json');
    const settings = JSON.parse(read(fs.existsSync(settingsPath) ? settingsPath : path.join(st, 'default','content','settings.json')));
    settings.firstRun = false; settings.main_api = 'openai';
    settings.oai_settings = {
        ...settings.oai_settings, chat_completion_source: 'custom', custom_model: model, custom_url: 'http://127.0.0.1:' + bridgePort + '/v1',
        stream_openai: true, function_calling: true, custom_prompt_post_processing: '', custom_include_headers: '', custom_include_body: '',
        custom_exclude_body: '', reverse_proxy: '', proxy_password: '', show_thoughts: false,
    };
    writeJson(settingsPath, settings);
    for (const folder of ['worlds','characters','extensions','chats']) fs.mkdirSync(path.join(user, folder), { recursive: true });
    const src = JSON.parse(read(path.join(assets,'TestCard.json')));
    const codec = await import(pathToFileURL(path.join(st, 'src','character-card-parser.js')).href);
    const png = codec.write(fs.readFileSync(path.join(st,'public','img','ai4.png')), JSON.stringify(src));
    if (JSON.parse(codec.read(png)).data.name !== src.data.name) throw Error('酒馆没有正确读回测试卡。');
    fs.writeFileSync(path.join(user, 'characters','BridgeGuide.png'), png);
    fs.copyFileSync(path.join(assets,'BridgeRoomBook.json'),path.join(user,'worlds','BridgeRoomBook.json'));
    fs.cpSync(path.join(assets,'bridge-assistant'),path.join(user,'extensions','tavern-bridge-assistant'),{recursive:true,force:true});
    return { data, user };
}
function compare(session) {
    const s = JSON.parse(read(path.join(session, 'original-api.json')));
    let chatApiSame;
    if (s.chatApiSHA256 && fs.existsSync(s.originalSettings)) {
        try { chatApiSame = originalApiStamp(JSON.parse(read(s.originalSettings))) === s.chatApiSHA256; }
        catch { chatApiSame = false; }
    }
    return { configSame: s.configSHA256 === fingerprint(s.configFile), settingsSame: s.settingsSHA256 === fingerprint(s.originalSettings), chatApiSame };
}
module.exports = { prepare, compare };
if (require.main === module) {
    const [st, session, bridgePort, tavernPort] = process.argv.slice(2);
    if (st === '--compare') {
        try {
            const r = compare(session);
            if (r.configSame && r.settingsSame) console.log('原酒馆 config.yaml 与默认用户 settings.json 和启动前一致。');
            else if (r.configSame && r.chatApiSame) console.log('原酒馆配置文件和聊天 API 连接项与启动前一致。默认用户的其他偏好出现过改动，已保留当前版本。');
            else console.log('对照发现原配置有变化，已保留当前文件。原酒馆窗口也可能在使用期间保存了设置。');
        }
        catch(e) { console.error(e.message); process.exitCode=1; }
    } else prepare(st, session, bridgePort, tavernPort).catch(e => { console.error(e.message); process.exitCode = 1; });
}
