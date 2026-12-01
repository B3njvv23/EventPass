#requires -Version 7.0
[CmdletBinding()]
param(
    [string]$BaseUrl = "http://127.0.0.1:$(if ($env:GATEWAY_PORT) { $env:GATEWAY_PORT } else { '8080' })",
    [string]$AdminEmail = $(if ($env:ADMIN_EMAIL) { $env:ADMIN_EMAIL } else { 'admin@eventpass.local' })
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$adminSecret = Join-Path $projectRoot '.secrets/eventpass_admin'
$marker = [Guid]::NewGuid().ToString('N')
$buyerEmail = "compose-$marker@eventpass.local"
$buyerPassword = [Guid]::NewGuid().ToString('N')

function Invoke-Check {
    param([string]$Name, [int]$Status, [string]$Method, [string]$Route,
          [string]$Token, [hashtable]$Body)

    $parameters = @{
        Method = $Method
        Uri = $BaseUrl.TrimEnd('/') + $Route
        TimeoutSec = 20
        SkipHttpErrorCheck = $true
    }
    if ($Token) { $parameters.Headers = @{ Authorization = "Bearer $Token" } }
    if ($Body) {
        $parameters.ContentType = 'application/json'
        $parameters.Body = ConvertTo-Json -InputObject $Body -Compress
    }

    $response = Invoke-WebRequest @parameters
    if ([int]$response.StatusCode -ne $Status) {
        throw "$Name esperaba HTTP $Status y obtuvo $($response.StatusCode)."
    }
    Write-Host "OK HTTP $Status $Name"
    if ($response.Content -and $response.Headers['Content-Type'] -match 'json') {
        $response.Content | ConvertFrom-Json
    }
}

if (!(Test-Path -LiteralPath $adminSecret -PathType Leaf)) {
    throw 'Falta .secrets/eventpass_admin. Ejecuta scripts/swarm.ps1 local-secrets y levanta Docker Compose.'
}

Invoke-Check 'NGINX listo' 200 GET /healthz
Invoke-Check 'Ruta interna fuera del gateway' 404 GET /internal/ordenes/1/procesar
Invoke-Check 'Actuator fuera del gateway' 404 GET /actuator/health
Invoke-Check 'Catálogo exige JWT' 401 GET /api/eventos

$admin = (Invoke-Check 'Login de STAFF' 200 POST /api/auth/login -Body @{
    email = $AdminEmail
    password = (Get-Content -LiteralPath $adminSecret -Raw).Trim()
}).accessToken
$me = Invoke-Check 'Perfil STAFF' 200 GET /api/usuarios/me -Token $admin
if ($me.rol -ne 'STAFF') { throw 'La cuenta de prueba no tiene rol STAFF.' }

$null = Invoke-Check 'Registro de comprador' 201 POST /api/auth/registro -Body @{
    email = $buyerEmail
    password = $buyerPassword
    nombre = 'Comprador Compose'
}
$buyer = (Invoke-Check 'Login de comprador' 200 POST /api/auth/login -Body @{
    email = $buyerEmail
    password = $buyerPassword
}).accessToken
$event = Invoke-Check 'Creación de evento' 201 POST /api/eventos -Token $admin -Body @{
    nombre = "Demostración Compose $marker"
    lugar = 'Recinto de pruebas'
    fecha = [DateTimeOffset]::UtcNow.AddDays(30).ToString('o')
    capacidad = 3
    precio = 1200
}
$orderBody = @{ eventoId = $event.id; cantidad = 2; claveSolicitud = $marker }
$order = Invoke-Check 'Compra recibida' 201 POST /api/ordenes -Token $buyer -Body $orderBody
$duplicate = Invoke-Check 'Reintento de compra' 201 POST /api/ordenes -Token $buyer -Body $orderBody
if ($order.id -ne $duplicate.id) { throw 'El reintento creó otra orden.' }

$deadline = [DateTimeOffset]::UtcNow.AddSeconds(90)
do {
    $processed = Invoke-RestMethod -Uri "$($BaseUrl.TrimEnd('/'))/api/ordenes/$($order.id)" `
        -Headers @{ Authorization = "Bearer $buyer" } -TimeoutSec 20
    if ($processed.estado -eq 'CONFIRMADA') { break }
    if ($processed.estado -ne 'PENDIENTE') { throw "Estado inesperado de la orden: $($processed.estado)." }
    Start-Sleep -Seconds 1
} while ([DateTimeOffset]::UtcNow -lt $deadline)
if ($processed.estado -ne 'CONFIRMADA') { throw 'La orden siguió pendiente. Comprueba QUEUE_MODE=local.' }
if ($processed.total -ne 2400) { throw 'El total confirmado no coincide con dos entradas.' }
Write-Host 'OK Orden confirmada por el consumidor local'

$availability = Invoke-Check 'Consulta del aforo' 200 GET "/api/eventos/$($event.id)/disponibilidad" -Token $buyer
if ($availability.disponibles -ne 1) { throw 'La compra no reservó exactamente dos cupos.' }
$tickets = Invoke-Check 'Consulta de entradas' 200 GET '/api/tickets?page=0&size=20' -Token $buyer
$issued = @($tickets.content | Where-Object { $_.ordenId -eq $order.id -and $_.estado -eq 'EMITIDO' })
if ($issued.Count -ne 2) { throw 'No se emitieron exactamente dos entradas.' }

$validation = @{ eventoId = $event.id; codigo = $issued[0].codigo }
Invoke-Check 'Comprador sin permiso de validar' 403 POST /api/tickets/validaciones -Token $buyer -Body $validation | Out-Null
$used = Invoke-Check 'Validación de ingreso' 200 POST /api/tickets/validaciones -Token $admin -Body $validation
if ($used.estado -ne 'USADO') { throw 'El ticket no cambió al estado USADO.' }
Invoke-Check 'Segundo ingreso rechazado' 409 POST /api/tickets/validaciones -Token $admin -Body $validation | Out-Null
Write-Host "Ciclo Compose verificado. Evento $($event.id), orden $($order.id), dos entradas y un ingreso validado."
