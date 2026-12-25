# Builds the jar of every service. Works from any folder as long as the
# service repositories sit next to the "platform" folder.
$root = Split-Path $PSScriptRoot -Parent
foreach ($s in 'eureka-server','product-service','order-service','notification-service','user-service','payment-service') {
    Write-Host "Building $s ..."
    Push-Location (Join-Path $root $s)
    mvn -q -DskipTests clean package
    $code = $LASTEXITCODE
    Pop-Location
    if ($code -ne 0) { Write-Host "BUILD FAILED in $s"; exit 1 }
}
Write-Host "All jars built."