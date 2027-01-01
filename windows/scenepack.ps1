# ScenePack Windows launcher v1.1 (UTF-8)
$ErrorActionPreference = 'Stop'
$app = if (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'ScenePack.exe')) {
    $PSScriptRoot
} else { Join-Path $env:LOCALAPPDATA 'Programs\ScenePack\Desktop' }
$data = Join-Path $env:LOCALAPPDATA 'ScenePack'
$program = Join-Path $app 'ScenePack.exe'
$python = Join-Path $app 'runtime\python.exe'
$entry = Join-Path $app 'engine\pack.py'

function Get-SceneThemes {
    foreach ($base in @((Join-Path $app 'Worlds'),(Join-Path $data 'Themes'))) {
        $index = Join-Path $base 'index.json'
        if (!(Test-Path -LiteralPath $index)) { continue }
        $catalog = Get-Content -LiteralPath $index -Encoding UTF8 -Raw | ConvertFrom-Json
        $cards = if ($base -eq (Join-Path $app 'Worlds')) { Join-Path $app 'ui\worlds' } else { Join-Path $data 'Media' }
        foreach ($row in $catalog.PSObject.Properties) {
            if ($row.Name -notmatch '^[a-f0-9]{64}$') { continue }
            $card = Join-Path $cards ($row.Name + '\card.json')
            if (!(Test-Path -LiteralPath $card)) { continue }
            $theme = Get-Content -LiteralPath $card -Encoding UTF8 -Raw | ConvertFrom-Json
            [pscustomobject]@{Name=$theme.name; Version=$theme.version; Format=$theme.format; Key=$row.Name; Path=(Join-Path $base $row.Value)}
        }
    }
}
function Open-ScenePack([string] $Parameter) {
    if (!(Test-Path -LiteralPath $program)) { throw '没有找到景匣。请重新安装，或从完整的解压目录运行。' }
    if ($Parameter) { Start-Process -FilePath $program -WorkingDirectory $app -ArgumentList $Parameter }
    else { Start-Process -FilePath $program -WorkingDirectory $app }
}
$action = if ($args.Count) { [string]$args[0] } else { 'open' }
if ($action -in 'help','--help','-h') {
    Write-Output @'
景匣 ScenePack  |  Windows 桌面版
  scenepack                                打开场景
  scenepack desktop                        启用或恢复互动桌面
  scenepack native                         临时显示原桌面
  scenepack window                         关闭互动桌面，切回窗口模式
  scenepack open '海岸 来信.scenepack'        检查并收藏主题包
  scenepack apps                           打开应用图鉴
  scenepack studio                         打开主题创作台
  scenepack library                        打开主题库
  scenepack files                          打开文件柜
  scenepack settings                       打开设置
  scenepack status                         查看运行状态
  scenepack list                           列出主题名、版本和路径
  scenepack switch '星港总站'                启用已收藏的主题
  scenepack demo tidal                     查看潮汐电台
  scenepack examples                       列出六套内置样例的路径
  scenepack init '海岸 来信'                 生成创作目录
  scenepack make '海岸 来信' '海岸.scenepack'  制作可分享主题
  scenepack check '海岸.scenepack'           校验主题包
  scenepack plan '海岸.scenepack' --thumbs '预览'
  scenepack guide                          阅读离线创作指南
  scenepack off                            打开恢复与退出设置
  scenepack quit                           退出运行中的景匣
'@
    return
}
if ($action -in 'list','examples') {
    if ($action -eq 'examples') { Get-ChildItem -LiteralPath (Join-Path $app 'Worlds') -Filter '*.scenepack' -File | Select-Object -ExpandProperty FullName }
    else { Get-SceneThemes }
    return
}
if ($action -eq 'status') {
    $status = Join-Path $data 'runtime.json'
    $running = $false
    # The host replaces the record atomically. Permit deletion while reading
    # and tolerate the short interval between replacement and a status query.
    for ($attempt=0; $attempt -lt 4; $attempt++) {
        try {
            $share=[IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete
            $stream=[IO.File]::Open($status,[IO.FileMode]::Open,[IO.FileAccess]::Read,$share)
            try {
                $reader=[IO.StreamReader]::new($stream,[Text.Encoding]::UTF8)
                try { $info=$reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
            } finally { $stream.Dispose() }
            $process=Get-Process -Id $info.pid -ErrorAction SilentlyContinue
            $running=$null -ne $process -and $process.ProcessName -eq 'ScenePack'
            break
        } catch [System.IO.IOException] {
            if ($attempt -lt 3) { Start-Sleep -Milliseconds 35 }
        }
    }
    if ($running) { $info }
    else { [pscustomobject]@{running=$false; installed=(Test-Path -LiteralPath $program); themes=@(Get-SceneThemes).Count; path=$program} }
    return
}
if ($action -eq 'quit') {
    $p=Start-Process -FilePath $program -WorkingDirectory $app -ArgumentList '--quit' -WindowStyle Hidden -PassThru
    [void]$p.WaitForExit(5000)
    return
}
if ($action -in 'apps','inventory','library','studio','files','settings','off','undo','motion','links','restore','native','window' -or ($action -eq 'desktop' -and $args.Count -eq 1)) {
    if ($action -eq 'off') { $action = 'restore' }
    Open-ScenePack "--$action"
    return
}
if ($action -in 'demo','switch') {
    $name = [string]$args[1]
    if ($action -eq 'demo') {
        if ($name -in 'tidal','radio') { $name = '潮汐电台' }
        elseif ($name -in 'block','wild') { $name = '方块原野' }
        else { $name = '星港总站' }
    }
    if (!$name) { throw '请指定完整主题名或编号。' }
    $match = @(Get-SceneThemes | Where-Object { $_.Name -eq $name -or $_.Key -eq $name })
    if ($match.Count -ne 1) { throw '没有唯一匹配的主题，请用 scenepack list 查看并指定编号。' }
    Open-ScenePack ("--theme " + $match[0].Key)
    return
}
if ($action -in 'open','desktop','import','apply' -or $action -match '\.(scenepack|blockskin)$') {
    $inputPath = if ($action -match '\.(scenepack|blockskin)$') { $action } else { [string]$args[1] }
    if ($inputPath) {
        $file = Get-Item -LiteralPath $inputPath
        if ($file.PSIsContainer -or $file.Extension -notin '.scenepack','.blockskin') { throw '请选择 .scenepack 或 .blockskin。' }
        Open-ScenePack ('"' + $file.FullName + '"')
    } else { Open-ScenePack }
    return
}
if ($action -eq 'uninstall') {
    $tool = Join-Path (Split-Path -Parent $app) 'ScenePack.Remove.exe'
    if (!(Test-Path -LiteralPath $tool)) { throw '便携版可退出后手动删除解压目录。请先在设置里恢复外观。' }
    Start-Process -FilePath $tool
    return
}
$previous = [Console]::OutputEncoding
try {
    [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
    & $python -I -B -X utf8 $entry @args
    $statusCode = $LASTEXITCODE
} finally { [Console]::OutputEncoding = $previous }
exit $statusCode
