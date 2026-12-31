#requires -Version 5.1
# Windynamic auto-update (dot-sourced): check GitHub Releases, download, apply, restart.
# 红线：只覆盖程序文件；config/ 与 logs/ 永不覆盖；应用前备份旧文件到 %LOCALAPPDATA%\Windynamic\backup。

function Get-WdVersionFile {
    $vpath = Join-Path $script:WdRoot 'version.json'
    $defaults = @{ version = $script:WdVersion; repo = 'MC-Creator-Jerry/Windynamic'; releaseAsset = 'Windynamic.zip'; checkOnStart = $true }
    if (Test-Path -LiteralPath $vpath) {
        try {
            $raw = Get-Content -LiteralPath $vpath -Raw -Encoding UTF8 | ConvertFrom-Json
            $h = ConvertTo-WdHashtable $raw
            foreach ($k in @($h.Keys)) { $defaults[$k] = $h[$k] }
        } catch { }
    }
    return $defaults
}

function Compare-WdVersion {
    # 返回 1 = A 比 B 新；0 = 相同/无法比较；-1 = A 比 B 旧
    param([string]$A, [string]$B)
    try {
        $va = [version](($A -replace '^v', '').Trim())
        $vb = [version](($B -replace '^v', '').Trim())
        if ($va -gt $vb) { return 1 }
        if ($va -lt $vb) { return -1 }
        return 0
    } catch {
        if ($A -eq $B) { return 0 }
        return 0
    }
}

function Get-WdUpdateRepo {
    if ($script:WdCfg -and $script:WdCfg.update -and $script:WdCfg.update.repo) { return [string]$script:WdCfg.update.repo }
    return [string](Get-WdVersionFile).repo
}

function Get-WdLatestRelease {
    $repo = Get-WdUpdateRepo
    if (-not $repo) { return $null }
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $headers = @{ 'User-Agent' = 'Windynamic-Updater'; 'Accept' = 'application/vnd.github+json' }
        return Invoke-RestMethod -Uri ('https://api.github.com/repos/' + $repo + '/releases/latest') -Headers $headers -TimeoutSec 15
    } catch {
        Write-WdLog ("update check failed: " + $_.Exception.Message)
        return $null
    }
}

function Invoke-WdCheckUpdate {
    # 返回 @{ Status = 'latest'|'available'|'error'|'disabled'; Message; Latest; AssetUrl }
    $res = @{ Status = 'error'; Message = '更新检查失败'; Latest = ''; AssetUrl = '' }
    if (-not $script:WdCfg.update.enabled) { $res.Status = 'disabled'; $res.Message = '自动更新已关闭'; return $res }
    $rel = Get-WdLatestRelease
    if (-not $rel) { $res.Message = '更新源不可用（仓库未发布或网络不可达）'; return $res }
    $latest = [string]$rel.tag_name
    $res.Latest = $latest
    $vf = Get-WdVersionFile
    $cmp = Compare-WdVersion $latest $script:WdVersion
    if ($cmp -le 0) { $res.Status = 'latest'; $res.Message = ('已是最新版本 ' + $script:WdVersion); return $res }
    $assetName = [string]$vf.releaseAsset
    if ((Get-WdArch) -eq 'ARM64' -and $vf.ContainsKey('armAsset') -and [string]$vf.armAsset -ne '') { $assetName = [string]$vf.armAsset }
    $res.Note = ''
    if ((Get-WdArch) -eq 'ARM64') { $res.Note = 'ARM64 版本为实验性构建，未做实机测试' }
    $asset = @($rel.assets) | Where-Object { $_.name -eq $assetName } | Select-Object -First 1
    if (-not $asset) {
        $asset = @($rel.assets) | Where-Object { $_.name -like '*.zip' } | Select-Object -First 1
    }
    $res.Status = 'available'
    $res.Message = ('发现新版本 ' + $latest)
    if ($asset) { $res.AssetUrl = [string]$asset.browser_download_url }
    return $res
}

function Invoke-WdApplyUpdate {
    param([string]$AssetUrl, [switch]$Restart)
    # 返回 @{ ok; message }
    if (-not $AssetUrl) { return @{ ok = $false; message = '没有可下载的更新包' } }
    $tmp = Join-Path $env:LOCALAPPDATA 'Windynamic\update.tmp'
    try {
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
        New-Item -ItemType Directory -Path $tmp -Force | Out-Null
        $zip = Join-Path $tmp 'update.zip'
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -Uri $AssetUrl -OutFile $zip -UseBasicParsing -TimeoutSec 180
        if (-not (Test-Path -LiteralPath $zip)) { return @{ ok = $false; message = '更新包下载失败' } }

        $extract = Join-Path $tmp 'extract'
        Expand-Archive -Path $zip -DestinationPath $extract -Force
        $src = $extract
        if (Test-Path (Join-Path $extract 'Windynamic\Windynamic.ps1')) { $src = Join-Path $extract 'Windynamic' }
        elseif (Test-Path (Join-Path $extract 'windynamic\Windynamic.ps1')) { $src = Join-Path $extract 'windynamic' }
        if (-not (Test-Path -LiteralPath (Join-Path $src 'Windynamic.ps1'))) { return @{ ok = $false; message = '更新包缺少 Windynamic.ps1' } }

        $backup = Join-Path $env:LOCALAPPDATA ('Windynamic\backup\' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
        New-Item -ItemType Directory -Path $backup -Force | Out-Null
        $files = Get-ChildItem -LiteralPath $src -Recurse -File
        foreach ($f in $files) {
            $rel = $f.FullName.Substring($src.Length).TrimStart('\', '/')
            if ($rel -like 'config\*' -or $rel -like 'logs\*' -or $rel -like 'config/*' -or $rel -like 'logs/*') { continue }
            $dest = Join-Path $script:WdRoot $rel
            $ddir = Split-Path -Parent $dest
            if (-not (Test-Path -LiteralPath $ddir)) { New-Item -ItemType Directory -Path $ddir -Force | Out-Null }
            if (Test-Path -LiteralPath $dest) {
                $b = Join-Path $backup $rel
                $bdir = Split-Path -Parent $b
                if (-not (Test-Path -LiteralPath $bdir)) { New-Item -ItemType Directory -Path $bdir -Force | Out-Null }
                try { Copy-Item -LiteralPath $dest -Destination $b -Force } catch { }
            }
            Copy-Item -LiteralPath $f.FullName -Destination $dest -Force
        }
        Write-WdLog ("update applied from " + $AssetUrl)
        return @{ ok = $true; message = '更新已安装' }
    } catch {
        Write-WdLog ("update apply failed: " + $_.Exception.Message)
        return @{ ok = $false; message = ('更新失败：' + $_.Exception.Message) }
    }
}

function Restart-WdApp {
    # 关键：先等旧进程（持有单实例互斥体）退出，新进程再启动，避免新实例被单实例检查直接退出或产生双托盘图标
    $script = Join-Path $script:WdRoot 'Windynamic.ps1'
    try {
        Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', $script, '-WaitForPid', [string]$PID) -WindowStyle Hidden
    } catch { Write-WdLog ("restart failed: " + $_.Exception.Message) }
}
