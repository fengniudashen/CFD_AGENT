# Export torch + nvidia packages from offline machine to network drive
# Run on offline workstation: .\export-torch-wheels.ps1

$ErrorActionPreference = "Stop"

$NetworkDst = "Z:\AutoTools\From_Qimin\AI_AGENT\llm-local-dev\offline-packages\pip-wheels"
$ZipName    = "torch-cu126-site-packages.zip"

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "  Export torch 2.9.0+cu126 to network" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

# --- Step 1: use pip directly from activated shell ---
Write-Host "[1] pip path: $(where.exe pip 2>$null | Select-Object -First 1)" -ForegroundColor Yellow

# --- Step 2: find real site-packages via pip show (uses shell's active pip) ---
Write-Host ""
Write-Host "[2] Detecting torch location via pip show..." -ForegroundColor Yellow

$pipShow = pip show torch 2>&1
$pipShow | ForEach-Object { Write-Host "    $_" }

$locationLine = $pipShow | Where-Object { $_ -match "^Location:" }
if (-not $locationLine) {
    Write-Host "ERROR: torch not found via pip show. Try: pip show torch" -ForegroundColor Red
    exit 1
}

$SitePkg = ($locationLine -replace "^Location:\s*", "").Trim()
Write-Host ""
Write-Host "    site-packages dir = $SitePkg" -ForegroundColor Green

if (-not (Test-Path $SitePkg)) {
    Write-Host "ERROR: directory not found: $SitePkg" -ForegroundColor Red
    exit 1
}

# --- Step 3: collect packages ---
Write-Host ""
Write-Host "[3] Scanning packages..." -ForegroundColor Yellow

$targets = @("torch", "torchvision", "torchaudio") +
    (Get-ChildItem $SitePkg -Directory | Where-Object { $_.Name -like "nvidia_*" -or $_.Name -like "nvidia-*" } | ForEach-Object { $_.Name })

$found = @()
$totalBytes = 0

foreach ($pkg in $targets) {
    $pkgPath = Join-Path $SitePkg $pkg
    if (Test-Path $pkgPath) {
        $bytes = (Get-ChildItem $pkgPath -Recurse -File -ErrorAction SilentlyContinue |
                  Measure-Object -Property Length -Sum).Sum
        $mb = [math]::Round($bytes / 1MB, 1)
        $totalBytes += $bytes
        $found += $pkgPath
        Write-Host ("    {0,-50} {1,8} MB" -f $pkg, $mb)
    }
}

$totalMB = [math]::Round($totalBytes / 1MB, 0)
$totalGB = [math]::Round($totalBytes / 1GB, 2)
Write-Host ""
Write-Host "    Found $($found.Count) packages  |  Total: $totalMB MB ($totalGB GB)"

if ($found.Count -eq 0) {
    Write-Host "ERROR: nothing to export" -ForegroundColor Red
    exit 1
}

# --- Step 4: copy to temp ---
Write-Host ""
Write-Host "[4] Copying to temp dir..." -ForegroundColor Yellow

$tempDir = Join-Path $env:TEMP ("torch_export_" + [System.IO.Path]::GetRandomFileName().Replace(".", ""))
New-Item -ItemType Directory -Path $tempDir -Force | Out-Null
Write-Host "    $tempDir"

foreach ($pkgPath in $found) {
    $name = Split-Path $pkgPath -Leaf
    Write-Host "    copying $name ..."
    Copy-Item $pkgPath -Destination $tempDir -Recurse -Force -ErrorAction SilentlyContinue
}

# --- Step 5: zip to network ---
Write-Host ""
Write-Host "[5] Creating zip on network drive..." -ForegroundColor Yellow

$zipPath = Join-Path $NetworkDst $ZipName
if (Test-Path $zipPath) {
    Remove-Item $zipPath -Force
    Write-Host "    (removed old zip)"
}

Compress-Archive -Path "$tempDir\*" -DestinationPath $zipPath -Force

if (Test-Path $zipPath) {
    $zipMB = [math]::Round((Get-Item $zipPath).Length / 1MB, 0)
    $zipGB = [math]::Round((Get-Item $zipPath).Length / 1GB, 2)
    Write-Host "    SUCCESS: $zipPath" -ForegroundColor Green
    Write-Host "    Size: $zipMB MB ($zipGB GB)" -ForegroundColor Green
} else {
    Write-Host "ERROR: zip not created" -ForegroundColor Red
    exit 1
}

# --- Cleanup ---
Remove-Item $tempDir -Recurse -Force -ErrorAction SilentlyContinue

Write-Host ""
Write-Host "========================================" -ForegroundColor Green
Write-Host "  DONE! Now run install-offline.ps1" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Green
Write-Host ""
