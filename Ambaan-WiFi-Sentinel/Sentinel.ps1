# Ambaan WiFi Sentinel - PowerShell 5.1+
# Local LAN discovery is best-effort; it is not the router's authoritative client table.
$ErrorActionPreference = 'SilentlyContinue'
$ProgressPreference = 'SilentlyContinue'
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$ConfigPath = Join-Path $Root 'config.json'
$DataPath = Join-Path $Root 'Data'
$StatePath = Join-Path $DataPath 'state.json'
$LogPath = Join-Path $DataPath 'sentinel.log'
New-Item -ItemType Directory -Force -Path $DataPath | Out-Null
if (!(Test-Path $ConfigPath)) { throw "Missing config.json. Run Install.ps1 first." }
$Cfg = Get-Content $ConfigPath -Raw | ConvertFrom-Json
if (!$Cfg.TelegramBotToken -or !$Cfg.TelegramChatId) { throw "Telegram token/chat ID missing in config.json." }

function Log([string]$Message) {
    Add-Content -Path $LogPath -Value ("{0} {1}" -f (Get-Date -Format s),$Message)
}
function Telegram([string]$Message) {
    try {
        $u = "https://api.telegram.org/bot$($Cfg.TelegramBotToken)/sendMessage"
        Invoke-RestMethod -Method Post -Uri $u -ContentType 'application/json' -Body (@{chat_id=$Cfg.TelegramChatId;text=$Message;disable_web_page_preview=$true} | ConvertTo-Json -Depth 5) -TimeoutSec 15 | Out-Null
    } catch { Log "Telegram send failed: $($_.Exception.Message)" }
}
function Discord([string]$Message) {
    if (!$Cfg.DiscordWebhookUrl) { return }
    try {
        Invoke-RestMethod -Method Post -Uri $Cfg.DiscordWebhookUrl -ContentType 'application/json' -Body (@{content=$Message} | ConvertTo-Json) -TimeoutSec 15 | Out-Null
    } catch { Log "Discord send failed: $($_.Exception.Message)" }
}
function Notify([string]$Message) {
    Log $Message
    Telegram $Message
    Discord $Message
}
function Load-State {
    if (Test-Path $StatePath) {
        try { return (Get-Content $StatePath -Raw | ConvertFrom-Json) } catch {}
    }
    return [pscustomobject]@{ Devices=@(); UpdateOffset=0 }
}
function Save-State($s) { $s | ConvertTo-Json -Depth 8 | Set-Content -Path $StatePath -Encoding UTF8 }
function Get-DeviceName([string]$Mac,[string]$Fallback) {
    $alias = $Cfg.Aliases.PSObject.Properties | Where-Object { $_.Name -eq $Mac.Replace('-',':').ToUpper() } | Select-Object -First 1
    if ($alias) { return [string]$alias.Value }
    return $Fallback
}
function Scan-Lan {
    $route = Get-NetRoute -DestinationPrefix '0.0.0.0/0' | Sort-Object RouteMetric | Select-Object -First 1
    if (!$route) { return @() }
    $gw = $route.NextHop
    if ($gw -notmatch '^\d+\.\d+\.\d+\.\d+$') { return @() }
    $prefix = (($gw -split '\.')[0..2] -join '.') + '.'
    # Populate the neighbour cache. This is a best-effort sweep and may miss sleeping/non-pinging devices.
    $jobs = @()
    foreach ($i in 1..254) {
        try {
            $p = [System.Net.NetworkInformation.Ping]::new()
            $jobs += [pscustomobject]@{ Ping=$p; Task=$p.SendPingAsync("$prefix$i",250) }
        } catch {}
    }
    try { [void][System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]]@($jobs | ForEach-Object {$_.Task}),3000) } catch {}
    foreach ($j in $jobs) { try { $j.Ping.Dispose() } catch {} }
    $found = @{}
    Get-NetNeighbor -AddressFamily IPv4 | Where-Object {
        $_.IPAddress -like "$prefix*" -and $_.State -notin @('Unreachable','Incomplete') -and
        $_.LinkLayerAddress -match '^([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}$' -and
        $_.IPAddress -ne $gw -and $_.IPAddress -notmatch '\.255$'
    } | ForEach-Object {
        $mac = $_.LinkLayerAddress.ToUpper().Replace(':','-')
        $found[$mac] = [pscustomobject]@{ MAC=$mac; IP=$_.IPAddress; State=$_.State.ToString() }
    }
    # Include this PC if it has an address in the scanned subnet.
    Get-NetIPAddress -AddressFamily IPv4 | Where-Object {$_.IPAddress -like "$prefix*"} | ForEach-Object {
        $a = Get-NetAdapter -InterfaceIndex $_.InterfaceIndex
        if ($a -and $a.MacAddress) {
            $m=$a.MacAddress.ToUpper().Replace(':','-')
            $found[$m]=[pscustomobject]@{MAC=$m;IP=$_.IPAddress;State='This PC'}
        }
    }
    return @($found.Values)
}
function Device-Label($d) {
    $name = Get-DeviceName $d.MAC $d.IP
    return "$name | IP $($d.IP) | MAC $($d.MAC)"
}
function Get-ConnectedText($s) {
    $live=@($s.Devices | Where-Object {$_.Online})
    if (!$live.Count) { return "No devices currently detected. Note: discovery is best-effort, not the router's live client list." }
    $lines=@("Currently detected devices ($($live.Count)):")
    foreach($d in $live){$lines += "• $(Device-Label $d)"}
    return (($lines -join "`n") + "`n`nBest-effort Windows LAN scan; some devices may not respond.")
}
function Get-AllText($s) {
    if (!$s.Devices.Count) { return "No device history recorded yet." }
    $lines=@("Known device history ($($s.Devices.Count) unique MAC addresses):")
    foreach($d in ($s.Devices | Sort-Object LastSeen -Descending)){
        $status=if($d.Online){'DETECTED'}else{'OFFLINE'}
        $lines += "• [$status] $(Device-Label $d) | First: $($d.FirstSeen) | Last: $($d.LastSeen)"
    }
    return ($lines -join "`n")
}
function Run-SpeedTest {
    $client=[Net.Http.HttpClient]::new()
    $client.Timeout=[TimeSpan]::FromSeconds(45)
    try {
        $n=10000000; $sw=[Diagnostics.Stopwatch]::StartNew()
        $r=$client.GetAsync("https://speed.cloudflare.com/__down?bytes=$n").GetAwaiter().GetResult()
        $r.EnsureSuccessStatusCode(); $stream=$r.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
        $buf=New-Object byte[] 65536; [long]$total=0
        while(($read=$stream.Read($buf,0,$buf.Length)) -gt 0){$total+=$read}
        $sw.Stop(); $stream.Dispose(); $r.Dispose()
        $mbps=[math]::Round(($total*8/1000000)/$sw.Elapsed.TotalSeconds,1)
        return "Cloudflare download test: $mbps Mbps (download only; server/network conditions affect results)."
    } catch { return "Speed test failed: $($_.Exception.Message)" }
    finally { $client.Dispose() }
}
function Handle-Command([string]$Text,$s) {
    $parts=$Text.Trim() -split '\s+',3
    $cmd=$parts[0].ToLower()
    switch -Regex ($cmd) {
        '^/start$|^/help$' {
            Telegram "Ambaan WiFi Sentinel commands:`n/connected - currently detected devices`n/all - device history`n/rename XX-XX-XX-XX-XX-XX New Name - save local alias`n/speedtest - download speed test`n`nThis bot only accepts your configured Telegram chat ID."
        }
        '^/connected$' { Telegram (Get-ConnectedText $s) }
        '^/all$' { Telegram (Get-AllText $s) }
        '^/rename$' {
            if ($parts.Count -lt 3 -or $parts[1] -notmatch '^([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}$') {
                Telegram "Usage: /rename AA-BB-CC-DD-EE-FF Living Room TV"; return
            }
            $mac=$parts[1].ToUpper().Replace(':','-')
            $name=$parts[2].Trim()
            if ($name.Length -gt 40) { $name=$name.Substring(0,40) }
            if (!$Cfg.Aliases) { $Cfg | Add-Member -NotePropertyName Aliases -NotePropertyValue ([pscustomobject]@{}) }
            $Cfg.Aliases | Add-Member -NotePropertyName $mac -NotePropertyValue $name -Force
            $Cfg | ConvertTo-Json -Depth 8 | Set-Content $ConfigPath -Encoding UTF8
            Telegram "Saved device name: $mac = $name"
        }
        '^/speedtest$' { Telegram "Running speed test. This transfers about 10 MB..."; Telegram (Run-SpeedTest) }
        default { if ($Text.StartsWith('/')) { Telegram "Unknown command. Send /help." } }
    }
}
function Poll-Telegram($s) {
    try {
        $uri="https://api.telegram.org/bot$($Cfg.TelegramBotToken)/getUpdates?offset=$([int64]$s.UpdateOffset + 1)&timeout=1"
        $r=Invoke-RestMethod -Uri $uri -TimeoutSec 8
        foreach($u in $r.result) {
            $s.UpdateOffset=[int64]$u.update_id
            if ($u.message -and $u.message.chat.id.ToString() -eq $Cfg.TelegramChatId.ToString() -and $u.message.text) {
                Handle-Command $u.message.text $s
            }
        }
    } catch { Log "Telegram polling error: $($_.Exception.Message)" }
}
$state=Load-State
Notify "🟢 Ambaan WiFi Sentinel started on $env:COMPUTERNAME. LAN discovery is best-effort."
while ($true) {
    try {
        $now=(Get-Date).ToString('s')
        $scan=Scan-Lan
        $seen=@{}
        foreach($d in $scan){$seen[$d.MAC]=$d}
        foreach($d in $scan) {
            $old=@($state.Devices | Where-Object {$_.MAC -eq $d.MAC}) | Select-Object -First 1
            if (!$old) {
                $new=[pscustomobject]@{MAC=$d.MAC;IP=$d.IP;FirstSeen=$now;LastSeen=$now;Online=$true;MissingScans=0}
                $state.Devices += $new
                Notify "🟢 Device detected`n$(Device-Label $new)"
            } else {
                if (!$old.Online) { Notify "🟢 Device detected again`n$(Device-Label $old)" }
                $old.IP=$d.IP; $old.LastSeen=$now; $old.Online=$true; $old.MissingScans=0
            }
        }
        foreach($d in $state.Devices) {
            if ($d.Online -and !$seen.ContainsKey($d.MAC)) {
                if ($null -eq $d.MissingScans) { $d | Add-Member -NotePropertyName MissingScans -NotePropertyValue 0 }
                $d.MissingScans=[int]$d.MissingScans + 1
                # Require three consecutive missed scans to reduce false disconnect alerts.
                if ($d.MissingScans -ge 3) {
                    $d.Online=$false
                    Notify "🔴 Device no longer detected (3 missed scans)`n$(Device-Label $d)"
                }
            }
        }
        Poll-Telegram $state
        Save-State $state
    } catch { Log "Monitor cycle error: $($_.Exception.Message)" }
    Start-Sleep -Seconds ([Math]::Max(20,[int]$Cfg.ScanIntervalSeconds))
}
