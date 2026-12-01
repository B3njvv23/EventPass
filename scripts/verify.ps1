param([switch]$EndToEnd)
$ErrorActionPreference='Stop'
$projectRoot=Split-Path -Parent $PSScriptRoot
Push-Location -LiteralPath $projectRoot
try {
 if($env:JAVA_HOME){$java=Join-Path $env:JAVA_HOME 'bin\java.exe'}else{$java=(Get-Command java -ErrorAction Stop).Source}
 if(-not $env:MAVEN_OPTS){$env:MAVEN_OPTS='-Xmx384m -XX:MaxMetaspaceSize=192m -XX:ReservedCodeCacheSize=64m'}
 & .\usuarios\mvnw.cmd --batch-mode -f .\pom.xml verify
 if($LASTEXITCODE -ne 0){throw 'Fallaron las pruebas o el empaquetado Maven'}
 if($EndToEnd){
  & $java '-Xmx96m' '-XX:MaxMetaspaceSize=128m' '-XX:ReservedCodeCacheSize=32m' .\scripts\verification\EndToEnd.java $projectRoot
  if($LASTEXITCODE -ne 0){throw 'Fallo la verificacion HTTP aislada; ver target/verification/RESULTADO.md'}
 }
} finally {Pop-Location}
