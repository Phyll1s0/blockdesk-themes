# Run from any directory using PowerShell 7 or Windows PowerShell 5.1 on x64 Windows.
[CmdletBinding()]
param(
    [string] $BuildRoot = (Join-Path $PSScriptRoot '..\..\winbuild'),
    [ValidatePattern('^(app|release(-[a-zA-Z0-9]+)?)$')][string] $Target = 'app',
    [switch] $Verify,
    [switch] $RefreshWorlds,
    [switch] $UIOnly
)
$ErrorActionPreference = 'Stop'
$OutputEncoding = [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$env:PYTHONUTF8 = '1'
$env:PYTHONIOENCODING = 'utf-8'
$source = Split-Path -Parent $PSScriptRoot
$build = [IO.Path]::GetFullPath($BuildRoot)
$app = Join-Path $build $Target
$ui = Join-Path $app 'ui'
$sdk = Join-Path $build 'webview2'
$py = Join-Path $build 'python'
$art = Join-Path $build 'art'
$env:NODE_PATH = Join-Path $build 'node_modules'

function New-SceneDirectory([string] $Path) {
    [void][IO.Directory]::CreateDirectory($Path)
}
function Expand-SceneDependency([string] $Name, [string] $Uri, [string] $Hash) {
    $archive = Join-Path $build "$Name.zip"
    $dst = Join-Path $build $Name
    if (!(Test-Path -LiteralPath $archive)) {
        $ProgressPreference = 'SilentlyContinue'
        Invoke-WebRequest -UseBasicParsing -Uri $Uri -OutFile $archive
    }
    if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ne $Hash) { throw "Unexpected SHA-256 for $Name" }
    if (!(Test-Path -LiteralPath $dst)) { Expand-Archive -LiteralPath $archive -DestinationPath $dst }
}
New-SceneDirectory $build
New-SceneDirectory $ui
if (!(Test-Path -LiteralPath "$env:NODE_PATH\lucide-static") -or !(Test-Path -LiteralPath "$env:NODE_PATH\@napi-rs\canvas")) {
    & npm.cmd install --prefix $build --registry=https://registry.npmjs.org --ignore-scripts --no-audit --no-fund lucide-static@0.468.0 '@napi-rs/canvas@0.1.80'
    if ($LASTEXITCODE) { throw 'Cannot prepare canvas and icons' }
}
Copy-Item -Path "$PSScriptRoot\ui\*" -Destination $ui -Recurse -Force
& node "$PSScriptRoot\icons.cjs" "$ui\icons.js"
if ($LASTEXITCODE) { throw 'Cannot generate icons' }
Copy-Item -LiteralPath "$PSScriptRoot\service.py","$PSScriptRoot\integrations.py","$PSScriptRoot\browser_theme.py" -Destination $app -Force
if ($Verify) {
    Copy-Item -LiteralPath "$PSScriptRoot\tests\verify.js" -Destination "$app\verify.js" -Force
} elseif (Test-Path -LiteralPath "$app\verify.js") {
    Remove-Item -LiteralPath "$app\verify.js"
}
if ($UIOnly) { return }
Expand-SceneDependency 'webview2' 'https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/1.0.3537.50/microsoft.web.webview2.1.0.3537.50.nupkg' '5EA526BBD728ADDA0DA4D31219267E96460494A427E4894C4E09D9F320F4B9AA'
Expand-SceneDependency 'python' 'https://www.python.org/ftp/python/3.12.10/python-3.12.10-embed-amd64.zip' '4ACBED6DD1C744B0376E3B1CF57CE906F9DC9E95E68824584C8099A63025A3C3'
foreach ($name in 'runtime','engine\adapters','engine\compat\scripts','licenses') { New-SceneDirectory "$app\$name" }
Copy-Item -Path "$py\*" -Destination "$app\runtime\" -Recurse -Force
Copy-Item -Path "$source\pack\*.py" -Destination "$app\engine\" -Force
Copy-Item -Path "$source\pack\adapters\*.py" -Destination "$app\engine\adapters" -Force
Copy-Item -Path "$source\skills\blockdesk-theme\scripts\*.py" -Destination "$app\engine\compat\scripts" -Force
foreach ($name in 'engine\compat\chrome\icons','engine\compat\chrome\newtab','engine\google') { New-SceneDirectory "$app\$name" }
Copy-Item -Path "$source\pack\google\*" -Destination "$app\engine\google" -Force
Copy-Item -Path "$source\skills\blockdesk-theme\chrome\icons\*.png" -Destination "$app\engine\compat\chrome\icons" -Force
Copy-Item -LiteralPath "$source\skills\blockdesk-theme\chrome\newtab\index.html","$source\skills\blockdesk-theme\chrome\newtab\style.css" -Destination "$app\engine\compat\chrome\newtab" -Force
Copy-Item -LiteralPath "$source\skills\scene-pack\references\guide.md" -Destination "$app\engine\guide.md" -Force
Copy-Item -LiteralPath "$source\LICENSE" -Destination "$app\LICENSE" -Force
Copy-Item -LiteralPath "$PSScriptRoot\scenepack.ps1" -Destination $app -Force
if (Test-Path -LiteralPath "$PSScriptRoot\README.md") {
    Copy-Item -LiteralPath "$PSScriptRoot\README.md" -Destination $app -Force
}
if (Test-Path -LiteralPath "$PSScriptRoot\desktop.png") {
    Copy-Item -LiteralPath "$PSScriptRoot\desktop.png" -Destination $app -Force
}
Copy-Item -LiteralPath "$sdk\LICENSE.txt" -Destination "$app\licenses\WebView2.txt" -Force
Copy-Item -LiteralPath "$sdk\NOTICE.txt" -Destination "$app\licenses\WebView2-notice.txt" -Force
Copy-Item -LiteralPath "$env:NODE_PATH\lucide-static\LICENSE" -Destination "$app\licenses\Lucide.txt" -Force
Copy-Item -LiteralPath "$sdk\lib\net462\Microsoft.Web.WebView2.Core.dll","$sdk\lib\net462\Microsoft.Web.WebView2.WinForms.dll","$sdk\build\native\x64\WebView2Loader.dll" -Destination $app -Force
if ($RefreshWorlds -or !(Test-Path -LiteralPath "$app\Worlds\index.json") -or !(Test-Path -LiteralPath "$art\ScenePack.ico")) {
    New-SceneDirectory $art
    & node "$PSScriptRoot\art.cjs" $art
    if ($LASTEXITCODE) { throw 'Cannot render the train station' }
    & python -B -X utf8 "$PSScriptRoot\seed.py" $app $art
    if ($LASTEXITCODE) { throw 'Cannot prepare worlds' }
}
Copy-Item -LiteralPath "$art\ScenePack.ico" -Destination $app -Force
Copy-Item -LiteralPath "$art\mark.png" -Destination "$ui\mark.png" -Force
$csc = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
$flags = @('/nologo','/optimize+','/target:winexe','/platform:x64','/codepage:65001','/utf8output',
    "/win32icon:$art\ScenePack.ico","/win32manifest:$PSScriptRoot\ScenePack.manifest",
    '/r:System.Windows.Forms.dll,System.Drawing.dll,System.Web.Extensions.dll,Microsoft.CSharp.dll,System.Core.dll',
    "/r:$app\Microsoft.Web.WebView2.Core.dll","/r:$app\Microsoft.Web.WebView2.WinForms.dll","/out:$app\ScenePack.exe")
if ($Verify) { $flags += '/define:VERIFY' }
$flags += (Get-ChildItem -LiteralPath $PSScriptRoot -Filter '*.cs' -File).FullName
& $csc @flags
if ($LASTEXITCODE) { throw 'Compiler error' }
Write-Output "$app\ScenePack.exe"
