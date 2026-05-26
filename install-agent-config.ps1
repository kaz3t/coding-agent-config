#Requires -Version 5.1
[CmdletBinding()]
param(
    [string[]]$Global = @(),
    [string]$Local,
    [string]$Source
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$validGlobalAgents = @('claude', 'codex')

if ($Global.Count -eq 0 -and -not $Local) {
    Write-Error "At least one of -Global <agent> or -Local <path> is required.`nValid agents: $($validGlobalAgents -join ', ')"
    exit 1
}

foreach ($agent in $Global) {
    if ($agent -notin $validGlobalAgents) {
        Write-Error "Unknown agent '$agent'. Valid: $($validGlobalAgents -join ', ')"
        exit 1
    }
}

# Symlinks on Windows require Developer Mode or admin elevation
$isDev = (Get-ItemProperty `
    "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock" `
    -ErrorAction SilentlyContinue).AllowDevelopmentWithoutDevLicense -eq 1
$isAdmin = ([Security.Principal.WindowsPrincipal] `
    [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not ($isDev -or $isAdmin)) {
    Write-Error "Symlinks require Developer Mode or running as Administrator. Aborting."
    exit 1
}

# Resolve source paths
$scriptDir    = Split-Path -Parent $MyInvocation.MyCommand.Path
$sourceAgents = if ($Source) { Resolve-Path $Source } `
                else { Join-Path $scriptDir "AGENTS.md" }
$sourceClaude = Join-Path (Split-Path -Parent $sourceAgents) "CLAUDE.md"

if (-not (Test-Path $sourceAgents -PathType Leaf)) {
    Write-Error "Not found: $sourceAgents"; exit 1
}
if (-not (Test-Path $sourceClaude -PathType Leaf)) {
    Write-Error "Not found: $sourceClaude"; exit 1
}

# Create a symlink at $Link pointing to $Target.
# Backs up regular files; replaces existing symlinks silently; errors on directories.
function New-AgentSymlink {
    param([string]$Target, [string]$Link)

    $item = Get-Item -LiteralPath $Link -ErrorAction SilentlyContinue
    if ($item) {
        if ($item.Attributes -band [System.IO.FileAttributes]::Directory) {
            Write-Warning "  ERROR: $Link is a directory — skipping"
            return
        }
        if ($item.LinkType -eq 'SymbolicLink') {
            Remove-Item -LiteralPath $Link
        } else {
            Rename-Item -LiteralPath $Link -NewName "$Link.bak"
            Write-Host "  backed up: $Link.bak"
        }
    }

    New-Item -ItemType SymbolicLink -Path $Link -Target $Target | Out-Null
    Write-Host "  linked: $Link"
}

# ── Global ────────────────────────────────────────────────────────────────────

foreach ($agent in $Global) {
    switch ($agent) {
        'claude' {
            Write-Host "==> Claude Code (global)"
            $claudeDir = Join-Path $HOME ".claude"
            New-Item -ItemType Directory -Path $claudeDir -Force | Out-Null
            New-AgentSymlink $sourceAgents (Join-Path $claudeDir "AGENTS.md")
            New-AgentSymlink $sourceClaude (Join-Path $claudeDir "CLAUDE.md")
        }
        'codex' {
            Write-Host "==> Codex (global)"
            $codexDir = Join-Path $HOME ".codex"
            New-Item -ItemType Directory -Path $codexDir -Force | Out-Null
            New-AgentSymlink $sourceAgents (Join-Path $codexDir "AGENTS.md")
        }
    }
}

# ── Local ─────────────────────────────────────────────────────────────────────

if ($Local) {
    if (-not (Test-Path $Local -PathType Container)) {
        Write-Error "Not a directory: $Local"; exit 1
    }
    $proj = (Resolve-Path $Local).Path
    Write-Host "==> Installing locally into $proj"

    Write-Host "--- Claude Code + Codex: AGENTS.md"
    New-AgentSymlink $sourceAgents (Join-Path $proj "AGENTS.md")

    Write-Host "--- Claude Code: CLAUDE.md"
    New-AgentSymlink $sourceClaude (Join-Path $proj "CLAUDE.md")

    Write-Host "--- GitHub Copilot: .github\copilot-instructions.md"
    $githubDir = Join-Path $proj ".github"
    New-Item -ItemType Directory -Path $githubDir -Force | Out-Null
    New-AgentSymlink $sourceAgents (Join-Path $githubDir "copilot-instructions.md")

    Write-Host "--- Cursor: .cursorrules"
    New-AgentSymlink $sourceAgents (Join-Path $proj ".cursorrules")
}

Write-Host "Done."
