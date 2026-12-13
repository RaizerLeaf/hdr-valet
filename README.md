# HDR Valet

**Windows HDR on for your games, off for everything else. Like a console: start a game and HDR turns on, quit and it turns off.**

HDR Valet sits in the system tray as a small **HDR** icon. When a game with native HDR starts, it switches Windows HDR on; when the game closes, it switches HDR back off, so your desktop stays in SDR.

## Features

- **Automatic:** finds your installed games and knows which ones have native HDR, using a list of about 560 games that updates itself weekly.
- **All the usual launchers:** Steam, GOG Galaxy, Epic Games, Heroic (Epic, GOG, Amazon), Legendary, Xbox app / Game Pass, EA app, Ubisoft Connect, Battle.net, Riot, Rockstar, Amazon Games and itch.io.
- **Picks up new games by itself:** install a game and it's checked within about 20 seconds, so new HDR games just work.
- **Handles launchers:** HDR doesn't flicker off when a launcher hands over to the actual game.
- **Switches off as soon as you quit:** HDR goes off when the game's window closes, not seconds later when the game finally finishes shutting down in the background.
- **Game list window:** tick or untick HDR per game, add games it can't find, search, and see which games have native HDR.
- **Works with HDR mods, RTX HDR and Auto HDR:** RenoDX, Special K, NVIDIA RTX HDR and Windows Auto HDR all need Windows HDR on. Tick the game in the game list and HDR turns on for it like any native HDR game.
- **HDR display info:** shows your monitor's real peak brightness (from your Windows HDR Calibration profile, or what the monitor reports) and suggests **peak brightness**, **paper white** and **UI brightness** to set in games. Open it while a game is running to see that game's own HDR settings, such as Cyberpunk 2077's tone-mapping midpoint, worked out for your monitor's peak brightness. It covers over 70 games with native HDR, using the measurements from [HDR Game Analysis](https://hdrgameanalysis.com). If your monitor isn't calibrated, it explains Windows HDR Calibration and opens it for you.
- **Pauses Night light:** Windows Night light distorts HDR colors, and a Windows bug can leave its tint stuck when HDR switches while it's on. HDR Valet turns it off right after HDR goes on and back on a few seconds after HDR goes off, while the screen is still black from the switch, so you don't see Settings opening to switch it. If its schedule ended during the game, it stays off. If the PC sleeps mid-game and Night light's schedule switches it back on when it wakes, HDR Valet puts HDR back on first and then turns Night light off again (the only order that works). Use **Pause auto Night light** in the menu to leave it alone, for example late at night.
- **Tells you about updates:** checks GitHub once a day for a new version and shows a notification with an **Update now** button. Nothing is downloaded until you click it; your game list and settings are kept.
- **Looks after itself:** restarts itself if it ever stops, and remembers what it switched on, so HDR still turns off even after a restart mid-game.

## Install

1. Download **HDR-Valet-x.y.z.zip** from [Releases](../../releases) and extract it to a folder you'll keep, for example `Documents\HDR Valet`.
2. Double-click **Install.cmd**.

That's it. HDR Valet starts now and every time you log in. You can also open it from the Start menu (**HDR Valet**). To remove it, double-click **Uninstall.cmd**.

If Windows shows "Windows protected your PC" when you run Install.cmd, click **More info → Run anyway**, or right-click the zip → **Properties → Unblock** before extracting.

**Requirements:** Windows 11 (Windows 10 may work) and an HDR-capable monitor. Nothing else to install: it uses the PowerShell and .NET that come with Windows.

## Using it

Right-click (or left-click) the **HDR** tray icon:

| Menu item | What it does |
|---|---|
| Pause / Resume auto-switching HDR | Stop switching HDR for a while. |
| Pause / Resume auto Night light | Leave Night light alone during HDR games, for example late at night when you'd rather keep it on. Remembered until you resume it. |
| Turn HDR on now / off now | Manual switch. |
| Edit game list | Choose which games switch HDR on. |
| HDR display info | Your monitor's brightness and suggested in-game HDR settings. |
| Scan for new games | Check for new games now (it also does this by itself). |
| Update HDR library now | Download the latest HDR game list now (it also does this weekly). |
| Check for updates | See if there's a newer HDR Valet (it also checks daily). When there is, **Update to v…** appears at the top of the menu. |
| Open log | What it did and when. |
| Show notifications | HDR on/off and new-game notifications. |

| Exit | Close it until you restart the PC or open it from the Start menu. |

The icon works like a traffic light: **green** when HDR is on, **amber** when paused, **red** when HDR is off. Turn on HDR in each game's own settings once; after that it's right every launch.

More detail is in [README.txt](README.txt).

## Credits and licenses

- The HDR game list (`hdr-library.csv`) comes from [PCGamingWiki](https://www.pcgamingwiki.com), written by the PCGamingWiki contributors and licensed under [CC BY-NC-SA 3.0](https://creativecommons.org/licenses/by-nc-sa/3.0/). The list is shared under the same license, so it may only be used non-commercially. See [DATA-LICENSE.txt](DATA-LICENSE.txt).
- The per-game HDR settings in HDR display info ([`HdrGameTips.ps1`](HdrGameTips.ps1)) are based on the HDR measurements and setup guides by Kristian Lund at **[HDR Game Analysis](https://hdrgameanalysis.com)**, which measures what each game really outputs rather than what its sliders say. Games the site doesn't cover use PCGamingWiki's HDR notes. For the full analysis of a game, with waveforms and comparisons, see its page on [hdrgameanalysis.com](https://hdrgameanalysis.com).
- HDR Valet's code is Copyright (C) 2026 RaizerLeaf, licensed under the [GNU General Public License v3.0](LICENSE). You can use, study, change and share it; shared versions must stay open source under the same license.
