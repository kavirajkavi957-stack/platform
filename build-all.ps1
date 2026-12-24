foreach ($s in 'eureka-server','product-service','order-service','notification-service','user-service') {
    Write-Host "Building $s ..."
    Push-Location "C:\dev\$s"
    mvn -q -DskipTests clean package
    $code = $LASTEXITCODE
    Pop-Location
    if ($code -ne 0) { Write-Host "BUILD FAILED in $s"; exit 1 }
}
Write-Host "All four jars built."