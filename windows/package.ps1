# Build a self-contained x64 desktop release, portable zip and current-user installer.
[CmdletBinding()]
param(
    [string] $BuildRoot = (Join-Path $PSScriptRoot '..\..\winbuild'),
    [string] $OutputDirectory = (Join-Path $PSScriptRoot '..\..\winbuild\packages'),
    [switch] $TestInstaller
)
$ErrorActionPreference = 'Stop'
$utf8=[Text.UTF8Encoding]::new($false)
$OutputEncoding=[Console]::OutputEncoding=$utf8
$work = [IO.Path]::GetFullPath($BuildRoot)
$dest = [IO.Path]::GetFullPath($OutputDirectory)
[void][IO.Directory]::CreateDirectory($dest)
$target = 'release-'+[Guid]::NewGuid().ToString('N').Substring(0,8)
& "$PSScriptRoot\build.ps1" -BuildRoot $work -Target $target
$app = Join-Path $work $target
[IO.File]::WriteAllText((Join-Path $work 'last-release.txt'),$app,$utf8)
if (Test-Path -LiteralPath "$app\verify.js") { throw 'Do not ship the QA harness' }
$zip = Join-Path $dest 'ScenePack-Windows-x64.zip'
$setup = Join-Path $dest 'ScenePack-Setup-x64.exe'
$remove = Join-Path $work 'ScenePack.Remove.exe'
$manifest = Join-Path $work 'app.sha256'
$files = [IO.Directory]::GetFiles($app,'*',[IO.SearchOption]::AllDirectories)
[Array]::Sort($files,[StringComparer]::OrdinalIgnoreCase)
$records = foreach($file in $files) {
    (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash + '  ' + $file.Substring($app.Length+1).Replace('\','/')
}
[IO.File]::WriteAllText($manifest,($records -join "`n")+"`n",$utf8)
Add-Type -AssemblyName System.IO.Compression.FileSystem
if(Test-Path -LiteralPath $zip){ Remove-Item -LiteralPath $zip }
[IO.Compression.ZipFile]::CreateFromDirectory($app,$zip,[IO.Compression.CompressionLevel]::Optimal,$false,[Text.Encoding]::UTF8)
$csc = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
$flags = @('/nologo','/optimize+','/target:winexe','/platform:x64','/codepage:65001','/utf8output',
    "/win32icon:$app\ScenePack.ico","/win32manifest:$PSScriptRoot\ScenePack.manifest",
    '/r:System.Windows.Forms.dll,System.Drawing.dll,System.Core.dll,Microsoft.CSharp.dll,System.IO.Compression.dll,System.IO.Compression.FileSystem.dll')
$sourceFile = "$PSScriptRoot\setup\Installer.cs"
& $csc @flags '/define:REMOVE' "/out:$remove" $sourceFile
if ($LASTEXITCODE) { throw 'Cannot compile the maintenance tool' }
$flags += @("/resource:$zip,app.zip","/resource:$manifest,app.sha256","/resource:$remove,remove.exe")
& $csc @flags "/out:$setup" $sourceFile
if ($LASTEXITCODE) { throw 'Cannot compile the installer' }
if ($TestInstaller) {
    $test = Join-Path $work 'setup-test.exe'
    & $csc @flags '/define:VERIFY_SETUP' "/out:$test" $sourceFile
    if ($LASTEXITCODE) { throw 'Cannot compile installer tests' }
    $profile = Join-Path $work ('setup-tests\'+$target+' 用户 A')
    $base = Join-Path $profile 'Programs\ScenePack\Desktop'
    $invokeTest = {
        param($operation)
        $result = Start-Process -FilePath $test -ArgumentList "$operation `"$profile`"" -Wait -PassThru -WindowStyle Hidden
        if ($result.ExitCode -ne 0) { throw (Get-Content -LiteralPath "$profile\setup.log" -Raw -Encoding UTF8) }
    }
    & $invokeTest 'install'
    if (!(Test-Path -LiteralPath "$base\ScenePack.exe")) { throw 'Installation did not complete' }
    $shell = New-Object -ComObject WScript.Shell
    $links = @(Get-ChildItem -LiteralPath "$profile\Desktop","$profile\Menu" -Filter '*.lnk')
    if ($links.Count -ne 6) { throw 'Start or desktop shortcuts missing' }
    $desktopLinks=@{'景匣 · 互动桌面'='--desktop';'景匣 · 显示原桌面'='--native'}
    foreach($link in $links){
        $check=$shell.CreateShortcut($link.FullName)
        if ($check.TargetPath -ne "$base\ScenePack.exe") { throw 'Shortcut has the wrong target' }
        if ($desktopLinks.ContainsKey($link.BaseName) -and $check.Arguments -ne $desktopLinks[$link.BaseName]) {
            throw 'Desktop action shortcut has the wrong argument'
        }
        [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($check)
    }
    [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($shell)
    $worlds = @(& "$base\scenepack.ps1" examples)
    if ($worlds.Count -ne 6) { throw 'Expected six example packages' }
    & "$base\runtime\python.exe" -I -B -X utf8 "$base\engine\pack.py" check $worlds[0] | Out-Null
    if ($LASTEXITCODE) { throw 'Portable theme validator failed' }
    [IO.File]::WriteAllText("$base\keep.txt",'user document',$utf8)
    [void][IO.Directory]::CreateDirectory("$profile\Data")
    $settings='{"active":"旧主题","byTheme":{"旧主题":{"pins":["a","b"],"phase":"night","roles":{"mail":"m"}}}}'
    [IO.File]::WriteAllText("$profile\Data\settings.json",$settings,$utf8)
    & $invokeTest 'install'
    if (!(Get-ChildItem -LiteralPath "$profile\Data\Removed" -Filter keep.txt -File -Recurse)) { throw 'Upgrade lost a local file' }
    & $invokeTest 'remove'
    if ((Test-Path -LiteralPath "$base\ScenePack.exe") -or (Test-Path -LiteralPath "$profile\bin\scenepack.ps1") -or
        (Get-ChildItem -LiteralPath "$profile\Desktop","$profile\Menu" -Filter '*.lnk')) { throw 'Failed to remove the test installation' }
    & $invokeTest 'install'
    if (!(Test-Path -LiteralPath "$base\ScenePack.exe")) { throw 'Reinstallation did not complete' }
    # Hold a file across the first rename, then release it while setup retries.
    $hold=[IO.File]::Open("$base\ScenePack.exe",[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::ReadWrite)
    $log="$profile\setup.log"
    $before=([IO.File]::ReadAllText($log,$utf8)).Length
    try {
        $retry=Start-Process -FilePath $test -ArgumentList "remove `"$profile`"" -WindowStyle Hidden -PassThru
        $until=[DateTime]::UtcNow.AddSeconds(20)
        do {
            Start-Sleep -Milliseconds 50
            $retried=[IO.File]::ReadAllText($log,$utf8).Substring($before).Contains('retry Windows-')
        } until ($retried -or $retry.HasExited -or [DateTime]::UtcNow -gt $until)
    } finally { $hold.Dispose() }
    if (!$retry.WaitForExit(15000) -or $retry.ExitCode -ne 0 -or !$retried -or (Test-Path -LiteralPath $base)) {
        throw "Cannot recover from a temporary directory lock. $([IO.File]::ReadAllText($log,$utf8))"
    }
    if ([IO.File]::ReadAllText("$profile\Data\settings.json",$utf8) -cne $settings) { throw 'Preferences changed during upgrade or removal' }
    Write-Output 'Setup, update, preservation, launcher, removal and reinstallation tests passed.'
}
Get-Item -LiteralPath $zip,$setup | Select-Object Name,Length
