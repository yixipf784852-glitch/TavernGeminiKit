#requires -Version 5.1
param([ValidateSet('Start','Connect','Demo','Verify','Stop','Choose')][string]$Action='Start', [switch]$NoUI, [string]$TavernPath)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$state = Join-Path $root 'session'
$shared = Join-Path $state 'shared'
$runFile = Join-Path $state 'run.json'
$gatewayFile = Join-Path $state 'gateway.json'
$utf8 = [Text.UTF8Encoding]::new($false)
$script:bad = $false
[void][IO.Directory]::CreateDirectory($state)
function Tell([string]$s) {
    if ($NoUI) { [Console]::WriteLine($s); return }
    Add-Type -AssemblyName System.Windows.Forms
    [void][Windows.Forms.MessageBox]::Show($s, '酒馆桥接测试', 'OK', $(if ($script:bad) {'Warning'} else {'Information'}))
}
function Read-Json([string]$p) {
    if ([IO.File]::Exists($p)) { return ([IO.File]::ReadAllText($p) | ConvertFrom-Json) }
    return $null
}
function Save-Json([string]$p, $value) {
    $temp = "$p.tmp"
    [IO.File]::WriteAllText($temp, (ConvertTo-Json -InputObject $value -Depth 6), $utf8)
    if ([IO.File]::Exists($p)) { [IO.File]::Replace($temp, $p, ($p + '.bak')); [IO.File]::Delete($p + '.bak') }
    else { [IO.File]::Move($temp, $p) }
}
function Owned($record) {
    if ($null -eq $record) { return $null }
    $p = Get-Process -Id ([int]$record.id) -ErrorAction SilentlyContinue
    if ($null -ne $p -and $p.Path -ieq $record.exe -and [string]($p.StartTime.ToUniversalTime().Ticks) -eq [string]$record.ticks) { return $p }
    return $null
}
function Stop-Owned($record) {
    $p = Owned $record
    if ($null -ne $p -and !$p.HasExited) {
        $p.Kill()
        if (!$p.WaitForExit(5000)) { throw '子进程仍在退出。稍后再点一次关闭。' }
    }
}
function Start-Hidden([string]$exe, [string[]]$items, [string]$cwd, [string]$name) {
    $line = ($items | ForEach-Object { '"' + $_ + '"' }) -join ' '
    $p = Start-Process -FilePath $exe -ArgumentList $line -WorkingDirectory $cwd -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $state "$name.out.log") -RedirectStandardError (Join-Path $state "$name.err.log")
    if ($p.HasExited) { throw "后台服务 $name 提前退出，请查看 session\$name.err.log。" }
    return [ordered]@{id=$p.Id; exe=$p.Path; ticks=[string]($p.StartTime.ToUniversalTime().Ticks)}
}
function Free-Port([int]$start) {
    foreach ($n in $start..($start + 24)) {
        $socket = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, $n)
        try { $socket.Server.ExclusiveAddressUse = $true; $socket.Start(); return $n }
        catch [Net.Sockets.SocketException] { continue }
        finally { $socket.Stop() }
    }
    throw "没有找到可用的本地端口（$start 起）。"
}
function Fetch-Json([string]$url, [string]$payload = '') {
    $r = [Net.HttpWebRequest]::Create($url)
    $r.Timeout = 4500
    $r.ReadWriteTimeout = 4500
    $r.AllowAutoRedirect = $false
    if ($r.RequestUri.IsLoopback) { $r.Proxy = $null }
    $r.Accept = 'application/json, text/event-stream'
    if ($payload) {
        $r.Method = 'POST'; $r.ContentType = 'application/json'
        $bytes = $utf8.GetBytes($payload); $r.ContentLength = $bytes.Length
        $stream = $r.GetRequestStream()
        try { $stream.Write($bytes,0,$bytes.Length) } finally { $stream.Dispose() }
    }
    $reply = $r.GetResponse()
    try {
        $reader = [IO.StreamReader]::new($reply.GetResponseStream())
        try { return ($reader.ReadToEnd() | ConvertFrom-Json) } finally { $reader.Dispose() }
    } finally { $reply.Dispose() }
}
function Is-Tavern([string]$p) {
    if (!$p) { return $false }
    foreach ($item in @('Start.bat','config.yaml','server.js','default\content\settings.json','node_modules\yaml\package.json')) {
        if (!(Test-Path -LiteralPath (Join-Path $p $item) -PathType Leaf)) { return $false }
    }
    return $true
}
function Find-Tavern([switch]$forceChoice) {
    $pref = Join-Path $state 'tavern-path.txt'
    if ($TavernPath) {
        if (!(Is-Tavern $TavernPath)) { throw '指定的路径不是已安装依赖的 SillyTavern 根目录。' }
        $chosen = (Resolve-Path -LiteralPath $TavernPath).ProviderPath
    } else {
        if (!$forceChoice) {
            $prev = if ([IO.File]::Exists($pref)) { [IO.File]::ReadAllText($pref).Trim() }
            foreach ($p in @($prev, (Join-Path (Split-Path -Parent $root) 'SillyTavern'), (Split-Path -Parent $root), 'D:\SillyTavern', 'D:\SillyTavern-1.18.0')) {
                if (Is-Tavern $p) { return (Resolve-Path -LiteralPath $p).ProviderPath }
            }
        }
        if ($NoUI) { throw '未找到酒馆。请指定 -TavernPath。' }
        Add-Type -AssemblyName System.Windows.Forms
        $dialog = [Windows.Forms.FolderBrowserDialog]::new()
        $dialog.Description = '请选择已经正常启动过的酒馆根目录，里面应有 Start.bat 和 config.yaml。'
        $dialog.ShowNewFolderButton = $false
        try { if ($dialog.ShowDialog() -ne 'OK') { throw '已取消选择酒馆。' }; $chosen = $dialog.SelectedPath } finally { $dialog.Dispose() }
        if (!(Is-Tavern $chosen)) { throw '所选目录缺少酒馆文件或依赖。先按酒馆原有方法完成一次正常启动，再选择包含 Start.bat 的目录。' }
    }
    [IO.File]::WriteAllText($pref,$chosen,$utf8)
    return $chosen
}
function Find-Node([string]$st) {
    $command = Get-Command node.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    foreach ($p in @((Join-Path $st 'node.exe'),(Join-Path $st 'node\node.exe'),(Join-Path $st 'runtime\node.exe'),$command.Source)) {
        if ($p -and [IO.File]::Exists($p)) { return $p }
    }
    throw '没有找到 Node.js。请安装酒馆所需的 Node.js LTS，再双击启动。'
}
function Run-Node([string]$node, [string[]]$items) {
    $old = [Console]::OutputEncoding
    try {
        [Console]::OutputEncoding = $utf8
        $out = @(& $node @items 2>&1)
        if ($LASTEXITCODE -ne 0) { throw (($out | Out-String).Trim()) }
        return (($out | Out-String).Trim())
    } finally { [Console]::OutputEncoding = $old }
}
function Stop-Local($r) {
    if ($null -eq $r) { return }
    if ($r.stopFile -and (Owned $r.bridge)) {
        [IO.File]::WriteAllText([string]$r.stopFile,'stop',$utf8)
        $p = Owned $r.bridge
        if ($null -ne $p) { [void]$p.WaitForExit(3300) }
    }
    Stop-Owned $r.bridge
    Stop-Owned $r.tavern
    [IO.File]::Delete($runFile)
    [IO.File]::Delete((Join-Path $state 'tavern-url.txt'))
}
function Start-Local {
    $r = Read-Json $runFile
    if ($null -ne (Owned $r.bridge) -and $null -ne (Owned $r.tavern)) {
        if (!$NoUI) { Start-Process ([string]$r.url) }
        return "测试酒馆已在运行。$($r.url)"
    }
    if ($r) { Stop-Local $r }
    $st = Find-Tavern
    $node = Find-Node $st
    $bp = Free-Port 19321
    $tp = Free-Port 19421
    $id = [guid]::NewGuid().ToString()
    $stop = Join-Path $state "stop-$id.flag"
    $url = "http://tavern-bridge.localhost:$tp"
    $profile = Join-Path $state 'data'
    $chats = Join-Path $profile 'default-user\chats'
    [void][IO.Directory]::CreateDirectory($shared)
    [void](Run-Node $node @((Join-Path $PSScriptRoot 'prepare.cjs'),$st,$state,"$bp","$tp"))
    $r = [ordered]@{session=$id; url=$url; bridgePort=$bp; node=$node; stopFile=$stop; bridge=$null; tavern=$null}
    try {
        $r.bridge = Start-Hidden $node @((Join-Path $PSScriptRoot 'bridge.cjs'),$shared,"$bp",$chats,$id,$stop) $root 'bridge'
        Save-Json $runFile $r
        $env:NODE_ENV = 'production'
        $r.tavern = Start-Hidden $node @('server.js','--global=false','--configPath',(Join-Path $state 'config.yaml'),'--dataRoot',$profile,'--port',"$tp",'--listen=false','--enableIPv4=true','--enableIPv6=false','--browserLaunchEnabled=false','--ssl=false') $st 'tavern'
        Save-Json $runFile $r
        $ready = $false
        $timer = [Diagnostics.Stopwatch]::StartNew()
        while ($timer.Elapsed.TotalSeconds -lt 100) {
            if (!(Owned $r.bridge) -or !(Owned $r.tavern)) { break }
            try {
                $b = Fetch-Json "http://127.0.0.1:$bp/health"
                if ($b.session -eq $id -and (Fetch-Json "http://127.0.0.1:$tp/csrf-token").token) { $ready = $true; break }
            } catch { }
            # Some managed desktops disallow this launcher's HTTP client. Both processes also identify their own bound listeners.
            $readyFile = "$stop.ready"
            if ([IO.File]::Exists($readyFile) -and [IO.File]::ReadAllText($readyFile) -eq $id) {
                $output = Get-Content -LiteralPath (Join-Path $state 'tavern.out.log') -Tail 18 -ErrorAction SilentlyContinue
                if ($output -match ("(?i)listening on IPv4:\s*127\.0\.0\.1:" + $tp + "\b")) { $ready = $true; break }
            }
            Start-Sleep -Milliseconds 300
        }
        if (!$ready) { throw '测试酒馆未能就绪。查看 session\tavern.err.log、tavern.out.log 和 bridge.err.log。' }
    } catch { Stop-Local $r; throw }
    [IO.File]::WriteAllText((Join-Path $state 'tavern-url.txt'),$url,$utf8)
    if (!$NoUI) { Start-Process $url }
    return "测试酒馆已就绪。$url"
}
function Stop-Gateway($g) {
    if ($null -eq $g) { return }
    Stop-Owned $g.tunnel; Stop-Owned $g.gateway
    [IO.File]::Delete($gatewayFile)
    [IO.File]::Delete((Join-Path $state 'gemini-url.txt'))
}
function Test-Mcp([string]$url) {
    $payload = '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"TavernGeminiKit","version":"1.0"}}}'
    try { $v = Fetch-Json $url $payload; return $v.jsonrpc -eq '2.0' -and $v.result.protocolVersion -eq '2025-11-25' } catch { return $false }
}
function Copy-Endpoint([string]$url) {
    try { Set-Clipboard -Value $url -ErrorAction Stop; return '本次完整 MCP 地址已复制。粘到 Gemini 的「MCP 服务器 URL」，然后点下一步。' }
    catch { return '剪贴板暂不可用。完整 MCP 地址保存在本包的 session\gemini-url.txt。请复制一整行。' }
}
function Connect-Gateway {
    $r = Read-Json $runFile
    if (!(Owned $r.bridge) -or !(Owned $r.tavern)) { throw '先双击「01 启动测试酒馆」。' }
    $g = Read-Json $gatewayFile
    $saved = Join-Path $state 'gemini-url.txt'
    if ((Owned $g.gateway) -and (Owned $g.tunnel) -and [IO.File]::Exists($saved)) {
        $current = [IO.File]::ReadAllText($saved).Trim()
        if (Test-Mcp $current) { return (Copy-Endpoint $current) }
        throw '这条正在运行的公网地址暂未通过握手。可以稍后再点 02；要换新地址，请先点 05 关闭，再点 01、02。'
    }
    if ($g) { Stop-Gateway $g }
    $gateDir = Join-Path $root 'gateway'
    $gateExe = Join-Path $gateDir 'gemlatch.exe'
    $cf = Join-Path $gateDir 'cloudflared.exe'
    $p = Free-Port 3036
    $keyFile = Join-Path $state 'mcp.key'
    $g = [ordered]@{port=$p; gateway=$null; tunnel=$null}
    try {
        $g.gateway = Start-Hidden $gateExe @('--root',$shared,'--host','127.0.0.1','--port',"$p",'--allowlist',(Join-Path $gateDir 'allowlist.toml'),'--key-file',$keyFile) $gateDir 'gateway'
        Save-Json $gatewayFile $g
        $healthy = $false
        foreach ($i in 1..28) {
            if (!(Owned $g.gateway)) { break }
            try { if ((Fetch-Json "http://127.0.0.1:$p/health").status -eq 'ok') { $healthy=$true; break } } catch { }
            Start-Sleep -Milliseconds 250
        }
        if (!$healthy) { throw '本地 MCP 网关未能启动。详见 session\gateway.err.log。' }
        $key = [IO.File]::ReadAllText($keyFile).Trim()
        if ($key -cnotmatch '^[A-Za-z0-9_-]{43}$') { throw '本地网关未生成有效的私密路径。' }
        $g.tunnel = Start-Hidden $cf @('tunnel','--no-autoupdate','--protocol','http2','--url',"http://127.0.0.1:$p") $gateDir 'tunnel'
        Save-Json $gatewayFile $g
        $verified = $false; $url = $null
        $timer = [Diagnostics.Stopwatch]::StartNew()
        while ($timer.Elapsed.TotalSeconds -lt 70) {
            if (!(Owned $g.gateway) -or !(Owned $g.tunnel)) { break }
            try {
                $log = [IO.File]::Open((Join-Path $state 'tunnel.err.log'),'Open','Read','ReadWrite')
                try { $reader = [IO.StreamReader]::new($log); try { $s = $reader.ReadToEnd() } finally { $reader.Dispose() } } finally { $log.Dispose() }
                $m = [regex]::Match($s,'https://[a-z0-9-]+\.trycloudflare\.com\b')
                if ($m.Success) { $url = $m.Value + '/mcp/' + $key; if (Test-Mcp $url) { $verified=$true; break } }
            } catch { }
            Start-Sleep -Milliseconds 550
        }
        if (!$verified) { throw '未通过公网 MCP 握手。本地酒馆仍可用；可先双击 03 自检。隧道详情在 session\tunnel.err.log。' }
        [IO.File]::WriteAllText($saved,$url,$utf8)
    } catch { Stop-Gateway $g; throw }
    return (Copy-Endpoint $url)
}

