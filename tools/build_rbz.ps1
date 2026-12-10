<#
.SYNOPSIS
  Builds RailForge Pro .rbz installers (direct/auto-update or Warehouse).

.DESCRIPTION
  Zips the plugin with FORWARD-SLASH zip entry names (required by SketchUp's
  installer; PowerShell's Compress-Archive writes backslashes and breaks it).
  The archive has exactly two top-level items, as Extension Warehouse requires:
  railforge.rb (registrar) and railforge/ (engine, UI, assets).
  Excluded: tests, tools, docs, dist itself.

.USAGE
  powershell -ExecutionPolicy Bypass -File tools\build_rbz.ps1
  powershell -ExecutionPolicy Bypass -File tools\build_rbz.ps1 -Warehouse
#>
param(
    [string]$OutPath = '',
    [switch]$Warehouse
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$root = (Resolve-Path "$PSScriptRoot\..").Path
if (-not $OutPath) {
    $OutPath = Join-Path $root $(if ($Warehouse) { 'dist\railforge-warehouse.rbz' } else { 'dist\railforge.rbz' })
}
$distDir = Split-Path -Parent $OutPath
New-Item -ItemType Directory -Force -Path $distDir | Out-Null
if (Test-Path $OutPath) { Remove-Item $OutPath -Force }

# ---- collect entries -----------------------------------------------------------------
$entries = New-Object System.Collections.Generic.List[string]

$loader = Join-Path $root 'railforge.rb'
if (-not (Test-Path $loader)) { throw "Missing loader: $loader" }
$entries.Add('railforge.rb')

foreach ($dirName in @('railforge')) {
    $dir = Join-Path $root $dirName
    if (-not (Test-Path $dir)) { throw "Missing folder: $dir" }
    Get-ChildItem -Path $dir -Recurse -File | ForEach-Object {
        if ($Warehouse -and $_.FullName -eq (Join-Path $root 'railforge\plugin\updater.rb')) { return }
        $entries.Add($_.FullName.Substring($root.Length + 1).Replace('\', '/'))
    }
}
$editionRel = 'railforge/edition'
$entries.Add($editionRel)

# ---- sanity: fixtures that the plugin needs at runtime -------------------------------
$required = @(
    'railforge.rb', 'railforge/main.rb', 'railforge/edition',
    'railforge/core/common.rb', 'railforge/core/polyline.rb', 'railforge/core/planner.rb',
    'railforge/core/units.rb', 'railforge/core/vault.rb', 'railforge/core/memstore.rb',
    'railforge/core/license.rb', 'railforge/plugin/hardware.rb', 'railforge/plugin/updater.rb',
    'railforge/plugin/app.rb', 'railforge/ui/index.html', 'railforge/ui/app.js', 'railforge/ui/style.css',
    'railforge/assets/railforge_open_16.png', 'railforge/assets/railforge_open_24.png',
    'railforge/assets/railforge_prepare_16.png', 'railforge/assets/railforge_prepare_24.png'
)
if ($Warehouse) {
    $required = @($required | Where-Object { $_ -ne 'railforge/plugin/updater.rb' })
}
$have = @{}; $entries | ForEach-Object { $have[$_.ToLower()] = $true }
$required | ForEach-Object {
    if (-not $have.ContainsKey($_.ToLower())) { throw "RBZ would be incomplete: missing $_" }
}
if ($Warehouse -and $have.ContainsKey('railforge/plugin/updater.rb')) { throw 'Warehouse build must not contain updater.rb' }
$top = @($entries | ForEach-Object { ($_ -split '/')[0] } | Sort-Object -Unique)
if ($top.Count -ne 2 -or $top[0] -ne 'railforge' -or $top[1] -ne 'railforge.rb') {
    throw "Extension Warehouse requires exactly railforge.rb + railforge/: found $($top -join ', ')"
}

# ---- write the archive ----------------------------------------------------------------
$fs = [System.IO.File]::Open($OutPath, [System.IO.FileMode]::Create)
try {
    $zip = New-Object System.IO.Compression.ZipArchive($fs, [System.IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($rel in $entries) {
            if ($rel -eq $editionRel) {
                $text = if ($Warehouse) { "warehouse`n" } else { "direct`n" }
                $bytes = [System.Text.Encoding]::UTF8.GetBytes($text)
            } else {
                $abs = Join-Path $root $rel
                $bytes = [System.IO.File]::ReadAllBytes($abs)
            }
            $entry = $zip.CreateEntry($rel, [System.IO.Compression.CompressionLevel]::Optimal)
            $stream = $entry.Open()
            $stream.Write($bytes, 0, $bytes.Length)
            $stream.Dispose()
        }
    } finally { $zip.Dispose() }
} finally { $fs.Dispose() }

# ---- verify ---------------------------------------------------------------------------
$check = [System.IO.Compression.ZipFile]::OpenRead($OutPath)
try {
    if ($check.Entries.Count -ne $entries.Count) { throw 'Entry count mismatch after write!' }
    $slashBad = @($check.Entries | Where-Object { $_.FullName -match '\\' })
    if ($slashBad.Count -gt 0) { throw 'Backslash entries detected — SketchUp will misread this archive!' }
    Write-Output ("OK  {0}  ({1} entries, {2:N0} bytes, {3:N1} KB)" -f `
        $OutPath, $check.Entries.Count, (Get-Item $OutPath).Length, ((Get-Item $OutPath).Length / 1KB))
    Write-Output 'Contents:'
    $check.Entries | Sort-Object FullName | ForEach-Object {
        Write-Output ("   {0,-46} {1,7} bytes" -f $_.FullName, $_.Length)
    }
} finally { $check.Dispose() }
