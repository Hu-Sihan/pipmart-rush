# Local export only. Godot 4 Web requires a standard (non-.NET) editor.
param([string]$GodotPath = $env:GODOT4)
$ErrorActionPreference = 'Stop'
if (-not $GodotPath) {
    $GodotPath = Join-Path $PSScriptRoot '.godot/tools/Godot_v4.7.2-stable_win64_console.exe'
    if (-not (Test-Path -LiteralPath $GodotPath)) {
        $GodotPath = (Get-Command godot -CommandType Application -ErrorAction Stop).Source
    }
}
$version = & $GodotPath --version
if ($LASTEXITCODE -ne 0 -or $version -match 'mono') {
    throw 'Use a Godot 4.7 standard editor with the Web export templates installed.'
}
$outDir = Join-Path (Split-Path $PSScriptRoot -Parent) 'web'
New-Item -ItemType Directory -Path $outDir -Force | Out-Null
& $GodotPath --headless --path $PSScriptRoot --export-release Web (Join-Path $outDir 'index.html')
if ($LASTEXITCODE -ne 0) { throw 'Godot Web export failed.' }
foreach ($name in 'index.html','index.js','index.pck','index.wasm') {
    if ((Get-Item -LiteralPath (Join-Path $outDir $name)).Length -eq 0) { throw "Empty export file $name" }
}
& node (Join-Path (Split-Path $PSScriptRoot -Parent) 'package-web.mjs')
if ($LASTEXITCODE -ne 0) { throw '11i packaging failed.' }
Write-Output "Local build ready in $outDir"