$sha = [Security.Cryptography.SHA256]::Create()
try { $hash = [BitConverter]::ToString($sha.ComputeHash($utf8.GetBytes($root.ToLowerInvariant()))).Replace('-','') } finally { $sha.Dispose() }
$mutex = [Threading.Mutex]::new($false, "Local\TavernGeminiKit-$hash")
$locked = $false
try {
    try { $locked = $mutex.WaitOne(1000) } catch [Threading.AbandonedMutexException] { $locked = $true }
    if (!$locked) { throw '上一项操作还在进行。酒馆首次启动或公网连接可能需要约一分钟。' }
    switch ($Action) {
        'Start' { $result = Start-Local; if ($NoUI) { Tell $result } }
        'Connect' { Tell (Connect-Gateway) }
        'Choose' { $st = Find-Tavern -forceChoice; Tell "已记住酒馆目录 $st。下次启动生效。" }
        { $_ -in @('Demo','Verify') } {
            $r = Read-Json $runFile
            $st = Find-Tavern
            $node = Find-Node $st
            $mode = if ($Action -eq 'Demo') { 'demo' } else { 'verify' }
            if ($mode -eq 'demo' -and !(Owned $r.bridge)) { throw '请先启动测试酒馆。' }
            Tell (Run-Node $node @((Join-Path $PSScriptRoot 'verify.cjs'),$mode,$shared,(Join-Path $state 'data\default-user\chats')))
        }
        'Stop' {
            Stop-Gateway (Read-Json $gatewayFile)
            $r = Read-Json $runFile
            Stop-Local $r
            $msg = '测试服务已关闭，聊天、队列和回执保存在 session。'
            if ($r -and [IO.File]::Exists((Join-Path $state 'original-api.json'))) { $msg += [Environment]::NewLine + (Run-Node $r.node @((Join-Path $PSScriptRoot 'prepare.cjs'),'--compare',$state)) }
            Tell $msg
        }
    }
} catch {
    $script:bad = $true
    Tell ($_.Exception.Message)
} finally {
    if ($locked) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
if ($script:bad) { exit 1 }
