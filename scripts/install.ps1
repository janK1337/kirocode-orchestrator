<#
.SYNOPSIS
Installs the kirocode-orchestrator .kiro configuration into a target project.

.DESCRIPTION
Universal Windows installer. Two modes, auto-detected:

  LOCAL  - a .kiro\agents\orchestrator.md exists next to this script, or
           -Source names a checkout; copies .kiro from there.
  REMOTE - downloads the repository ZIP into a temporary folder, copies .kiro
           from it and removes the temporary folder.

An existing <target>\.kiro is never replaced silently: the run stops unless
-Force is given, and -Force renames the old tree to a timestamped backup first.
-DryRun prints the plan and writes nothing.

Best-effort and untested on Windows.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$Target,

    [switch]$Force,

    [switch]$DryRun,

    [string]$Repo = "janK1337/kirocode-orchestrator",

    [string]$Ref = "main",

    [string]$Source
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

$Marker = ".kiro/agents/orchestrator.md"
$script:TempRoot = $null

$ScriptDir = $PSScriptRoot
if (-not $ScriptDir) {
    $scriptPath = $MyInvocation.MyCommand.Path
    if ($scriptPath) {
        $ScriptDir = Split-Path -Parent $scriptPath
    }
}

function Clear-Temp {
    if ($script:TempRoot -and (Test-Path -LiteralPath $script:TempRoot)) {
        Remove-Item -LiteralPath $script:TempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
    $script:TempRoot = $null
}

function Fail([string]$Message) {
    Clear-Temp
    Write-Host "ERROR: $Message" -ForegroundColor Red
    exit 1
}

trap {
    Clear-Temp
    Write-Host "ERROR: $_" -ForegroundColor Red
    exit 1
}

$repoParts = $Repo -split "/"
if ($repoParts.Count -ne 2 -or -not $repoParts[0] -or -not $repoParts[1]) {
    Fail "invalid -Repo '$Repo'; expected <owner>/<name>"
}
if (-not $Ref) {
    Fail "-Ref must not be empty"
}

$sourceRoot = $null
if ($Source) {
    if (-not (Test-Path -LiteralPath $Source -PathType Container)) {
        Fail "source directory not found: $Source"
    }
    $sourceRoot = (Resolve-Path -LiteralPath $Source).ProviderPath
    $mode = "local"
}
elseif ($ScriptDir -and (Test-Path -LiteralPath (Join-Path $ScriptDir ".kiro\agents\orchestrator.md") -PathType Leaf)) {
    $sourceRoot = $ScriptDir
    $mode = "local"
}
else {
    $mode = "remote"
}

if ($mode -eq "remote") {
    $script:TempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("kirocode-install-" + [guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Path $script:TempRoot -Force | Out-Null

    $archive = Join-Path $script:TempRoot "source.zip"
    $extract = Join-Path $script:TempRoot "extracted"
    $baseUrl = "https://codeload.github.com/$Repo/zip"
    $primaryUrl = "$baseUrl/refs/heads/$Ref"
    $urls = @($primaryUrl, "$baseUrl/refs/tags/$Ref", "$baseUrl/$Ref")

    $downloaded = $false
    foreach ($url in $urls) {
        try {
            Invoke-WebRequest -Uri $url -OutFile $archive -UseBasicParsing
            if ((Get-Item -LiteralPath $archive).Length -gt 0) {
                $downloaded = $true
                break
            }
        }
        catch {
            # Try the next ref form; report only after all have failed.
        }
    }

    if (-not $downloaded) {
        Fail @"
could not download $primaryUrl

The repository '$Repo' could not be downloaded at ref '$Ref'. It is probably
private, which answers HTTP 404 to anyone without access, or the owner, name
or ref is wrong.

While it stays private, install from a local clone instead:
  git clone https://github.com/$Repo.git
  cd $($Repo.Split('/')[-1])
  .\install.ps1 -Target <target-project>

Or wait until the repository is public and re-run this command.
No files were written to the target.
"@
    }

    try {
        Expand-Archive -LiteralPath $archive -DestinationPath $extract -Force
    }
    catch {
        Fail "downloaded archive could not be extracted: $primaryUrl"
    }

    $markerFile = Get-ChildItem -LiteralPath $extract -Recurse -File -Filter "orchestrator.md" |
        Where-Object { ($_.FullName -replace "\\", "/") -like "*/.kiro/agents/orchestrator.md" } |
        Select-Object -First 1
    if (-not $markerFile) {
        Fail "the downloaded archive does not contain $Marker. Check -Repo and -Ref; no files were written to the target."
    }
    $sourceRoot = $markerFile.Directory.Parent.Parent.FullName
    Write-Host "Downloaded $Repo@$Ref (remote mode)"
}

$src = Join-Path $sourceRoot ".kiro"
if (-not (Test-Path -LiteralPath (Join-Path $src "agents\orchestrator.md") -PathType Leaf)) {
    Fail "source is not a kirocode-orchestrator checkout (missing $Marker): $sourceRoot"
}

$targetAbs = [System.IO.Path]::GetFullPath($Target)
if ($targetAbs.Length -gt 3) {
    $targetAbs = $targetAbs.TrimEnd('\', '/')
}
if (Test-Path -LiteralPath $targetAbs) {
    if (-not (Test-Path -LiteralPath $targetAbs -PathType Container)) {
        Fail "target exists and is not a directory: $targetAbs"
    }
}

if ($targetAbs -eq $sourceRoot) {
    Fail "target is the source repository; choose a different project directory"
}
$sourceKiro = Join-Path $sourceRoot ".kiro"
$separator = [System.IO.Path]::DirectorySeparatorChar
if ($targetAbs.StartsWith($sourceKiro + $separator, [System.StringComparison]::OrdinalIgnoreCase)) {
    Fail "target must not be inside the source repository's .kiro: $targetAbs"
}

$stamp = (Get-Date).ToUniversalTime().ToString("yyyyMMdd'T'HHmmss'Z'")
$backup = Join-Path $targetAbs ".kiro.bak.$stamp"
$suffix = 2
while (Test-Path -LiteralPath $backup) {
    $backup = Join-Path $targetAbs ".kiro.bak.$stamp-$suffix"
    $suffix++
}

$kiroPath = Join-Path $targetAbs ".kiro"
$hasKiro = Test-Path -LiteralPath $kiroPath

if ($hasKiro -and -not $Force) {
    Clear-Temp
    Write-Host "ERROR: $kiroPath already exists." -ForegroundColor Red
    Write-Host "Refusing to overwrite. Re-run with -Force to back it up to"
    Write-Host "  $backup"
    Write-Host "and replace it."
    exit 1
}

if ($DryRun) {
    Write-Host "==> Dry run: no changes will be made"
    Write-Host ("  source ({0}):       {1}" -f $mode, $src)
    if (Test-Path -LiteralPath $targetAbs) {
        Write-Host "  target exists:    $targetAbs"
    }
    else {
        Write-Host "  create directory: $targetAbs"
    }
    if ($hasKiro) {
        Write-Host "  back up existing: $kiroPath -> $backup"
    }
    Write-Host "  copy:             $src -> $kiroPath"

    $files = @(Get-ChildItem -LiteralPath $src -Recurse -File | Sort-Object FullName)
    foreach ($file in $files) {
        $rel = $file.FullName.Substring($src.Length).TrimStart('\', '/') -replace "\\", "/"
        Write-Host "    .kiro/$rel"
    }
    Write-Host ("  planned copies:   {0} file(s)" -f $files.Count)
    Write-Host "  mark executable:  $targetAbs\.kiro\hooks\scripts\*.sh when present"
    Clear-Temp
    exit 0
}

Write-Host "==> Installing $src -> $kiroPath"
New-Item -ItemType Directory -Path $targetAbs -Force | Out-Null
if ($hasKiro) {
    Move-Item -LiteralPath $kiroPath -Destination $backup
    Write-Host "  backup: $backup"
}
Copy-Item -LiteralPath $src -Destination $kiroPath -Recurse -Force

$fileCount = @(Get-ChildItem -LiteralPath $kiroPath -Recurse -File).Count
Write-Host ("Installed {0} file(s) into {1}" -f $fileCount, $kiroPath)

Clear-Temp

Write-Host ""
Write-Host "Start a session with the lead: kiro-cli chat --agent orchestrator (workflows: enable kiroAgent.workflows.enabled / /settings features)"
Write-Host "Permissions: Kiro reads rules from ~/.kiro/settings/permissions.yaml and ~/.kiro/workspace-roots/<hash>/permissions.yaml (outside this repo). Copy the rules from .kiro/settings/permissions.yaml into ~/.kiro/settings/permissions.yaml, or approve them once interactively."
Write-Host "Windows has no executable bit. If this project is later used from Git Bash or WSL, run: chmod +x .kiro/hooks/scripts/*.sh"
