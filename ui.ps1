# Copyright © 2016-2026 The Thingsboard Authors
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

<#
.SYNOPSIS
Runs the ThingsBoard Angular UI directly on Windows, without Docker.

.EXAMPLE
.\ui.ps1 dev -BackendUrl https://tb-test.example.com

.EXAMPLE
.\ui.ps1 check

.EXAMPLE
.\ui.ps1 build
#>

[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('dev', 'install', 'check', 'lint', 'build', 'status')]
    [string]$Task = 'dev',

    [string]$BackendUrl = 'http://localhost:8080',

    [ValidateRange(2048, 8192)]
    [int]$NodeHeapMb = 4096,

    [ValidateRange(1, 65535)]
    [int]$Port = 4200,

    [switch]$NoOpen
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RepoRoot = $PSScriptRoot
$UiRoot = Join-Path $RepoRoot 'ui-ngx'
$ProxyConfig = Join-Path $RepoRoot 'tools/ui-proxy.conf.js'
$NgCli = Join-Path $UiRoot 'node_modules/@angular/cli/bin/ng.js'
$DependencyMarker = Join-Path $UiRoot 'node_modules/.tb-deps-hash'
$ExpectedYarnVersion = '1.22.22'

function Write-Step([string]$Message) {
    Write-Host "`n==> $Message" -ForegroundColor Cyan
}

function Invoke-NativeCommand {
    param(
        [Parameter(Mandatory)]
        [string]$Command,

        [string[]]$Arguments = @(),

        [int[]]$AllowedExitCodes = @(0)
    )

    $previousErrorActionPreference = $ErrorActionPreference
    try {
        # Windows PowerShell wraps native stderr as NativeCommandError when
        # ErrorActionPreference is Stop. Keep the original program output.
        $ErrorActionPreference = 'Continue'
        & $Command @Arguments
        $exitCode = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $previousErrorActionPreference
    }

    if ($exitCode -notin $AllowedExitCodes) {
        throw "Command '$Command' failed with exit code $exitCode."
    }
}

function Assert-Repository {
    $requiredFiles = @(
        (Join-Path $UiRoot 'package.json'),
        (Join-Path $UiRoot 'yarn.lock'),
        (Join-Path $UiRoot 'angular.json'),
        $ProxyConfig
    )

    foreach ($file in $requiredFiles) {
        if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
            throw "Required file not found: $file"
        }
    }
}

function Assert-BackendUrl {
    $parsed = $null
    if (-not [System.Uri]::TryCreate($BackendUrl, [System.UriKind]::Absolute, [ref]$parsed) -or
        $parsed.Scheme -notin @('http', 'https')) {
        throw "BackendUrl must be an absolute HTTP(S) URL, for example https://tb-test.example.com. Received: $BackendUrl"
    }

    if ($parsed.AbsolutePath -ne '/') {
        Write-Warning "BackendUrl path '$($parsed.AbsolutePath)' is ignored; ThingsBoard is expected at the server root."
    }
}

function Get-NativeOutput {
    param(
        [Parameter(Mandatory)]
        [string]$Command,

        [string[]]$Arguments = @()
    )

    $previousErrorActionPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'SilentlyContinue'
        $output = & $Command @Arguments 2>$null
        $exitCode = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $previousErrorActionPreference
    }

    if ($exitCode -ne 0) {
        throw "Unable to run '$Command'."
    }

    return ($output | Out-String).Trim()
}

function Assert-Toolchain {
    if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
        throw 'Node.js is not available. Install Node 22.22.2 with NVM for Windows.'
    }
    if (-not (Get-Command corepack -ErrorAction SilentlyContinue)) {
        throw 'Corepack is not available. Reinstall Node.js with Corepack support.'
    }

    $nodeText = Get-NativeOutput -Command 'node' -Arguments @('--version')
    $nodeVersion = [version]$nodeText.TrimStart('v')
    $nodeSupported =
        ($nodeVersion.Major -eq 20 -and $nodeVersion.Minor -ge 19) -or
        ($nodeVersion.Major -eq 22 -and $nodeVersion.Minor -ge 12) -or
        ($nodeVersion.Major -ge 24)

    if (-not $nodeSupported) {
        throw "Node $nodeVersion is not supported by Angular 20. Use Node 20.19+, 22.12+ or 24+. The project build pins 22.22.2."
    }

    if ($nodeVersion.Major -ne 22) {
        Write-Warning "Current Node is $nodeVersion. It is supported for local development, but the Maven build pins Node 22.22.2."
    }

    $yarnVersion = Get-NativeOutput -Command 'corepack' -Arguments @('yarn', '--version')
    if ($yarnVersion -ne $ExpectedYarnVersion) {
        throw "Corepack resolved Yarn $yarnVersion, but this project requires Yarn $ExpectedYarnVersion."
    }

    return [pscustomobject]@{
        Node = $nodeVersion.ToString()
        Yarn = $yarnVersion
    }
}

