HDR Valet
===============

Turns Windows HDR on while an HDR game is running, and back off once it closes (right away after a
play session; something that closes within 30 seconds of starting, usually a launcher, gets an
8-second grace period). After a play session, HDR goes off as soon as the game's window closes,
without waiting for the game to finish shutting down in the background. HDR is only for games: if it was already on when a game started, it's
left alone while you play and turned off when the game closes too.
It starts when you log in and lives in the system tray, with no window. To open it yourself,
double-click HDRValet.exe in this folder, or search the Start menu for "HDR Valet".
Opening it while it's already running does nothing.

It looks after itself: if it ever closes unexpectedly it starts again within 5 minutes, and if it
freezes for 90 seconds it closes itself so it can restart (both are noted in the log). It
remembers which displays it switched to HDR, so if it restarts mid-game it still turns HDR off
when the game closes.

New games just work
-------------------
hdr-library.csv lists games with native HDR (560 when it was set up). The app updates it from
PCGamingWiki by itself once a week (never while you're playing; if you're offline it retries 6 hours
later), then rechecks your games, so games that are released or gain HDR later are picked up too.
The app also checks for newly installed games on its own (about 20 seconds after an install
finishes, plus once an hour, never while you're playing). Any game found in the library is
switched to HDR automatically and you get a "New HDR game found" notification. Games are matched by
Steam app ID, otherwise by name ("Alan Wake 2" = "Alan Wake II").

Launchers covered: Steam, GOG Galaxy, Epic Games Launcher, Heroic (Epic, GOG, Amazon), Legendary,
Xbox app / Game Pass, EA app, Ubisoft Connect, Battle.net, Riot, Rockstar, Amazon Games, itch.io.

Tray icon
---------
The icon is the letters HDR, colored like a traffic light:
  green   HDR is on
  amber   auto-switching is paused
  red     HDR is off, watching for games
Hover over it to see the status, e.g. "HDR On: Monster Hunter Wilds".
Right-click (or left-click) for the menu:
  Pause / Resume auto-switching HDR
                                  Stop switching HDR for a while without uninstalling.
  Pause / Resume auto Night light Leave Night light alone during HDR games, for example late at
                                  night when you'd rather keep it on. Remembered until you resume.
  Turn HDR on now / off now       Manual switch. HDR you turn on by hand stays on until you turn
                                  it off, or until an HDR game you play closes.
  Edit game list                  A window listing your games: tick HDR for the ones that should
                                  switch HDR on. Search, "Only Native HDR Games", Add game... (pick the
                                  game's .exe for a game the scan can't find), and right-click a
                                  game to open its folder or go back to the automatic setting.
                                  Changes save as you make them.
  HDR display info                Your HDR monitor's peak brightness and what to set in games:
                                  peak brightness, paper white and UI brightness, in nits. Uses
                                  your Windows HDR Calibration profile if you have one, otherwise
                                  what the monitor reports. If the monitor isn't calibrated it
                                  explains Windows HDR Calibration (free from Microsoft) and opens
                                  it for you, with HDR on while it's open. Open it while a game
                                  is running to see that game's own HDR settings (for example
                                  Cyberpunk 2077's tone-mapping midpoint); it updates when a game
                                  starts or closes.
  Scan for new games              Checks for new games right now (it also does this by itself).
  Update HDR library now          Downloads the latest HDR game list right now (it also does
                                  this weekly). Hover to see when it last updated.
  Check for updates               Asks GitHub whether there's a newer HDR Valet (it also does this
                                  once a day, never mid-game). Nothing is downloaded. If there is
                                  one you get a notification with Update now / What's new buttons,
                                  and "Update to v..." appears at the top of this menu.
  Update to v...                  Downloads the new version from GitHub, checks it, installs it over
                                  this folder (your game list, settings and a newer HDR library are
                                  kept) and restarts HDR Valet.
  Open log                        What it did and when.
  Show notifications              HDR on/off and new-game notifications. Remembered.
  Night light                     Windows Night light is turned off right after HDR goes on, and
                                  back on 3 seconds after HDR goes off (sooner triggered a
                                  Windows bug that leaves the tint stuck). Both happen while the
                                  screen is still black from the HDR switch, so you don't see
                                  Settings opening to switch it. Stays off if its schedule ended
                                  during the game. Use "Pause auto Night light" to leave it alone.
                                  If the PC sleeps mid-game and Night light comes back on
                                  when it wakes, HDR goes back on first, then Night light off.
  Exit                            Closes it until you restart the PC, or until you open
                                  "HDR Valet" from the Start menu.

