# Ambaan WiFi Sentinel - read-only Jio AirFiber local admin discovery
# Tests common HTTP(S) management ports on the configured gateway. Does not log in,
# change settings, enumerate hidden APIs, or send credentials.
[CmdletBinding()]
param([string]$RouterAddress = '192.168.31.1')
$ErrorActionPreference = 'SilentlyContinue'
$ports = @(80,443,8080,8443,8000,8888)
$report = [System.Collections.Generic.List[object]]::new()
Write-Host "Ambaan WiFi Sentinel - Router discovery (READ ONLY)" -ForegroundColor Cyan
Write-Host "Target: $RouterAddress`n"
$gw = Get-NetRoute -DestinationPrefix '0.0.0.0/0' | Sort-Object RouteMetric | Select-Object -First 1
if ($gw) {
  Write-Host "Windows default gateway: $($gw.NextHop)"
  if ($gw.NextHop -ne $RouterAddress) { Write-Warning "Configured target differs from Windows default gateway. Confirm that $RouterAddress is your AirFiber gateway." }
}
foreach ($port in $ports) {
  $tcp = New-Object System.Net.Sockets.TcpClient
  $open = $false
  try {
    $ar = $tcp.BeginConnect($RouterAddress,$port,$null,$null)
    if ($ar.AsyncWaitHandle.WaitOne(1200,$false)) { $tcp.EndConnect($ar); $open = $tcp.Connected }
  } catch {} finally { $tcp.Close() }
  $scheme = if ($port -in @(443,8443)) {'https'} else {'http'}
  $uri = "${scheme}://${RouterAddress}:$port/"
  $status = 'Not tested (port closed)'; $title = ''; $server = ''
  if ($open) {
    try {
      $r = Invoke-WebRequest -Uri $uri -UseBasicParsing -TimeoutSec 4 -MaximumRedirection 3
      $status = [string]$r.StatusCode
      $server = [string]$r.Headers['Server']
      if ($r.Content -match '(?is)<title[^>]*>(.*?)</title>') { $title = [Net.WebUtility]::HtmlDecode($matches[1]).Trim() }
    } catch {
      if ($_.Exception.Response) { $status = "HTTP response: $([int]$_.Exception.Response.StatusCode)" }
      else { $status = 'TCP open; no readable HTTP response' }
    }
  }
  $report.Add([pscustomobject]@{Port=$port;TCP=if($open){'Open'}else{'Closed/filtered'};URL=$uri;HTTP=$status;Title=$title;Server=$server})
}
$report | Format-Table -AutoSize -Wrap
$out = Join-Path $PSScriptRoot 'Data\router-discovery.txt'
New-Item -ItemType Directory -Force -Path (Split-Path $out) | Out-Null
@("Router: $RouterAddress", "Checked: $(Get-Date -Format s)", "This report contains no passwords or login tokens.", '', ($report | Format-Table -AutoSize -Wrap | Out-String)) | Set-Content -Path $out -Encoding UTF8
Write-Host "`nSaved report: $out" -ForegroundColor Green
Write-Host "Next: share the report and a redacted screenshot of the router page. Do not share passwords, OTPs, cookies, or app tokens." -ForegroundColor Yellow
