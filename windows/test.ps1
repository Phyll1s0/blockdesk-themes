# Build and exercise the Windows edition. The host uses an isolated profile.
[CmdletBinding()]
param(
    [string]$BuildRoot=(Join-Path $PSScriptRoot '..\..\winbuild'),
    [switch]$RefreshWorlds,
    [switch]$WithInstaller
)
$ErrorActionPreference='Stop'
$utf8=[Text.UTF8Encoding]::new($false)
$OutputEncoding=[Console]::OutputEncoding=$utf8
$root=[IO.Path]::GetFullPath($BuildRoot)
$app=Join-Path $root 'app'
& "$PSScriptRoot\build.ps1" -BuildRoot $root -Verify -RefreshWorlds:$RefreshWorlds
$oldApp=$env:SCENE_APP
try {
    $env:SCENE_APP=$app
    & "$app\runtime\python.exe" -X utf8 -I -B "$PSScriptRoot\tests\test_service.py"
    if ($LASTEXITCODE) {throw 'Windows theme engine tests failed.'}
} finally { $env:SCENE_APP=$oldApp }

$out=Join-Path $root ('qa-'+[guid]::NewGuid().ToString('N').Substring(0,8))
$sample=Join-Path $out 'profile\sample'
foreach($folder in '资料','相册') { [void][IO.Directory]::CreateDirectory("$sample\$folder") }
foreach($file in '旅行日记.md','灯塔.png','片段.mp4','海浪录音.wav','收藏.zip','资料.pdf','笔记.txt','草稿.psd','收支.xlsx','说明.docx'){
    [IO.File]::WriteAllText("$sample\$file",'测试',$utf8)
}
foreach($id in 'Code','Cursor'){
    $folder="$out\profile\mock\roaming\$id\User"
    [void][IO.Directory]::CreateDirectory($folder)
    [IO.File]::WriteAllText("$folder\settings.json",'{}',$utf8)
}
Write-Output "UI test directory: $out"
$process=Start-Process -FilePath "$app\ScenePack.exe" -ArgumentList "--verify `"$out`"" -WindowStyle Hidden -PassThru
if(!$process.WaitForExit(150000)){
    $process.Kill()
    throw 'The isolated WebView2 test did not finish.'
}
$process.Refresh()
if(Test-Path -LiteralPath "$out\profile\ScenePack.log"){
    Get-Content -LiteralPath "$out\profile\ScenePack.log" -Encoding UTF8 -Tail 30
}
if(!(Test-Path -LiteralPath "$out\result.json")){throw "No UI test report, exit $($process.ExitCode)"}
$report=Get-Content -LiteralPath "$out\result.json" -Encoding UTF8 -Raw | ConvertFrom-Json
if(!$report.ok -or $process.ExitCode){throw "UI regression failed. $($report.error) $($report.toast)"}
if(Get-ChildItem -LiteralPath "$out\profile\Media\inputs" -File){throw 'Dangling studio input files'}
$links=@(Get-ChildItem -LiteralPath "$out\profile\links" -File -Filter '*.lnk' -Recurse)
if($links.Count -lt 4){throw 'No Explorer shortcut samples'}
$shell=New-Object -ComObject WScript.Shell
foreach($link in $links){
    $sc=$shell.CreateShortcut($link.FullName)
    try{
        $original=Join-Path $sample $link.BaseName
        if($sc.TargetPath -ne $original -or $sc.Arguments){throw 'Incorrect Explorer shortcut'}
        if((Test-Path -LiteralPath $original -PathType Leaf) -and [IO.File]::ReadAllText($original,$utf8) -ne '测试'){throw 'Original was changed'}
        $ico=($sc.IconLocation -split ',\s*0$')[0].Trim('"')
        if(!(Test-Path -LiteralPath $ico -PathType Leaf)){throw 'Missing ICO file'}
        $bytes=[IO.File]::ReadAllBytes($ico)
        if([BitConverter]::ToUInt16($bytes,2) -ne 1 -or $bytes[22] -ne 137){throw 'Invalid icon'}
    } finally { [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($sc) }
}
[void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($shell)
Write-Output "Verified $($links.Count) themed Explorer shortcuts, targets, icons and original files."
foreach($shot in $report.shots){
    if(!(Test-Path -LiteralPath "$out\$shot.png")){throw "Missing UI test screen $shot"}
}
Write-Output "Native and UI tests passed, $($report.shots.Count) captures. Report at $out\result.json"
[IO.File]::WriteAllText((Join-Path $root 'last-test.txt'),$out,$utf8)
if($WithInstaller){& "$PSScriptRoot\package.ps1" -BuildRoot $root -TestInstaller}
