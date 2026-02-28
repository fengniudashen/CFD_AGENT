# ============================================================
# download-cp312-wheels.ps1
# [OK] UTF-8 BOM, no emoji
# [OK] Download all cp312 / win_amd64 binary wheels to fill
#      the gap caused by the cp311 wheels that were originally
#      downloaded.
# Usage (online laptop with internet):
#   cd C:\  (must run from local drive, NOT UNC path)
#   .\<path>\download-cp312-wheels.ps1
# ============================================================

param(
    [string]$Dest = "\\10.192.38.156\ufx\AutoTools\From_Qimin\AI_AGENT\llm-local-dev\offline-packages\pip-wheels"
)

$ErrorActionPreference = "Continue"
$TempDir = "C:\Temp\cp312_wheels"
New-Item -ItemType Directory -Force $TempDir | Out-Null

# Helper: query PyPI JSON API, find cp312 or abi3 win_amd64 wheel URL
function Get-PyPIWheelUrl {
    param([string]$Package, [string]$Version = "")

    $apiUrl = if ($Version) { "https://pypi.org/pypi/$Package/$Version/json" } else { "https://pypi.org/pypi/$Package/json" }
    try {
        $resp = Invoke-WebRequest -Uri $apiUrl -UseBasicParsing -TimeoutSec 15
        $data = $resp.Content | ConvertFrom-Json
        $urls = $data.urls

        # Priority: cp312 win_amd64 > cp312 none win_amd64 > abi3 win_amd64 > cp39-abi3 win_amd64 > none-any
        $found = $urls | Where-Object { $_.python_version -eq "cp312" -and $_.filename -like "*win_amd64*" } | Select-Object -First 1
        if (-not $found) { $found = $urls | Where-Object { $_.filename -like "*cp312*win_amd64*" } | Select-Object -First 1 }
        if (-not $found) { $found = $urls | Where-Object { $_.filename -like "*abi3*win_amd64*" } | Select-Object -First 1 }
        if (-not $found) { $found = $urls | Where-Object { $_.filename -like "*cp39*abi3*win_amd64*" } | Select-Object -First 1 }

        return $found
    }
    catch {
        return $null
    }
}

# Helper: download one wheel
function Download-Wheel {
    param([string]$Package, [string]$Version = "")

    $info = Get-PyPIWheelUrl -Package $Package -Version $Version
    if (-not $info) {
        Write-Host "  [ERR] $Package $Version - no cp312/abi3 wheel found on PyPI" -ForegroundColor Red
        return
    }
    $filename = $info.filename
    $localPath = "$TempDir\$filename"
    $netPath   = "$Dest\$filename"

    # Skip if already exists in destination
    if (Test-Path $netPath) {
        Write-Host "  [SKIP] $filename (already in dest)" -ForegroundColor DarkGray
        return
    }
    # Skip if already downloaded to temp
    if (-not (Test-Path $localPath)) {
        Write-Host "  [DL]  $filename ..." -NoNewline
        try {
            Invoke-WebRequest -Uri $info.url -OutFile $localPath -UseBasicParsing -TimeoutSec 120
            Write-Host " [OK]" -ForegroundColor Green
        }
        catch {
            Write-Host " [ERR] $_" -ForegroundColor Red
            return
        }
    }
    # Copy to network share
    try {
        Copy-Item $localPath $netPath -Force
        Write-Host "  [CP]  $filename -> network" -ForegroundColor Cyan
    }
    catch {
        Write-Host "  [ERR] copy failed: $_" -ForegroundColor Red
    }
}

Write-Host "============================================" -ForegroundColor Cyan
Write-Host "  Downloading cp312 win_amd64 wheels" -ForegroundColor Cyan
Write-Host "  Temp  : $TempDir" -ForegroundColor Cyan
Write-Host "  Dest  : $Dest" -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan
Write-Host ""

# -------------------------------------------------------
# List of packages needing cp312 binary wheels
# Format: @{Name="pkg-name"; Version="x.y.z"} or just name
# -------------------------------------------------------

# Core dependencies that were cp311 in the folder
$packages = @(
    # aiohttp + its binary deps
    @{ Name = "aiohttp" },
    @{ Name = "frozenlist" },
    @{ Name = "multidict" },
    @{ Name = "yarl" },
    @{ Name = "propcache" },
    @{ Name = "aiosignal" },   # pure python but re-verify

    # openai dep
    @{ Name = "jiter" },

    # crewai dep (must satisfy regex~=2026.1.15)
    @{ Name = "regex"; Version = "2026.1.15" },

    # crewai-tools / langchain-openai dep (keep 0.8.0 for tiktoken~=0.8.0)
    @{ Name = "tiktoken"; Version = "0.8.0" },

    # transformers/sentence-transformers dep
    @{ Name = "numpy" },
    @{ Name = "tokenizers" },
    @{ Name = "typer-slim" },

    # pydantic ecosystem: use 2.11.10 line only
    @{ Name = "pydantic-core"; Version = "2.33.2" },

    # jinja2 dep
    @{ Name = "MarkupSafe" },

    # black (was cp311)
    @{ Name = "black" },

    # other binary packages that were cp311
    @{ Name = "cffi" },
    @{ Name = "charset-normalizer" },
    @{ Name = "greenlet" },
    @{ Name = "grpcio" },
    @{ Name = "httptools" },
    @{ Name = "lxml" },
    @{ Name = "mmh3" },
    @{ Name = "orjson" },
    @{ Name = "pandas" },
    @{ Name = "Pillow" },
    @{ Name = "pyarrow" },
    @{ Name = "rpds-py" },
    @{ Name = "scikit-learn" },
    @{ Name = "scipy" },
    @{ Name = "SQLAlchemy" },
    @{ Name = "watchfiles" },
    @{ Name = "websockets" },
    @{ Name = "wrapt" },
    @{ Name = "xxhash" },
    @{ Name = "zstandard" },
    @{ Name = "pywin32" },
    @{ Name = "fastuuid" },
    @{ Name = "pytokens" }
)

foreach ($pkg in $packages) {
    $name = $pkg.Name
    $ver  = if ($pkg.Version) { $pkg.Version } else { "" }
    Write-Host "$name $ver" -ForegroundColor Yellow
    Download-Wheel -Package $name -Version $ver
    Write-Host ""
}

# -------------------------------------------------------
# Fix pydantic version conflict:
# Remove pydantic-2.12.5 (needs pydantic-core 2.41.5)
# Keep pydantic-2.11.10 (needs pydantic-core 2.33.2)
# -------------------------------------------------------
Write-Host "--- Fixing pydantic version conflict ---" -ForegroundColor Yellow
$conflict = @(
    "$Dest\pydantic-2.12.5-py3-none-any.whl",
    "$Dest\pydantic_core-2.41.5-cp311-cp311-win_amd64.whl"
)
foreach ($f in $conflict) {
    if (Test-Path $f) {
        Remove-Item $f -Force
        Write-Host "  [DEL] $( Split-Path $f -Leaf )" -ForegroundColor Magenta
    }
}
Write-Host ""

Write-Host "============================================" -ForegroundColor Cyan
Write-Host "  Done! Summary:" -ForegroundColor Green
Write-Host "  Temp dir : $TempDir" -ForegroundColor White
$netCount = (Get-ChildItem "$Dest\*.whl" -ErrorAction SilentlyContinue).Count
Write-Host "  Dest wheels: $netCount total" -ForegroundColor White
Write-Host "============================================" -ForegroundColor Cyan
