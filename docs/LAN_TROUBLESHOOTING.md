# LAN troubleshooting

Torque Riot uses UDP port **47800** (game), **47801** (finding games) and **47802** (ping).

## Phone hotspot (recommended)
1. Host phone: Settings → Hotspot & tethering → Wi-Fi hotspot → on. Mobile data can stay off —
   the game never uses the internet.
2. Other phones connect to that hotspot like any Wi-Fi.
3. The hotspot phone hosts (Multiplayer → Host a game); the others pick it from the list.
   Any phone on the hotspot can host, but the hotspot phone has the best connection to everyone.

## The game doesn't appear in the list
1. **Use Join by IP.** It always works when the devices can reach each other. The host's lobby
   shows "Others join with your IP: 192.168.x.y" — type that on the other phone.
2. **Same network?** Every device must be on the same Wi-Fi, or on the host's hotspot.
3. **Phone hotspot is the easiest setup.** Turn on hotspot on the host phone, connect the others
   to it, host the game. (Some phones hide broadcast traffic; the list may stay empty — Join by IP
   still works.)

## Join by IP fails ("Couldn't reach a host…")
- **Client isolation:** college, hotel, café and guest Wi-Fi often block devices from talking to
  each other. Use a phone hotspot or a home router instead.
- **Wrong IP:** use the IP shown in the host's lobby, not the router's or your public IP.
- **Host not in the lobby:** the host must be in the lobby (or match) when you join.

## Find your IP
- **Android:** Settings → About phone → Status (IP address), or Settings → Wi-Fi → tap the network.
  The host lobby also shows it.
- **Windows:** `Win+R` → `cmd` → `ipconfig` → "IPv4 Address" under your Wi-Fi adapter.

## Laptop as host (Windows)
- The first time you host, Windows Firewall asks whether to allow Godot/Torque Riot: tick
  **Private networks** and allow.
- Set your Wi-Fi to **Private**: Settings → Network & Internet → Wi-Fi → (your network) →
  Network profile type → Private. On "Public", Windows blocks incoming games.

## Messages you might see
- "Lobby full (8/8 players)." — 8 karts maximum; wait for a slot or ask the host to remove a bot.
- "A match is in progress." — join when the host is back in the lobby.
- "Different game version" — install the same APK/build on every device.
- "The host left the match." — the host closed the game or lost Wi-Fi.

## PC (Windows) and phone in the same match
- The Windows build and the Android build speak the same LAN protocol, so a laptop and phones can
  play together: either one can host. All devices must run the same version.
- The first time the PC hosts or searches for games, Windows asks whether Torque Riot may use the
  network. Tick **Private networks** and allow it. If you clicked Cancel: Windows Security → Firewall
  & network protection → Allow an app through firewall → tick Torque Riot (Private).
- Hotspot from the phone, laptop on that hotspot: works. If the laptop's game list stays empty, use
  Join by IP with the address shown on the host's lobby screen.
