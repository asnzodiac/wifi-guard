$Root=Split-Path -Parent $MyInvocation.MyCommand.Path
$link=Join-Path ([Environment]::GetFolderPath('Startup')) 'Ambaan WiFi Sentinel.lnk'
if(Test-Path $link){Remove-Item $link -Force}
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object {$_.CommandLine -like "*$Root*Sentinel.ps1*"} | ForEach-Object {Stop-Process -Id $_.ProcessId -Force}
Write-Host "Startup entry removed and Sentinel stopped. Project data/config retained at $Root."
