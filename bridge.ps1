# Scripture Studio Bridge for Windows - by David M / iStream Live (istreamlive.net)
# The same tiny local web server as bridge.pl on Mac, written for Windows PowerShell
# (built into Windows 10 and 11, nothing to install).
#   Panel:    http://localhost:7777/
#   Display:  http://localhost:7777/display
# Close this window to stop it.
param([switch]$Open)

$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$port = 7777
if ($env:SS_PORT) { $port = [int]$env:SS_PORT }

# ---- find a free port (7777 ... 7797), only on this computer ----
$listener = $null
for ($p = $port; $p -le $port + 20; $p++) {
    try {
        $l = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, $p)
        $l.Start(64)
        $listener = $l; $port = $p; break
    } catch { }
}
if (-not $listener) { Write-Host "Could not start: ports $port-$($port + 20) are busy."; Read-Host 'Press Enter to close'; exit 1 }

# ---- where songs and pictures are kept ----
$dataDir = Join-Path $env:APPDATA 'Scripture Studio'
$backups = Join-Path $dataDir 'backups'
$media = Join-Path $dataDir 'media'
foreach ($d in @($dataDir, $backups, $media)) { if (-not (Test-Path $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null } }
$songsFile = Join-Path $dataDir 'songs.json'

$types = @{ html = 'text/html; charset=utf-8'; js = 'text/javascript'; css = 'text/css'; png = 'image/png'; jpg = 'image/jpeg';
            jpeg = 'image/jpeg'; svg = 'image/svg+xml'; json = 'application/json'; txt = 'text/plain; charset=utf-8'; webp = 'image/webp' }
$utf8 = New-Object System.Text.UTF8Encoding($false)
$script:state = $null      # last STATE message from the panel (bytes)
$script:seq = 0
$script:seen = @{}

Write-Host ''
Write-Host '  * Scripture Studio Bridge is running (Windows)'
Write-Host '  ---------------------------------------------'
Write-Host "  Control panel : http://localhost:$port/"
Write-Host "  Display URL   : http://localhost:$port/display"
Write-Host '  (vMix: Add Input > Web Browser > paste the Display URL)'
Write-Host ''
Write-Host "  Songs and pictures are saved in: $dataDir"
Write-Host '  Keep this window open while you stream. Close it to stop.'
Write-Host ''

if ($Open) {
    $u = "http://localhost:$port/"
    $cands = @("$env:ProgramFiles\Google\Chrome\Application\chrome.exe", "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
               "$env:LocalAppData\Google\Chrome\Application\chrome.exe", "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
               "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe")
    $br = $cands | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
    if ($br) { Start-Process -FilePath $br -ArgumentList "--app=$u", '--window-size=1400,860' } else { Start-Process $u }
}

function Send-Reply($stream, [int]$code, [string]$type, [byte[]]$body, [string]$extra) {
    $msgs = @{ 200 = 'OK'; 204 = 'No Content'; 400 = 'Bad Request'; 403 = 'Forbidden'; 404 = 'Not Found'; 405 = 'Method Not Allowed' }
    if (-not $body) { $body = [byte[]]@() }
    $head = "HTTP/1.1 $code $($msgs[$code])`r`nContent-Type: $type`r`nContent-Length: $($body.Length)`r`n" +
            "Cache-Control: no-store`r`nAccess-Control-Allow-Origin: *`r`nAccess-Control-Expose-Headers: X-Seq`r`nConnection: close`r`n$extra`r`n"
    $hb = [System.Text.Encoding]::ASCII.GetBytes($head)
    $stream.Write($hb, 0, $hb.Length)
    if ($body.Length) { $stream.Write($body, 0, $body.Length) }
    $stream.Flush()
}
function Text([string]$s) { return $utf8.GetBytes($s) }

function Handle-Client($client) {
    $client.ReceiveTimeout = 20000; $client.SendTimeout = 20000
    $stream = $client.GetStream()
    # ---- read the request head ----
    $buf = New-Object byte[] 65536
    $ms = New-Object System.IO.MemoryStream
    $headEnd = -1
    while ($headEnd -lt 0) {
        $n = $stream.Read($buf, 0, $buf.Length)
        if ($n -le 0) { return }
        $ms.Write($buf, 0, $n)
        $all = $ms.ToArray()
        for ($i = [Math]::Max(0, $all.Length - $n - 3); $i -le $all.Length - 4; $i++) {
            if ($all[$i] -eq 13 -and $all[$i + 1] -eq 10 -and $all[$i + 2] -eq 13 -and $all[$i + 3] -eq 10) { $headEnd = $i; break }
        }
        if ($all.Length -gt 1048576 -and $headEnd -lt 0) { return }
    }
    $all = $ms.ToArray()
    $headText = [System.Text.Encoding]::ASCII.GetString($all, 0, $headEnd)
    $lines = $headText -split "`r`n"
    $first = $lines[0] -split ' '
    $method = $first[0]; $target = if ($first.Length -gt 1) { $first[1] } else { '/' }
    $h = @{}
    $rest = if ($lines.Length -gt 1) { $lines[1..($lines.Length - 1)] } else { @() }
    foreach ($ln in $rest) { $k = $ln.IndexOf(':'); if ($k -gt 0) { $h[$ln.Substring(0, $k).Trim().ToLower()] = $ln.Substring($k + 1).Trim() } }
    # ---- read the body ----
    $len = 0; if ($h.ContainsKey('content-length')) { [int]::TryParse($h['content-length'], [ref]$len) | Out-Null }
    if ($len -gt 40000000) { $len = 40000000 }
    $start = $headEnd + 4
    $body = New-Object byte[] $len
    $have = [Math]::Min($len, $all.Length - $start)
    if ($have -gt 0) { [Array]::Copy($all, $start, $body, 0, $have) }
    while ($have -lt $len) { $n = $stream.Read($body, $have, $len - $have); if ($n -le 0) { break }; $have += $n }

    $path = $target; $query = ''
    $qi = $target.IndexOf('?'); if ($qi -ge 0) { $path = $target.Substring(0, $qi); $query = $target.Substring($qi + 1) }
    $q = @{}
    foreach ($pair in ($query -split '&')) { if ($pair) { $kv = $pair -split '=', 2; $q[$kv[0]] = if ($kv.Length -gt 1) { [Uri]::UnescapeDataString($kv[1]) } else { '' } } }

    if ($method -eq 'OPTIONS') { Send-Reply $stream 204 'text/plain' $null "Access-Control-Allow-Methods: GET, POST, DELETE`r`nAccess-Control-Allow-Headers: Content-Type`r`n"; return }

    if ($path -eq '/api/state') {
        if ($method -eq 'POST') { $script:state = $body; $script:seq++; Send-Reply $stream 200 'application/json' (Text "{`"ok`":true,`"seq`":$($script:seq)}") ''; return }
        $who = if ($q['who']) { $q['who'] -replace '[^\w-]', '' } else { 'display' }
        $script:seen[$who] = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
        $since = 0; [int]::TryParse([string]$q['since'], [ref]$since) | Out-Null
        if (-not $script:state -or $since -ge $script:seq) { Send-Reply $stream 204 'text/plain' $null ''; return }
        Send-Reply $stream 200 'application/json; charset=utf-8' $script:state "X-Seq: $($script:seq)`r`n"; return
    }
    if ($path -eq '/api/songs') {
        if ($method -eq 'POST') {
            $txt = $utf8.GetString($body)
            if ($txt -notmatch '^\s*\{' -or $txt -notmatch '"songs"') { Send-Reply $stream 400 'text/plain' (Text 'Bad data') ''; return }
            $day = (Get-Date).ToString('yyyy-MM-dd')
            $bk = Join-Path $backups "songs-$day.json"
            if ((Test-Path $songsFile) -and -not (Test-Path $bk)) {
                Copy-Item $songsFile $bk -Force
                $old = @(Get-ChildItem $backups -Filter 'songs-*.json' | Sort-Object Name)
                if ($old.Count -gt 30) { $old[0..($old.Count - 31)] | Remove-Item -Force }
            }
            [System.IO.File]::WriteAllBytes("$songsFile.tmp", $body)
            Move-Item -Force "$songsFile.tmp" $songsFile
            Send-Reply $stream 200 'application/json' (Text '{"ok":true}') ''; return
        }
        if (Test-Path $songsFile) { Send-Reply $stream 200 'application/json; charset=utf-8' ([System.IO.File]::ReadAllBytes($songsFile)) ''; return }
        Send-Reply $stream 200 'application/json' (Text '{"songs":[],"deleted":{}}') ''; return
    }
    if ($path -eq '/api/media') {
        # pictures shown by the panel - kept so vMix, OBS in another browser, or another app can load them
        $id = [string]$q['id']
        if ($id -notmatch '^[\w-]{4,64}$') { Send-Reply $stream 400 'text/plain' (Text 'Bad id') ''; return }
        $exts = @('png', 'jpg', 'webp')
        if ($method -eq 'POST') {
            if ($body.Length -eq 0) { Send-Reply $stream 400 'text/plain' (Text 'Empty') ''; return }
            $ct = [string]$h['content-type']
            $ext = if ($ct -match 'png') { 'png' } elseif ($ct -match 'webp') { 'webp' } else { 'jpg' }
            foreach ($e in $exts) { if ($e -ne $ext) { $f = Join-Path $media "$id.$e"; if (Test-Path $f) { Remove-Item $f -Force } } }
            $f = Join-Path $media "$id.$ext"
            [System.IO.File]::WriteAllBytes("$f.tmp", $body); Move-Item -Force "$f.tmp" $f
            Send-Reply $stream 200 'application/json' (Text '{"ok":true}') ''; return
        }
        if ($method -eq 'DELETE' -or $q['delete'] -eq '1') {
            foreach ($e in $exts) { $f = Join-Path $media "$id.$e"; if (Test-Path $f) { Remove-Item $f -Force } }
            Send-Reply $stream 200 'application/json' (Text '{"ok":true}') ''; return
        }
        foreach ($e in $exts) {
            $f = Join-Path $media "$id.$e"
            if (Test-Path $f) { $data = if ($method -eq 'HEAD') { $null } else { [System.IO.File]::ReadAllBytes($f) }; Send-Reply $stream 200 $types[$e] $data ''; return }
        }
        Send-Reply $stream 404 'text/plain' (Text 'Not found') ''; return
    }
    if ($path -eq '/api/status') {
        $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
        $list = ($script:seen.Keys | Sort-Object | ForEach-Object { "`"$_`":$($now - $script:seen[$_])" }) -join ','
        Send-Reply $stream 200 'application/json' (Text "{`"ok`":true,`"seq`":$($script:seq),`"port`":$port,`"seen`":{$list}}") ''; return
    }
    if ($method -ne 'GET' -and $method -ne 'HEAD') { Send-Reply $stream 405 'text/plain' (Text 'Method not allowed') ''; return }

    $file = if ($path -eq '/' -or $path -eq '/panel') { 'Scripture-Studio.html' } elseif ($path -eq '/display') { 'Scripture-Studio-Display.html' } else { [Uri]::UnescapeDataString($path.TrimStart('/')) }
    if (-not $file -or $file -match '\.\.' -or $file -match '[\\:]') { Send-Reply $stream 404 'text/plain' (Text 'Not found') ''; return }
    $full = Join-Path $here ($file -replace '/', '\')
    if (-not (Test-Path $full -PathType Leaf)) { Send-Reply $stream 404 'text/plain' (Text 'Not found') ''; return }
    $ext = [IO.Path]::GetExtension($full).TrimStart('.').ToLower()
    $type = if ($types.ContainsKey($ext)) { $types[$ext] } else { 'application/octet-stream' }
    $data = if ($method -eq 'HEAD') { $null } else { [System.IO.File]::ReadAllBytes($full) }
    Send-Reply $stream 200 $type $data ''
}

while ($true) {
    $client = $listener.AcceptTcpClient()
    try { Handle-Client $client } catch { } finally { try { $client.Close() } catch { } }
}
