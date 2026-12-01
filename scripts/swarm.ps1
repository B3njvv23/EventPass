[CmdletBinding()]
param(
    [Parameter(Mandatory, Position=0)]
    [ValidateSet('local-secrets','init','join','secrets','publish','deploy','scale','smoke')]
    [string]$Action,
    [Parameter(Position=1)][string]$Service,
    [Parameter(Position=2)][string]$Replicas
)
$ErrorActionPreference = 'Stop'
# Git Bash ejecuta la misma implementación de despliegue en Windows y Linux.
if ($env:OS -eq 'Windows_NT') {
    $candidates = @(
        "$env:ProgramFiles\Git\bin\bash.exe",
        "$env:LOCALAPPDATA\Programs\Git\bin\bash.exe"
    )
    $git = Get-Command git.exe -ErrorAction SilentlyContinue
    if ($git) { $candidates += Join-Path (Split-Path (Split-Path $git.Source)) 'bin\bash.exe' }
    $bash = $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    if (!$bash) { throw 'Se necesita Git Bash (Git para Windows).' }
    if (!(Get-Command docker.exe -ErrorAction SilentlyContinue)) {
        $bins = @("$env:LOCALAPPDATA\Programs\DockerDesktop\resources\bin", "$env:ProgramFiles\Docker\Docker\resources\bin")
        $bin = $bins | Where-Object { Test-Path -LiteralPath (Join-Path $_ 'docker.exe') } | Select-Object -First 1
        if ($bin) { $env:Path = "$bin;$env:Path" }
    }
} else {
    $bash = (Get-Command bash -ErrorAction Stop).Source
}
$arguments = @('scripts/swarm.sh', $Action)
if ($Action -eq 'scale') { $arguments += @($Service, $Replicas) }
Push-Location (Join-Path $PSScriptRoot '..')
try {
    & $bash @arguments
    if ($LASTEXITCODE -ne 0) { throw "Falló la operación $Action (salida $LASTEXITCODE)." }
} finally {
    Pop-Location
}