function Get-DependenciesHash {
    $files = @(
        (Join-Path $UiRoot 'package.json'),
        (Join-Path $UiRoot 'yarn.lock')
    )

    $patches = Join-Path $UiRoot 'patches'
    if (Test-Path -LiteralPath $patches -PathType Container) {
        $files += Get-ChildItem -LiteralPath $patches -File -Recurse |
            Sort-Object FullName |
            Select-Object -ExpandProperty FullName
    }

    $hashLines = foreach ($file in $files) {
        $relativePath = $file.Substring($UiRoot.Length).TrimStart('\', '/')
        $fileHash = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash
        "$relativePath=$fileHash"
    }

    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes(($hashLines -join "`n"))
        return ([System.BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-', '').ToLowerInvariant()
    }
    finally {
        $sha.Dispose()
    }
}

function Install-Dependencies {
    Write-Step 'Installing UI dependencies with Yarn 1.22.22'
    Push-Location $UiRoot
    try {
        Invoke-NativeCommand -Command 'corepack' -Arguments @(
            'yarn', 'install',
            '--frozen-lockfile',
            '--non-interactive',
            '--check-files',
            '--network-concurrency', '2',
            '--network-timeout', '100000'
        )

        if (-not (Test-Path -LiteralPath $NgCli -PathType Leaf)) {
            throw 'Yarn completed, but Angular CLI was not installed in node_modules.'
        }

        Set-Content -LiteralPath $DependencyMarker -Value (Get-DependenciesHash) -NoNewline -Encoding Ascii
    }
    finally {
        Pop-Location
    }
}

function Ensure-Dependencies([bool]$Force) {
    $expectedHash = Get-DependenciesHash
    $actualHash = if (Test-Path -LiteralPath $DependencyMarker -PathType Leaf) {
        (Get-Content -LiteralPath $DependencyMarker -Raw).Trim()
    }
    else {
        ''
    }

    if ($Force -or -not (Test-Path -LiteralPath $NgCli -PathType Leaf) -or $actualHash -ne $expectedHash) {
        Install-Dependencies
    }
    else {
        Write-Host 'Dependencies are up to date; using local node_modules.'
    }
}

function Invoke-Angular([string[]]$Arguments, [int[]]$AllowedExitCodes = @(0)) {
    Push-Location $UiRoot
    try {
        $nodeArguments = @("--max_old_space_size=$NodeHeapMb", $NgCli) + $Arguments
        Invoke-NativeCommand -Command 'node' -Arguments $nodeArguments -AllowedExitCodes $AllowedExitCodes
    }
    finally {
        Pop-Location
    }
}

Assert-Repository
Assert-BackendUrl
$toolchain = Assert-Toolchain
$env:TB_BACKEND_URL = $BackendUrl
$env:NG_CLI_ANALYTICS = 'false'

Write-Host "Node: $($toolchain.Node), Yarn: $($toolchain.Yarn)"

switch ($Task) {
    'install' {
        Ensure-Dependencies -Force $true
    }
    'dev' {
        Ensure-Dependencies -Force $false
        Write-Step "Starting UI at http://localhost:$Port (API -> $BackendUrl)"
        Write-Host 'Log in with the credentials of the selected ThingsBoard backend.'
        Write-Host 'Press Ctrl+C to stop the dev server.'
        $arguments = @(
            'serve',
            '--configuration', 'development',
            '--host', '127.0.0.1',
            '--port', $Port.ToString(),
            '--proxy-config', $ProxyConfig
        )
        if (-not $NoOpen) {
            $arguments += '--open'
        }
        Invoke-Angular -Arguments $arguments -AllowedExitCodes @(0, 130)
    }
    'check' {
        Ensure-Dependencies -Force $false
        Write-Step 'Compiling the UI with the development configuration'
        Invoke-Angular -Arguments @('build', '--configuration', 'development')
    }
    'lint' {
        Ensure-Dependencies -Force $false
        Write-Step 'Running Angular ESLint'
        Invoke-Angular -Arguments @('lint')
    }
    'build' {
        Ensure-Dependencies -Force $false
        Write-Step 'Building production UI'
        Invoke-Angular -Arguments @('build', '--configuration', 'production')
        $index = Join-Path $UiRoot 'target/generated-resources/public/index.html'
        if (-not (Test-Path -LiteralPath $index -PathType Leaf)) {
            throw "Production build did not create $index"
        }
        Write-Host 'Production UI: ui-ngx/target/generated-resources/public' -ForegroundColor Green
    }
    'status' {
        Write-Step 'Local UI status'
        $expectedHash = Get-DependenciesHash
        $actualHash = if (Test-Path -LiteralPath $DependencyMarker -PathType Leaf) {
            (Get-Content -LiteralPath $DependencyMarker -Raw).Trim()
        }
        else {
            ''
        }
        $output = Join-Path $UiRoot 'target/generated-resources/public/index.html'
        Write-Host "Dependencies installed: $(Test-Path -LiteralPath $NgCli -PathType Leaf)"
        Write-Host "Dependencies current:   $($actualHash -eq $expectedHash)"
        Write-Host "Build output present:   $(Test-Path -LiteralPath $output -PathType Leaf)"
        Write-Host "Backend URL:            $BackendUrl"
    }
}
