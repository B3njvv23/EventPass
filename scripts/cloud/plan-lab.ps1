[CmdletBinding()]
param(
    [string]$Terraform = 'terraform',
    [string]$ProviderDirectory,
    [ValidatePattern('^[a-z]{2}(-[a-z]+)+-[0-9]+$')]
    [string]$Region = 'us-east-1',
    [ValidatePattern('^([0-9]{12})?$')]
    [string]$ExpectedAccount = ''
)

$ErrorActionPreference = 'Stop'
$project = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$source = Join-Path $project 'infra/aws'
$preview = Join-Path ([IO.Path]::GetTempPath()) ('eventpass-plan-' + [Guid]::NewGuid().ToString('N'))

function Invoke-Terraform {
    & $Terraform "-chdir=$preview" @args
    if ($LASTEXITCODE -ne 0) {
        throw "Terraform terminó con código $LASTEXITCODE"
    }
}

try {
    New-Item -ItemType Directory -Path $preview | Out-Null
    Get-ChildItem -LiteralPath $source -Filter '*.tf' -File | Copy-Item -Destination $preview
    Copy-Item -LiteralPath (Join-Path $source '.terraform.lock.hcl') -Destination $preview
    $main = Join-Path $preview 'main.tf'
    $content = Get-Content -LiteralPath $main -Raw
    $backend = [regex]'(?ms)^  backend "s3" \{.*?^  \}\r?\n'
    if ($backend.Matches($content).Count -ne 1) {
        throw 'No se reconoció el bloque backend S3 del proyecto'
    }
    Set-Content -LiteralPath $main -Value $backend.Replace($content, '', 1) -Encoding UTF8

    Write-Output 'Vista previa de un entorno nuevo con la sesión AWS local. Los artefactos y el estado remoto se preparan al desplegar.'
    $initArgs = @('init', '-input=false', '-lockfile=readonly', '-no-color')
    if ($ProviderDirectory) {
        $providerPath = (Resolve-Path -LiteralPath $ProviderDirectory).Path
        $initArgs += "-plugin-dir=$providerPath"
    }
    Invoke-Terraform @initArgs
    Invoke-Terraform plan -input=false -no-color -lock=false "-var=region=$Region" `
        '-var=artifact_bucket=eventpass-ep3-preview' '-var=lambda_key=eventpass/preview.jar' `
        '-var=lambda_version=preview' "-var=expected_account_id=$ExpectedAccount"
}
finally {
    if (Test-Path -LiteralPath $preview -PathType Container) {
        $resolved = (Resolve-Path -LiteralPath $preview).Path
        $temp = [IO.Path]::GetTempPath()
        if ($resolved.StartsWith($temp, [StringComparison]::OrdinalIgnoreCase) -and
            (Split-Path -Leaf $resolved) -match '^eventpass-plan-[a-f0-9]{32}$') {
            Remove-Item -LiteralPath $resolved -Recurse -Force
        }
    }
}
