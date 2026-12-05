$ErrorActionPreference='Stop'
$Root=Split-Path -Parent $MyInvocation.MyCommand.Path
Write-Host "`nAmbaan WiFi Sentinel setup" -ForegroundColor Cyan
$token=Read-Host "Telegram bot token (from @BotFather)"
$chat=Read-Host "Your Telegram numeric chat ID (send /start to bot, then obtain ID using getUpdates)"
$discord=Read-Host "Discord webhook URL (press Enter to skip)"
if(!$token -or !$chat){throw "Telegram token and chat ID are required."}
if($chat -notmatch '^-?\d+$'){throw "Chat ID must be numeric."}
$config=[ordered]@{TelegramBotToken=$token.Trim();TelegramChatId=$chat.Trim();DiscordWebhookUrl=$discord.Trim();ScanIntervalSeconds=30;Aliases=[ordered]@{}}
$config | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $Root 'config.json') -Encoding UTF8
# Restrict the config (contains bot/webhook secrets) to the current Windows account.
try { & icacls.exe (Join-Path $Root 'config.json') /inheritance:r /grant:r "$($env:USERNAME):(R,W)" | Out-Null } catch {}
# A clearly named Startup-folder launcher starts PowerShell hidden; no console or toast popups.
$vbs=Join-Path $Root 'LaunchHidden.vbs'
@"
Set sh = CreateObject("WScript.Shell")
sh.Run "powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File ""$Root\Sentinel.ps1""", 0, False
"@ | Set-Content $vbs -Encoding ASCII
$startup=[Environment]::GetFolderPath('Startup')
$link=Join-Path $startup 'Ambaan WiFi Sentinel.lnk'
$ws=New-Object -ComObject WScript.Shell
$sc=$ws.CreateShortcut($link);$sc.TargetPath="$env:WINDIR\System32\wscript.exe";$sc.Arguments="`"$vbs`"";$sc.WorkingDirectory=$Root;$sc.Description='Ambaan WiFi Sentinel background network monitor';$sc.Save()
Write-Host "`nInstalled. It will start at your next sign-in." -ForegroundColor Green
Write-Host "To start now, run: wscript.exe `"$vbs`""
Write-Host "To stop it, end powershell.exe running Sentinel.ps1 in Task Manager."
Write-Host "To uninstall, run Uninstall.ps1."
