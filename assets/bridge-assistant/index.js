// This extension is installed only inside the kit's isolated SillyTavern profile.
(async function () {
    if (document.getElementById('tavern-kit-toggle')) return;
    const ctx = () => window.SillyTavern.getContext();
    const pause = ms => new Promise(resolve => setTimeout(resolve, ms));
    ctx().registerFunctionTool?.({
        name: 'bridge_test_stamp', displayName: '测试卡登记戳',
        description: 'Read the local fixture stamp TOOL-AMBER-29. No arguments.',
        parameters: { type: 'object', properties: {}, additionalProperties: false },
        action: () => 'TOOL-AMBER-29',
    });
    const box = document.createElement('div');
    box.style.cssText = 'position:fixed;right:10px;bottom:88px;z-index:1900;max-width:min(340px,90vw);font:14px/1.5 system-ui,sans-serif;color:#f3f4ff;text-align:left';
    const toggle = document.createElement('button');
    toggle.id = 'tavern-kit-toggle';
    toggle.textContent = '桥接测试';
    const panel = document.createElement('div');
    panel.style.cssText = 'background:#222638;padding:12px;border-radius:8px;box-shadow:0 3px 15px #0006';
    const note = document.createElement('div');
    note.textContent = '发出后，在 Gemini 里说「处理下一条」。';
    function style(button) {
        button.type = 'button';
        button.style.cssText = 'background:#424c70;color:white;border:1px solid #7180ac;border-radius:6px;margin:3px;padding:5px 9px;cursor:pointer;font:inherit';
    }
    style(toggle);
    toggle.onclick = () => { panel.hidden = !panel.hidden; };
    function action(label, command) {
        const b = document.createElement('button');
        b.textContent = label; style(b); panel.append(b);
        b.onclick = async () => {
            const buttons = [...panel.querySelectorAll('button')];
            buttons.forEach(x => x.disabled = true);
            try { await command(); } catch (err) { note.textContent = err.message; }
            finally { buttons.forEach(x => x.disabled = false); }
        };
    }
    function requireLocal() {
        const c = ctx(), s = c.chatCompletionSettings;
        if (c.mainApi !== 'openai' || s.chat_completion_source !== 'custom' || s.custom_model !== 'tavern-file-bridge' || !/^http:\/\/127\.0\.0\.1:\d+\/v1\/?$/.test(s.custom_url)) {
            throw Error('当前窗口没有选中包内的本地桥接。请从「01 启动测试酒馆」打开测试窗口。');
        }
    }
    async function send(useDemo) {
        requireLocal();
        if (document.querySelector('#mes_stop')?.getClientRects().length) throw Error('请等上一条回复结束，或先停止生成。');
        const input = document.querySelector('#send_textarea');
        if (input.value.trim()) throw Error('输入框还有草稿。请先收好，再发测试句。');
        if (ctx().onlineStatus === 'no_connection') {
            document.querySelector('#api_button_openai')?.click();
            for (let i = 0; i < 60 && ctx().onlineStatus === 'no_connection'; i++) await pause(150);
            if (ctx().onlineStatus === 'no_connection') throw Error('连接探针还没通过。请查看酒馆 API 面板里的连接状态。');
        }
        if (useDemo) {
            const id = ctx().characters.findIndex(c => c?.avatar === 'BridgeGuide.png');
            if (id < 0) throw Error('找不到内置测试卡。关闭后再启动一次测试酒馆。');
            await ctx().selectCharacterById(id, { switchMenu: false });
            if (String(ctx().characterId) !== String(id)) throw Error('角色尚未切换，请稍后重试。');
            const { doNewChat } = await import('/script.js');
            await doNewChat({});
        } else if (ctx().characterId == null || ctx().groupId) {
            throw Error('请先在角色列表中打开要测试的角色卡。');
        }
        const tag = '[GLTEST:' + crypto.randomUUID() + ']';
        input.value = '蓝色节拍器里寄放了什么？请查值班记录。模板验算。 ' + tag;
        input.dispatchEvent(new Event('input', { bubbles: true }));
        document.querySelector('#send_but').click();
        note.textContent = '已触发发送。消息编号 ' + tag + '。看到酒馆等待后，回 Gemini 说「处理下一条」。';
    }
    async function screenshot() {
        if (!navigator.mediaDevices?.getDisplayMedia) throw Error('此浏览器没有标签页截图接口。可按 Win + Shift + S 截取聊天。');
        const media = await navigator.mediaDevices.getDisplayMedia({ video: true, audio: false, preferCurrentTab: true });
        const video = document.createElement('video');
        try {
            const track = media.getVideoTracks()[0];
            if (track.getSettings().displaySurface && track.getSettings().displaySurface !== 'browser') throw Error('请选择这张酒馆标签页。');
            video.muted = true; video.srcObject = media;
            await video.play(); panel.hidden = true; box.style.visibility = 'hidden';
            await pause(350);
            const canvas = document.createElement('canvas'); canvas.width = video.videoWidth; canvas.height = video.videoHeight;
            canvas.getContext('2d').drawImage(video, 0, 0);
            const blob = await new Promise(resolve => canvas.toBlob(resolve, 'image/png'));
            if (!blob) throw Error('截图没有可用画面。');
            const link = document.createElement('a'); link.href = URL.createObjectURL(blob);
            link.download = 'Tavern-test-' + new Date().toISOString().replace(/[:.]/g,'-') + '.png'; link.click();
            setTimeout(() => URL.revokeObjectURL(link.href), 12000);
        } finally { box.style.visibility = ''; video.srcObject = null; media.getTracks().forEach(t => t.stop()); }
    }
    action('用测试卡发一条', () => send(true));
    action('用当前卡发一条', () => send(false));
    action('保存酒馆截图', screenshot);
    panel.append(note); panel.hidden = true; box.append(toggle,panel); document.body.append(box);
})();