HDR mods, RTX HDR and Auto HDR
------------------------------
Games are ticked automatically only if they have their own HDR mode. If you add HDR another
way, such as an HDR mod (RenoDX, Special K), NVIDIA RTX HDR or Windows Auto HDR, tick the game
in Edit game list (or use Add game... if it isn't listed). These all need Windows HDR on, so
HDR Valet then turns it on for that game. Your tick is kept through future scans.

Files
-----
hdr-games.csv           Your installed games. HDR = Yes/No decides whether HDR switches on.
                          Support  native HDR support (Yes, No, Mod needed, Unknown, Not listed)
                          AutoHDR  what the automatic check decided. If you change HDR yourself so it
                                   differs from AutoHDR, your choice is kept from then on.
                        Changes take effect within a couple of seconds; no restart needed.
hdr-library.csv         Games with native HDR (used to decide HDR for new games). From PCGamingWiki,
                        CC BY-NC-SA 3.0: see DATA-LICENSE.txt.
DATA-LICENSE.txt        The license and credit for hdr-library.csv.
Update-Library.ps1      Downloads hdr-library.csv. A failed or incomplete download never replaces it.
Scan-Games.ps1          Finds installed games and updates hdr-games.csv.
Check-Update.ps1        Asks GitHub for the latest release version (downloads nothing).
Update-App.ps1          Downloads and installs a new version, only when you choose Update.
HDRValet.exe            Starts the tray app with no window. Built from Launcher.cs by
                        Build-Launcher.ps1 (run by Install-HdrWatcher.ps1), which also draws
                        the app icon: the tray icon's green HDR letters.
Watch-Hdr.ps1           The tray app.
GameListWindow.ps1      The Edit game list window.
HdrInfo.ps1             The HDR display info window (reads brightness from the HDR color profile,
                        the monitor's EDID, or DirectX).
HdrGameTips.ps1         Per-game HDR settings shown in HDR display info, worked out for your
                        monitor's peak brightness.
HdrDisplay.ps1          Shared code for reading and switching HDR.
NightLight.ps1          Turns Night light on/off by pressing its button in Settings.
Install.cmd             Double-click to install (runs Install-HdrWatcher.ps1).
Uninstall.cmd           Double-click to remove it.
Install-HdrWatcher.ps1  Sets up the login task and (re)starts the tray app.
                        Run with -Uninstall to remove it.
hdr-icon.png/.ico       Icons for notifications and the app.
settings.json           Remembers the notifications and Night light choices, and which update
                        you were told about.
state.json              Which displays it turned HDR on for, and whether it paused Night light
                        (only while a game is running).
exited.flag             Left by Exit so the auto-restart stays off until you restart the PC.
watcher.log             What it did and when.

Install and uninstall
---------------------
Double-click Install.cmd to install (or to restart it after an update), Uninstall.cmd to remove it.
Keep this folder where it is: HDR Valet runs from here.

Commands (PowerShell, run in this folder)
-----------------------------------------
Install, or reinstall / restart it (e.g. after editing the scripts; also rebuilds HDRValet.exe):
  powershell -ExecutionPolicy Bypass -File .\Install-HdrWatcher.ps1
Uninstall:
  powershell -ExecutionPolicy Bypass -File .\Install-HdrWatcher.ps1 -Uninstall

Adding a game the scan can't find: Edit game list > Add game..., or add a row to hdr-games.csv
with Launcher set to Manual, HDR set to Yes, and InstallPath set to the game's folder.

Notes
-----
- Turn on HDR in each game's own settings once; after that it will be correct every launch.
- If a game freezes with its window still open, HDR stays on: press Win + Alt + B,
  or use "Turn HDR off now".
- A game's helper programs (crash reporters, installers) are ignored.
- A game that isn't in the library yet can be ticked in Edit game list yourself.
- Windows may hide new tray icons in the overflow (^) area. To keep it visible, open
  Settings > Personalization > Taskbar > Other system tray icons and turn on Windows PowerShell.

Credits and licenses
--------------------
The HDR game list (hdr-library.csv) comes from PCGamingWiki (https://www.pcgamingwiki.com),
written by the PCGamingWiki contributors and licensed under CC BY-NC-SA 3.0
(https://creativecommons.org/licenses/by-nc-sa/3.0/). hdr-library.csv is shared under that same
license, so it may only be used non-commercially. HDR Valet is free, and must stay free while it
includes the list. Details in DATA-LICENSE.txt.

The per-game HDR settings in HDR display info (HdrGameTips.ps1) are based on the HDR
measurements and setup guides by Kristian Lund at HDR Game Analysis (https://hdrgameanalysis.com),
which measures what each game really outputs rather than what its sliders say. Games the site
doesn't cover use PCGamingWiki's HDR notes. Visit the site for the full analysis of each game.

HDR Valet's code is Copyright (C) 2026 RaizerLeaf, licensed under the GNU General Public License
v3.0 (see LICENSE): you can use, study, change and share it, and shared versions must stay open
source under the same license.
