AMBAAN WIFI SENTINEL
====================

Companion to the uploaded Ambaan-WiFi-Guard project. PowerShell 5.1+, Windows 10/11.

INSTALL
1. Extract this folder somewhere permanent, e.g. Documents\Ambaan-WiFi-Sentinel.
2. Create a Telegram bot with @BotFather and copy its token.
3. Send /start to your new bot. Obtain your numeric chat ID:
   - In a browser, open https://api.telegram.org/botYOUR_TOKEN/getUpdates
   - Find message.chat.id in the response.
   - Do not share the token or URL; it grants control of your bot.
4. In Discord, create a channel webhook and copy its URL (optional).
5. Open PowerShell in this folder and run:
   powershell -NoProfile -ExecutionPolicy Bypass -File .\Install.ps1
   Paste the Telegram token, chat ID and optional Discord webhook when prompted.
6. It creates a clearly named Startup-folder shortcut. It starts hidden at sign-in.
   To start immediately: wscript.exe ".\LaunchHidden.vbs"

TELEGRAM COMMANDS
/start or /help
/connected
/all
/rename AA-BB-CC-DD-EE-FF Living Room TV
/speedtest

IMPORTANT LIMITATIONS
- This uses Windows ICMP ping + ARP/neighbour cache. It is not the Jio router's
  authoritative station/client list. Sleeping devices, clients that block ping,
  client isolation, multiple subnets and Wi-Fi roaming can cause missed or delayed
  events. A device disappearing from this PC's neighbour cache is not proof it
  disconnected from Wi-Fi. Notifications say "no longer detected" for that reason.
- Rename changes the local display alias only; it does not rename the device/router.
- Speed test is download-only and transfers about 10 MB via Cloudflare.
- Jio AirFiber device blocking is not included. Router admin interfaces and APIs
  vary by model/firmware; do not send guessed commands to the router. Use the
  router's official app/admin page to block a device after verifying its MAC.
- This is designed for a network you own or are authorised to administer.
- config.json contains secrets. Keep it private. Do not upload/share it.
- The monitor runs in the background but is not stealth software: it has a named
  Startup entry and can be stopped/uninstalled by the PC owner.

UNINSTALL
Run:
powershell -NoProfile -ExecutionPolicy Bypass -File .\Uninstall.ps1

TROUBLESHOOT
Data\sentinel.log records errors. Data\state.json stores the device history.

JIO AIRFIBER ROUTER DISCOVERY (READ ONLY)
Your configured router target is http://192.168.31.1. Before attempting local
router integration, run this read-only probe from a PC connected to that Wi-Fi:

  powershell -NoProfile -ExecutionPolicy Bypass -File .\Router-Discovery.ps1

It checks common web-management ports and records HTTP response/title/server
metadata in Data\router-discovery.txt. It does NOT log in, alter router settings,
or try undocumented/private APIs. The PC running the script must be connected
to the Jio AirFiber network; this assistant cannot access your private LAN.

AUTHORITATIVE JIO AIRFIBER DEVICE LIST AND BLOCKING
Jio's published AirFiber instructions currently direct users to the JioHome app:
  1. Sign in with the registered mobile number and OTP.
  2. Open Network > Devices > All.
  3. Select the device and enable Block Internet to block it.
  4. To restore access, switch Block Internet off (Jio's help page also describes
     this as switching off Block Device).

Jio documents the app workflow, but does not publish a supported local HTTP API
for the 192.168.31.1 admin page in the materials reviewed. Therefore /block and
/unblock are intentionally NOT wired to guessed endpoints. The current bot's
/connected and /all remain Windows LAN discovery/history, not router-authoritative.

NEXT INTEGRATION STEP
Run Router-Discovery.ps1 and share Data\router-discovery.txt plus a screenshot
of the logged-in 192.168.31.1 page (hide serial numbers, public IPs, QR codes,
Wi-Fi passwords, account/mobile details). Also share a screenshot of JioHome's
Network > Devices screen with device identifiers partly masked if desired.
We can then determine whether the router exposes a documented/local supported
management interface. If not, keep the official JioHome workflow as the control
plane rather than automate private app endpoints or store your Jio OTP/session.
