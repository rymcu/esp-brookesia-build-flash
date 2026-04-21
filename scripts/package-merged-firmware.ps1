param(
    [Parameter(Mandatory = $true)]
    [string]$Board,
    [string]$RepoRoot = "",
    [string]$IdfPath = "",
    [string]$PowerShellProfile = "",
    [string]$FillFlashSize = "",
    [switch]$SkipGenBoardConfig,
    [switch]$SkipBuild,
    [switch]$Flash,
    [string]$Port = ""
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Invoke-Step {
    param(
        [string]$Title,
        [scriptblock]$Action
    )

    Write-Host ""
    Write-Host ("==> {0}" -f $Title) -ForegroundColor Cyan
    & $Action
    if ($LASTEXITCODE -ne 0) {
        throw ("Step failed: {0}" -f $Title)
    }
}

function Test-EspBrookesiaRepoRoot {
    param([string]$Path)

    if ([string]::IsNullOrWhiteSpace($Path)) {
        return $false
    }

    $resolvedPath = Resolve-Path -LiteralPath $Path -ErrorAction SilentlyContinue
    if ($null -eq $resolvedPath) {
        return $false
    }

    $candidate = $resolvedPath.Path
    return (Test-Path (Join-Path $candidate ".build-rules.yml")) -and
           (Test-Path (Join-Path $candidate "examples\agent\chatbot"))
}

function Resolve-RepoRoot {
    param([string]$RequestedRepoRoot)

    if (-not [string]::IsNullOrWhiteSpace($RequestedRepoRoot)) {
        if (-not (Test-EspBrookesiaRepoRoot -Path $RequestedRepoRoot)) {
            throw ("Invalid esp-brookesia repo root: {0}" -f $RequestedRepoRoot)
        }

        return (Resolve-Path -LiteralPath $RequestedRepoRoot).Path
    }

    $cursor = (Get-Location).Path
    while (-not [string]::IsNullOrWhiteSpace($cursor)) {
        if (Test-EspBrookesiaRepoRoot -Path $cursor) {
            return (Resolve-Path -LiteralPath $cursor).Path
        }

        $parent = Split-Path $cursor -Parent
        if ([string]::IsNullOrWhiteSpace($parent) -or $parent -eq $cursor) {
            break
        }
        $cursor = $parent
    }

    throw "Unable to locate the esp-brookesia repo root from the current directory. Run the script from inside the repo or pass -RepoRoot."
}

function Get-ProjectDir {
    param([string]$RepoRoot)

    $projectDir = Join-Path $RepoRoot "examples\agent\chatbot"
    if (-not (Test-Path $projectDir)) {
        throw ("Project directory not found: {0}" -f $projectDir)
    }

    return (Resolve-Path -LiteralPath $projectDir).Path
}

function Get-GitCommit {
    param([string]$RepoRoot)

    try {
        $commit = (& git -C $RepoRoot rev-parse --short HEAD 2>$null)
        if ($LASTEXITCODE -eq 0) {
            return ($commit | Out-String).Trim()
        }
    } catch {
    }

    return ""
}

function Get-VersionSortKey {
    param([string]$Text)

    if ($Text -match 'v(?<version>\d+(?:\.\d+){1,3})') {
        try {
            return [version]$Matches.version
        } catch {
        }
    }

    return [version]"0.0"
}

function Get-LatestMatchingFile {
    param([string[]]$Patterns)

    $items = @()
    foreach ($pattern in $Patterns) {
        if ([string]::IsNullOrWhiteSpace($pattern)) {
            continue
        }
        $items += Get-ChildItem -Path $pattern -File -ErrorAction SilentlyContinue
    }

    if (-not $items) {
        return $null
    }

    $deduped = $items | Group-Object FullName | ForEach-Object { $_.Group[0] }
    return $deduped |
        Sort-Object @{ Expression = { Get-VersionSortKey -Text $_.FullName }; Descending = $true }, `
                    @{ Expression = { $_.LastWriteTimeUtc }; Descending = $true } |
        Select-Object -First 1
}

function Resolve-IdfEnvironmentLoader {
    param(
        [string]$RequestedProfile,
        [string]$RequestedIdfPath
    )

    if (-not [string]::IsNullOrWhiteSpace($RequestedProfile)) {
        if (-not (Test-Path $RequestedProfile)) {
            throw ("ESP-IDF PowerShell profile not found: {0}" -f $RequestedProfile)
        }
        return @{
            Type = "profile"
            Path = (Resolve-Path $RequestedProfile).Path
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($RequestedIdfPath)) {
        if (-not (Test-Path $RequestedIdfPath)) {
            throw ("ESP-IDF path not found: {0}" -f $RequestedIdfPath)
        }

        $exportScript = Join-Path $RequestedIdfPath "export.ps1"
        if (-not (Test-Path $exportScript)) {
            throw ("ESP-IDF export script not found: {0}" -f $exportScript)
        }

        return @{
            Type = "export"
            Path = (Resolve-Path $exportScript).Path
            IdfPath = (Resolve-Path $RequestedIdfPath).Path
        }
    }

    $idfCommand = Get-Command "idf.py" -ErrorAction SilentlyContinue
    if ($null -ne $idfCommand) {
        return @{
            Type = "current_shell"
            Path = ""
            IdfPath = $env:IDF_PATH
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($env:IDF_PATH)) {
        $exportScript = Join-Path $env:IDF_PATH "export.ps1"
        if (Test-Path $exportScript) {
            return @{
                Type = "export"
                Path = (Resolve-Path $exportScript).Path
                IdfPath = (Resolve-Path $env:IDF_PATH).Path
            }
        }
    }

    $profilePatterns = @()
    if (-not [string]::IsNullOrWhiteSpace($env:IDF_TOOLS_PATH)) {
        $profilePatterns += (Join-Path $env:IDF_TOOLS_PATH "Microsoft.v*.PowerShell_profile.ps1")
    }
    $profilePatterns += "C:\Espressif\tools\Microsoft.v*.PowerShell_profile.ps1"

    $discoveredProfile = Get-LatestMatchingFile -Patterns $profilePatterns
    if ($null -ne $discoveredProfile) {
        return @{
            Type = "profile"
            Path = $discoveredProfile.FullName
        }
    }

    $discoveredExport = Get-LatestMatchingFile -Patterns @("C:\esp\v*\esp-idf\export.ps1")
    if ($null -ne $discoveredExport) {
        return @{
            Type = "export"
            Path = $discoveredExport.FullName
            IdfPath = (Split-Path $discoveredExport.FullName -Parent)
        }
    }

    throw "ESP-IDF environment not found. Load your usual ESP-IDF shell first, or pass -PowerShellProfile / -IdfPath."
}

$resolvedRepoRoot = Resolve-RepoRoot -RequestedRepoRoot $RepoRoot
$projectDir = Get-ProjectDir -RepoRoot $resolvedRepoRoot
$buildDir = Join-Path $projectDir "build"
$packagesRoot = Join-Path $buildDir "packages"
$timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
$boardPackagesRoot = Join-Path $packagesRoot $Board
$packageDir = Join-Path $boardPackagesRoot $timestamp
$mergedFileName = "{0}_merged.bin" -f $Board
$mergedBinPath = Join-Path $buildDir $mergedFileName
$packageZipPath = Join-Path $boardPackagesRoot ("{0}_package_{1}.zip" -f $Board, $timestamp)
$flasherArgsPath = Join-Path $buildDir "flasher_args.json"
$flashArgsPath = Join-Path $buildDir "flash_args"
$readmePath = Join-Path $packageDir "README.txt"
$manifestPath = Join-Path $packageDir "manifest.json"
$packageMergedBinPath = Join-Path $packageDir $mergedFileName

if ($Flash -and [string]::IsNullOrWhiteSpace($Port)) {
    throw "Port is required when -Flash is set"
}

New-Item -ItemType Directory -Force -Path $boardPackagesRoot | Out-Null
New-Item -ItemType Directory -Force -Path $packageDir | Out-Null

$envLoader = Resolve-IdfEnvironmentLoader -RequestedProfile $PowerShellProfile -RequestedIdfPath $IdfPath

Push-Location $projectDir
try {
    if ($envLoader.Type -ne "current_shell") {
        $envLoaderPath = $envLoader.Path
        & {
            Set-StrictMode -Off
            . $envLoaderPath
        }
    }

    if ([string]::IsNullOrWhiteSpace($IdfPath)) {
        if (-not [string]::IsNullOrWhiteSpace($env:IDF_PATH)) {
            $IdfPath = $env:IDF_PATH
        } elseif ($envLoader.ContainsKey("IdfPath")) {
            $IdfPath = $envLoader.IdfPath
        }
    }

    if (-not $SkipGenBoardConfig) {
        Invoke-Step "Generate board manager config for $Board" {
            idf.py gen-bmgr-config -b $Board
        }
    }

    if (-not $SkipBuild) {
        Invoke-Step "Reconfigure and build chatbot example" {
            idf.py reconfigure build
        }
    }

    if (-not (Test-Path $flashArgsPath)) {
        throw ("flash_args not found: {0}" -f $flashArgsPath)
    }
    if (-not (Test-Path $flasherArgsPath)) {
        throw ("flasher_args.json not found: {0}" -f $flasherArgsPath)
    }

    $flasherArgs = Get-Content $flasherArgsPath -Raw | ConvertFrom-Json
    $chip = $flasherArgs.extra_esptool_args.chip
    if ([string]::IsNullOrWhiteSpace($chip)) {
        throw "Failed to read chip type from flasher_args.json"
    }

    if ([string]::IsNullOrWhiteSpace($FillFlashSize)) {
        $FillFlashSize = $flasherArgs.flash_settings.flash_size
    }
    if ([string]::IsNullOrWhiteSpace($FillFlashSize)) {
        throw "Failed to determine flash size. Pass -FillFlashSize explicitly."
    }

    Invoke-Step "Merge firmware into $mergedFileName" {
        Push-Location $buildDir
        try {
            python -m esptool --chip $chip merge_bin -o $mergedBinPath -f raw --fill-flash-size $FillFlashSize '@flash_args'
        } finally {
            Pop-Location
        }
    }

    Copy-Item -LiteralPath $mergedBinPath -Destination $packageMergedBinPath -Force
    Copy-Item -LiteralPath $flasherArgsPath -Destination (Join-Path $packageDir "flasher_args.json") -Force
    Copy-Item -LiteralPath $flashArgsPath -Destination (Join-Path $packageDir "flash_args.txt") -Force

    $flashCommandPort = if ([string]::IsNullOrWhiteSpace($Port)) { "<PORT>" } else { $Port }
    $flashCommand = "python -m esptool --chip {0} -p {1} -b 460800 --before default_reset --after hard_reset write_flash 0x0 {2}" -f $chip, $flashCommandPort, $mergedFileName
    $gitCommit = Get-GitCommit -RepoRoot $resolvedRepoRoot
    $envScriptPath = if ($envLoader.Type -eq "current_shell") { "" } else { $envLoader.Path }

    $manifest = [ordered]@{
        board = $Board
        chip = $chip
        generated_at = (Get-Date).ToString("s")
        repo_root = $resolvedRepoRoot
        project_dir = $projectDir
        build_dir = $buildDir
        skill_script = $PSCommandPath
        idf_env_source = $envLoader.Type
        idf_env_script = $envScriptPath
        idf_path = $IdfPath
        git_commit = $gitCommit
        fill_flash_size = $FillFlashSize
        merged_bin = $mergedFileName
        merged_bin_absolute = $mergedBinPath
        flash_command_example = $flashCommand
        flash_files = $flasherArgs.flash_files
        flash_settings = $flasherArgs.flash_settings
    }
    $manifest | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $manifestPath -Encoding utf8

    $readme = @"
ESP-Brookesia merged firmware package

Board: $Board
Chip: $chip
Generated at: $(Get-Date -Format "yyyy-MM-dd HH:mm:ss")
Git commit: $gitCommit
Repo root: $resolvedRepoRoot
ESP-IDF env source: $($envLoader.Type)
ESP-IDF env script: $envScriptPath
Skill script: $PSCommandPath

Merged binary:
  $mergedFileName

Recommended flash command:
  $flashCommand

Files merged from flash_args:
$(Get-Content $flashArgsPath | ForEach-Object { "  $_" } | Out-String)
"@
    Set-Content -LiteralPath $readmePath -Value $readme -Encoding utf8

    if (Test-Path $packageZipPath) {
        Remove-Item -LiteralPath $packageZipPath -Force
    }
    Compress-Archive -Path (Join-Path $packageDir "*") -DestinationPath $packageZipPath -Force

    if ($Flash) {
        Invoke-Step "Flash merged binary to $Port" {
            python -m esptool --chip $chip -p $Port -b 460800 --before default_reset --after hard_reset write_flash 0x0 $mergedBinPath
        }
    }

    Write-Host ""
    Write-Host "Merged bin:" -ForegroundColor Green
    Write-Host ("  {0}" -f $mergedBinPath)
    Write-Host "Package directory:" -ForegroundColor Green
    Write-Host ("  {0}" -f $packageDir)
    Write-Host "Package zip:" -ForegroundColor Green
    Write-Host ("  {0}" -f $packageZipPath)
} finally {
    Pop-Location
}
