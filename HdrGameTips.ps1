# Per-game HDR settings for HDR display info (dot-sourced by HdrInfo.ps1).
# Shown in HDR display info while that game is running.
#   Match     regex on the game's name in the game list (the first match wins)
#   Settings  rows of (setting name, value). In a value, {peak} {paper} {ui} are the nits suggested
#             for your monitor. A value can also be a scriptblock that gets the advice ($a.Peak etc.)
#             and returns the text, for settings that follow a table of display peaks.
#   Note      how to fine-tune it by eye, or anything else worth knowing.
#   Source    where the numbers come from, shown after the note.
# Sources: HDR Game Analysis (hdrgameanalysis.com), which measures what each game really outputs,
# where it covers the game; otherwise each game's HDR notes on PCGamingWiki.
$HdrGameTips = @(
    @{ Match = '^007 First Light'
       Settings = @(
           @('Peak brightness', 'Automatic, from Windows HDR Calibration'),
           @('Brightness', { param($a) if (-not $a.Peak) { return '180 to 250' }; Get-HdrTableValue $a.Peak @(0,'180 to 250', 1000,'250 to 300', 1500,'300 to 350') }))
       Note = 'The one brightness slider raises mid-tones and highlights together; the game cuts anything above your calibrated peak. Values are dark-room starting points: go higher in a bright room. Most light sources stay around 1000-1200 nits, even on brighter displays.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^A Plague Tale:? Requiem'
       # Brightness slider vs paper white: -5 = 120, -4 = 160, -3 = 200, -2 = 230, -1 = 280, 0 (default) = 350 nits.
       Settings = @(
           @('Peak brightness', 'Automatic, from Windows HDR Calibration'),
           @('Brightness', { param($a) if (-not $a.Peak) { return '-3 (about 200 nits paper white)' }; Get-HdrTableValue $a.Peak @(0,'-5', 500,'-4', 800,'-3', 1300,'-2 (or -1)', 1800,'-1 (or 0)') }))
       Note = 'The default brightness (0) is about 350 nits paper white, far brighter than the 200 most displays want, so lower it. Even then the brightest mid-tones stay a bit hot. A RenoDX HDR mod is in progress on the RenoDX Discord (it did not work with ray tracing).'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Ace Combat 8'
       # HDR Luminosity (cut-off) steps: 10 = 390, 12 = 480, 17 = 720, 19 = 805, 23 = 1000 nits (default and max).
       # HDR Brightness steps (peak it outputs): 5 = 400, 12 = 790, 16 = 1000 nits.
       Settings = @(
           @('HDR luminosity', { param($a) if (-not $a.Peak) { return '23 (1000 nits)' }; if ($a.Peak -lt 390) { return '10 or a little lower' }; Get-HdrTableValue $a.Peak @(390,'10 (390 nits)', 480,'12 (480 nits)', 720,'17 (720 nits)', 805,'19 (805 nits)', 1000,'23 (1000 nits, the most)') }),
           @('HDR brightness', { param($a) if (-not $a.Peak) { return '16 (1000 nits)' }; if ($a.Peak -lt 400) { return '5 or a little lower' }; Get-HdrTableValue $a.Peak @(400,'5 (400 nits)', 790,'12 (790 nits)', 1000,'16 (1000 nits)') }),
           @('UI brightness', '7 (cockpit HUD about 200-240 nits)'))
       Note = 'HDR stops at 1000 nits. HDR brightness moves mid-tones and peak together and highlights clip with no roll-off, so lower it only if the game looks too bright overall. The default UI is far too bright. A RenoDX mod (beta) needs the anti-cheat removed and only works in the campaign.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Alan Wake (2|II)\b'
       Settings = @(
           @('Peak brightness', 'Automatic, from Windows HDR Calibration'),
           @('Game brightness', '50 (the default, about 200 nits)'))
       Note = 'The game outputs exactly the peak you set in Windows HDR Calibration, so calibrate first. Raise brightness a little in a bright room (it goes up to about 500 nits).'
       Source = 'HDR Game Analysis' }
    @{ Match = "^Assassin's Creed:? Black Flag"
       # Exposure vs paper white: -1.0 = 100, -0.5 = 143, 0 = 203, 0.5 = 286, 1.0 = 400 nits.
       Settings = @(
           @('Max luminance', '{peak}'),
           @('Exposure', { param($a) if (-not $a.Peak) { return '0 (203 nits paper white)' }; Get-HdrTableValue $a.Peak @(0,'-1.0 to -0.5', 500,'-0.6 to -0.3', 800,'-0.2 to 0.2', 1300,'0.3 to 0.5', 1800,'0.6 to 0.8') }))
       Note = 'Blacks are raised (about 0.05 nits) and raising exposure lifts the shadows further, so stay at the low end if you prefer contrast. Exposure 0 is about 203 nits paper white. The RenoDX HDR mod (beta) fixes the black levels.'
       Source = 'HDR Game Analysis' }
    @{ Match = "^Assassin's Creed Mirage"
       Settings = @(
           @('With the RenoDX mod: max luminance', '{peak}'),
           @('With the RenoDX mod: exposure', { param($a) if (-not $a.Peak -or $a.Peak -lt 1500) { return '0 (about 203 nits paper white)' }; '0.5 (about 340 nits paper white)' }),
           @('Without it: exposure', '-0.2'),
           @('Without it: max luminance', { param($a) if (-not $a.Peak) { return 'About 1.25x your peak' }; if ($a.Peak -le 1000) { return "$([int]([Math]::Round($a.Peak * 1.25 / 10) * 10))" }; "$([int]([Math]::Round((Get-HdrTableValue $a.Peak @(1000,1250, 2000,4000) -Interpolate) / 10) * 10))" }))
       Note = 'The game''s own HDR has raised blacks and squashed shadows that the sliders can''t fix. Use the RenoDX HDR mod: it makes max luminance accurate and turns exposure into a real paper white slider.'
       Source = 'HDR Game Analysis' }
    @{ Match = "^Assassin's Creed Shadows"
       Settings = @(
           @('Max luminance', '{peak}'),
           @('Exposure (with the RenoDX mod)', { param($a) if (-not $a.Peak -or $a.Peak -le 1000) { return '0 (about 203 nits paper white)' }; $v = [Math]::Min(0.6, ($a.Peak - 1000) / 1000 * 0.6); $v.ToString('0.0', [Globalization.CultureInfo]::InvariantCulture) }))
       Note = 'The game''s own HDR has raised blacks and is far too bright in sunlight, and its exposure slider lifts the blacks further. Use the RenoDX HDR mod, which fixes both. Without it, only lowering exposure a little helps.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Avatar:? Frontiers of Pandora'
       # Measured after the January 2026 patch: slider 1050 = 1000, 1600 = 1500, 2200 = 2000 nits output.
       Settings = @(
           @('Max luminance', { param($a) if (-not $a.Peak) { return 'A little above your peak' }; if ($a.Peak -le 1000) { return "$([int]([Math]::Round($a.Peak * 1.05 / 10) * 10))" }; "$([int]([Math]::Round((Get-HdrTableValue $a.Peak @(1000,1050, 1500,1600, 2000,2200) -Interpolate) / 10) * 10))" }),
           @('Brightness', { param($a) if ($a.Peak -and $a.Peak -ge 1500) { '20 (the default)' } else { '16 (or 15)' } }))
       Note = 'The January 2026 patch fixed the raised blacks but made the game output a little less than the max luminance slider says, hence the higher value. Brightness 20 is about 300-400 nits paper white; going below 15 crushes shadows.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Avowed'
       Settings = @(
           @('Max luminance', { param($a) if (-not $a.Peak) { return 'A little above your peak' }; if ($a.Peak -le 1000) { return "$([int]([Math]::Round($a.Peak * 1.08 / 10) * 10))" }; "$([int]([Math]::Round((Get-HdrTableValue $a.Peak @(1000,1080, 2000,2420) -Interpolate) / 10) * 10))" }),
           @('Contrast', '920'))
       Note = 'The game outputs a bit less than max luminance says (1000 gives about 930 nits), hence the higher value. Contrast 920 removes the raised blacks of the default. Paper white is fixed at about 203 nits; the RenoDX HDR mod lets you raise it.'
       Source = 'HDR Game Analysis' }
    @{ Match = "^Baldur'?s Gate 3"
       Settings = @(
           @('Contrast', '1.25'),
           @('Brightness', 'Default'))
       Note = 'Contrast 1.25 mostly fixes the raised blacks and grey shadows; raising it also lifts mid-tones and peak, so leave brightness alone. The calibration screen has no nit values. On PC the RenoDX HDR mod is much better: it fixes the gamma mismatch and black levels and gives real peak and paper white control.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Battlefield.?6'
       Settings = @(
           @('Max luminance (multiplayer slider)', { param($a) if (-not $a.Peak) { return 'Your peak / 100 (10 = 1000 nits)' }; "$([int][Math]::Round($a.Peak / 100))" }),
           @('HDR10PeakLuma in PROSAVEbf6sp_profile (campaign)', '{peak}'),
           @('World brightness', 'To taste'))
       Note = 'Ignore the calibration screens. The multiplayer slider is nits / 100 and the game really outputs it. The campaign has its own unnumbered slider, so set HDR10PeakLuma in the campaign profile file instead. Anti-cheat blocks ReShade.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Beast of Reincarnation'
       # Max Brightness clicks vs peak: 10 = 520, 20 = 625, 30 = 736, 40 = 830 (default), 50 = 930, 60 = 1100,
       # 70 = 1246, 80 = 1380, 90 = 1530, 100 = 1660 nits.
       Settings = @(
           @('Max brightness', { param($a) if (-not $a.Peak) { return '40 (830 nits, the default)' }; if ($a.Peak -lt 520) { return '10 or a little lower' }; Get-HdrTableValue $a.Peak @(520,'10 (520 nits)', 625,'20 (625 nits)', 736,'30 (736 nits)', 830,'40 (830 nits)', 930,'50 (930 nits)', 1100,'60 (1100 nits)', 1246,'70 (1246 nits)', 1380,'80 (1380 nits)', 1530,'90 (1530 nits)', 1660,'100 (1660 nits, the most)') }),
           @('Middle grays', 'To taste'))
       Note = 'Middle grays sets overall brightness but also lifts the shadows in an already foggy game. On PC, the Unreal Engine 5 RenoDX mod (Extended version) gives better HDR, and an Engine.ini file can turn off the blurry chromatic aberration.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Borderlands.?4'
       Settings = @(, @('Max luminance', 'Automatic, from Windows HDR Calibration: don''t change it in the game'))
       Note = 'Changing max luminance in the game''s menu caps it at 1000 nits until you reinstall. Paper white is fixed at about 203 nits, fine for 800-1200 nit displays. On PC, the RenoDX HDR mod adds paper white and black level settings and fixes the SDR/HDR gamma difference.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Call of Duty:? Black Ops 7'
       # White Point vs peak: 0.64 = 325, 0.66 = 390, 0.68 = 450, 0.71 = 610, 0.73 = 725, 0.74 = 825, 0.76 = 970,
       # 0.78 = 1200, 0.81 = 1540, 0.83 = 1900, 0.85 = 2250, 0.86 = 2450, 0.88 = 2900 nits.
       Settings = @(
           @('Black level', 'All the way left'),
           @('White point', { param($a) if (-not $a.Peak) { return '0.76 (about 1000 nits)' }; Get-HdrTableValue $a.Peak @(0,'0.64 (325 nits)', 390,'0.66 (390 nits)', 450,'0.68 (450 nits)', 610,'0.71 (610 nits)', 725,'0.73 (725 nits)', 825,'0.74 (825 nits)', 970,'0.76 (970 nits)', 1200,'0.78 (1200 nits)', 1540,'0.81 (1540 nits)', 1900,'0.83 (1900 nits)', 2250,'0.85 (2250 nits)', 2450,'0.86 (2450 nits)', 2900,'0.88 (2900 nits)') }))
       Note = 'Don''t follow the setup screen''s instructions: depending on your display they set HDR too bright or too dim. Above about 1500 nits the game outputs a little less than the table.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Call of Duty:? Modern Warfare (4|IV)'
       # Peak slider vs real in-game peak: 0.65 = 500, 0.70 = 800, 0.73 = 1000, 0.75 = 1300, 0.77 = 1500, 0.80 = 2000,
       # 0.82 = 2500, 0.84 = 3000 nits. The setup screen's logo shows 30-45% less.
       Settings = @(
           @('Peak brightness', { param($a) if (-not $a.Peak) { return '0.73 (1000 nits)' }; Get-HdrTableValue $a.Peak @(0,'0.65 (500 nits)', 800,'0.70 (800 nits)', 1000,'0.73 (1000 nits)', 1300,'0.75 (1300 nits)', 1500,'0.77 (1500 nits)', 2000,'0.80 (2000 nits)', 2500,'0.82 (2500 nits)', 3000,'0.84 (3000 nits)') }),
           @('Minimum luminance and brightness', 'Defaults'))
       Note = 'The game peaks 30-45% brighter than the setup screen''s logo, so set the slider for the real peak. Following the setup screen instead gives brighter but clipped highlights. Paper white and UI brightness can''t be changed; multiplayer text reaches about 1100 nits.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^The Callisto Protocol'
       Settings = @(
           @('Max luminance', { param($a) if (-not $a.Peak) { return '1000' }; Get-HdrTableValue $a.Peak @(0,'600', 800,'800', 1000,'1000', 2000,'2000', 3000,'3000') }),
           @('Black point', 'All the way left'),
           @('Brightness', 'About 24 steps right, or to taste'))
       Note = 'Max luminance only offers 600, 800, 1000, 2000 and 3000, but the game outputs exactly what it says. The old raised blacks were fixed long ago. A very dark game where HDR shows much more shadow detail than SDR.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^CONTROL Resonant'
       Settings = @(
           @('Peak brightness', 'Automatic, from Windows HDR Calibration'),
           @('HDR brightness', '50 (the default)'),
           @('UI brightness', '50 (the default, about 180 nits)'))
       Note = 'Raising HDR brightness only lifts the foggy shadows and the already very bright highlights. On PC, the RenoDX HDR mod fixes the oversaturated colors and tames the brightest areas. Turn off lens distortion (chromatic aberration) and vignette.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Control( Ultimate Edition)?$'
       Settings = @(
           @('Peak brightness', 'Automatic, from Windows HDR Calibration'),
           @('m_eHDRPreset in renderer.ini', '2'))
       Note = "Control's menu HDR only reaches about 275 nits. The real HDR is hidden: close the game, open its renderer.ini settings file and set m_eHDRPreset to 2. The Game Pass version has no HDR."
       Source = 'HDR Game Analysis' }
    @{ Match = '^Crimson Desert'
       Settings = @(
           @('Max brightness', '{peak}'),
           @('Exposure', { param($a) if (-not $a.Peak) { return '40 (about 203 nits paper white)' }; "$([int][Math]::Min(50, [Math]::Max(40, [Math]::Round(40 + ($a.Peak - 1000) / 100))))" }))
       Note = 'The game outputs exactly the max brightness you set: use your peak on a 10% window. Exposure 40 is about 203 nits paper white and 50 about 280-300; going outside 40-50 crushes or lifts the shadows.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Cyberpunk 2077'
       # Patch 2.51 table, per display peak: Maximum Brightness, Tone-Mapping Midpoint, Paper White slider.
       # The game outputs about 1.25x the Maximum Brightness value, hence about 0.8x the display's peak.
       Settings = @(
           @('HDR mode', 'HDR10 PQ'),
           @('Maximum brightness', { param($a) if (-not $a.Peak) { return 'About 0.8x your peak' }; if ($a.Peak -lt 400) { return "$([int]([Math]::Round($a.Peak * 0.8 / 10) * 10))" }
                                     "$([int]([Math]::Round((Get-HdrTableValue $a.Peak @(400,330, 600,490, 800,640, 1000,800, 1250,1000, 1500,1190, 1750,1390, 2000,1590, 2500,1990, 3000,2390) -Interpolate) / 10) * 10))" }),
           @('Tone-mapping midpoint', { param($a) if (-not $a.Peak) { return '0.9' }
                                        (Get-HdrTableValue $a.Peak @(400,0.7, 600,0.8, 800,0.9, 1500,1.0)).ToString('0.0', [Globalization.CultureInfo]::InvariantCulture) }),
           @('Paper white (sets HUD brightness)', { param($a) if (-not $a.Peak) { return '200' }
                                                    "$(Get-HdrTableValue $a.Peak @(400,100, 600,140, 800,170, 1000,200))" }),
           @('HDR10 PQ saturation', '0'),
           @('Film grain', 'Off'))
       Note = "Maximum brightness is set below your peak because the game outputs about 1.25x what the slider says. If daytime looks too bright, lower the midpoint by 0.1. With film grain on, set maximum brightness to your full peak and the midpoint to 0.8."
       Source = 'HDR Game Analysis, patch 2.51' }
    @{ Match = '^DEATH STRANDING 2'
       Settings = @(
           @('HDR', 'On, with the in-game HDR settings at their defaults'),
           @('Upscaler', 'Not DLSS, unless you use the RenoDX mod'))
       Note = 'With DLSS the game''s HDR stops at about 300 nits, so the sky and highlights look washed out; another upscaler avoids it. The RenoDX HDR mod (it has a DLSS-friendly version) fixes this and the other HDR issues.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^DEATH STRANDING'
       Settings = @(, @('Luminosity', 'Match your peak, {peak} nits'))
       Note = "The HDR option only shows up in the game's settings while Windows HDR is on, which HDR Valet does as the game starts. Use the slider's on-screen guide."
       Source = 'PCGamingWiki' }
    @{ Match = '^Destiny.?2'
       Settings = @(
           @('Peak brightness', { param($a) if (-not $a.Peak -or $a.Peak -ge 1000) { '1000 (the default)' } else { "$($a.Peak)" } }),
           @('Midpoint', '50 (the default)'))
       Note = 'Raising peak brightness above 1000 also brightens shadows and mid-tones and washes the game out, so even brighter displays look best at the defaults. On dim displays (around 500 nits) the game may look too dark.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^DOOM:? The Dark Ages'
       Settings = @(, @('Max luminance', { param($a) if (-not $a.Peak) { return 'About 1.3x your peak' }; if ($a.Peak -le 1000) { return "$([int]([Math]::Round($a.Peak * 1.3 / 10) * 10))" }; "$([int]([Math]::Round((Get-HdrTableValue $a.Peak @(1000,1300, 2000,3800) -Interpolate) / 10) * 10))" }))
       Note = 'Measured suggestion: about 1300 for a 1000-nit display and 3800 for 2000 nits. The defaults look flat; with brighter settings black levels stay perfect, though the game''s fog lowers contrast.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^ELDEN RING'
       Settings = @(
           @('Maximum brightness', '{peak}'),
           @('Brightness', '5 (the default)'))
       Note = 'Brightness moves shadows, mid-tones and peak together: 0 = 1000, 5 = 1500, 10 = 2000 nits of peak. If HDR looks washed out and grey, start Elden Ring right after a restart with exclusive fullscreen. On PC, the RenoDX HDR mod separates the settings and can turn off chromatic aberration.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^FINAL FANTASY VII REBIRTH'
       # Measured HDR luminance steps: 1 = 330 nits ... 10 = 1000 nits.
       Settings = @(
           @('Brightness', '0 (1 or 2 in a bright room)'),
           @('HDR luminance', { param($a) if (-not $a.Peak) { return '10' }
                                $n = Get-HdrTableValue $a.Peak @(330,1, 400,2, 480,3, 550,4, 630,5, 700,6, 780,7, 850,8, 930,9, 1000,10)
                                "$n ($(@(330,400,480,550,630,700,780,850,930,1000)[$n - 1]) nits)" }))
       Note = 'Brightness raises the black level too, so keep it low. The game stops at 1000 nits; on PC the RenoDX HDR mod adds better settings and up to 4000 nits.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^FINAL FANTASY VII REMAKE'
       Settings = @()
       Note = "Use the game's own HDR brightness screen. Some indoor areas (Seventh Heaven, Cloud's apartment) look much brighter than the rest: that's the game, not your settings."
       Source = 'PCGamingWiki and player reports' }
    @{ Match = '^Forza Horizon 5'
       Settings = @(
           @('HDR white point', '{peak}'),
           @('Brightness', { param($a) if (-not $a.Peak) { return '200 to 250' }; Get-HdrTableValue $a.Peak @(0,'180 to 200', 800,'200 to 250', 1300,'250 to 350') }))
       Note = 'White point is exactly what the brightest lights output, so use your peak. Brightness is a real paper white slider (300, the default, is about 300 nits). Lower it for darker nights, at the cost of daytime brightness.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Forza Horizon 6'
       # In-game HDR, peak slider / paper white -> measured output: 800/250 = 783, 1000/300 = 970, 1300/300 = 1200,
       # 1800/300 = 1495, 3000/330 = 1960, 4500/400 = 2470 nits. Under 800 nits it outputs what you set.
       Settings = @(
           @('Peak brightness / content paper white', { param($a) if (-not $a.Peak) { return '1000 / 300' }; if ($a.Peak -lt 800) { return "$($a.Peak) / 200" }; Get-HdrTableValue $a.Peak @(800,'800 / 250', 1000,'1000 / 300', 1200,'1300 / 300', 1500,'1800 / 300', 1950,'3000 / 330', 2450,'4500 / 400') }),
           @('With the RenoDX mod', 'Peak brightness {peak}, paper white 250-330'))
       Note = 'Above 800 nits the game outputs less than the peak slider says unless paper white goes up too, hence the pairs. The RenoDX HDR mod uses the same sliders but really outputs your peak and lowers the blacks, so you can raise paper white without grey shadows.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Gears of War:? E-Day'
       Settings = @(
           @('HDR mid point', { param($a) if (-not $a.Peak) { return '12 (about 203 nits paper white)' }; Get-HdrTableValue $a.Peak @(0,'7', 700,'10', 800,'12', 1500,'15', 1800,'18') }),
           @('HDR max nits', { param($a) if (-not $a.Peak) { return 'A little above your peak' }; if ($a.Peak -le 800) { return "$($a.Peak)" }; "$([int]([Math]::Round((Get-HdrTableValue $a.Peak @(800,800, 1000,1100, 1500,1700, 2000,2300) -Interpolate) / 10) * 10))" }),
           @('HDR black level', { param($a) if ($a.Peak -and $a.Peak -ge 1500) { '0.1' } else { '0.2 (the default)' } }),
           @('HDR UI brightness', '0.75 (about 215 nits)'))
       Note = 'At the default mid point (7) the game is dim, about 130-150 nits paper white; 12 is about 203. Going above 18 lifts the shadows too much. The game outputs less than max nits says on bright displays, hence the higher value. The default UI (1.5) is about 450 nits.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Gothic( 1)? Remake'
       Settings = @(, @('Peak brightness', 'Fixed at 1000 nits (no setting in the game)'))
       Note = 'The game uses Unreal Engine 5''s standard HDR, capped at 1000 nits; you can raise it in the game''s Engine.ini. The RenoDX mod for Unreal Engine 5 (Extended version) is the better option.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Halo:? Campaign Evolved'
       Settings = @(
           @('HDR', { param($a) if (-not $a.Peak) { return 'Your peak (up to 2000)' }; "$([Math]::Min(2000, $a.Peak))" }),
           @('Brightness', { param($a) if (-not $a.Peak) { return '0' }; Get-HdrTableValue $a.Peak @(0,'-3', 1000,'0', 1500,'5', 2000,'10') }),
           @('Contrast', { param($a) if (-not $a.Peak) { return '15' }; Get-HdrTableValue $a.Peak @(0,'10', 1000,'15', 1500,'20', 2000,'25') }))
       Note = 'The defaults lift the shadows well above SDR; these values bring them back down and match paper white to your display. The HDR slider is exactly what the game outputs. Chromatic aberration and film grain can only be turned off with an Engine.ini file. A preliminary guide from the first hour.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Halo Infinite'
       # HDR slider vs peak: 0 = 400, 10 = 540, 20 = 670, 30 = 800, 40 = 930, 45 = 1000, 50 = 1070, 51 = 1200,
       # 52 = 1360, 53 = 1540, 54 = 1710, 55 = 1890, 56 = 2080, 57 = 2260, 58 = 2430, 59 = 2610, 60 = 2800 nits.
       Settings = @(
           @('HDR', { param($a) if (-not $a.Peak) { return '45 (1000 nits)' }; Get-HdrTableValue $a.Peak @(0,'0 (400 nits)', 460,'5 (460 nits)', 540,'10 (540 nits)', 600,'15 (600 nits)', 670,'20 (670 nits)', 730,'25 (730 nits)', 800,'30 (800 nits)', 870,'35 (870 nits)', 930,'40 (930 nits)', 1000,'45 (1000 nits)', 1070,'50 (1070 nits)', 1200,'51 (1200 nits)', 1360,'52 (1360 nits)', 1540,'53 (1540 nits)', 1710,'54 (1710 nits)', 1890,'55 (1890 nits)', 2080,'56 (2080 nits)', 2260,'57 (2260 nits)', 2430,'58 (2430 nits)', 2610,'59 (2610 nits)', 2800,'60 (2800 nits)') }),
           @('Brightness', '0 (the default)'),
           @('Chromatic aberration and bloom', 'Off'))
       Note = 'Above 50 each step of the HDR slider adds a lot. Brightness moves the shadows more than the mid-tones, so change it only a little if the game looks too bright or too dim.'
       Source = 'HDR Game Analysis' }
    @{ Match = "Hellblade (2|II)"
       Settings = @(
           @('Peak brightness', 'Fixed by the game on PC (about 1000 nits)'),
           @('HDR gamma', '50 (the default)'))
       Note = 'HDR gamma doesn''t act like gamma: raising it lifts shadows, lowers peak and fades colors, so leave it alone and play in a dark room. The game is graded dark on purpose. The Unreal Engine 5 RenoDX mod (Extended version) about doubles highlight brightness on bright displays without changing the look.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^HELLDIVERS.?2'
       Settings = @(
           @('Peak brightness', 'Automatic, from Windows HDR Calibration'),
           @('Brightness', { param($a) if ($a.Peak -and $a.Peak -le 1000) { 'The middle, or one click lower' } else { 'The middle (the default)' } }))
       Note = 'Raising brightness lifts the shadows too much. The calibration screen doesn''t do anything: the left side is always black. On PC the RenoDX HDR mod looks much better and separates peak brightness from game brightness.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^High on Life 2'
       Settings = @(
           @('Max luminance', 'No effect: the game stays at about 1000 nits'),
           @('Mid luminance', 'Default'))
       Note = 'The in-game HDR switch doesn''t work: the game follows Windows HDR, which HDR Valet turns on. Raising mid luminance lifts everything but the peak. On PC, the Unreal Engine RenoDX mod (Extended version) gives adjustable HDR with the artists'' colors.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Horizon Forbidden West'
       Settings = @(
           @('Max luminance', { param($a) if (-not $a.Peak) { return 'Your peak (up to 1500)' }; "$([Math]::Min(1500, $a.Peak))" }),
           @('Highlights', '10'),
           @('Brightness (paper white)', { param($a) if (-not $a.Peak) { return '180' }; Get-HdrTableValue $a.Peak @(0,'160 or lower', 900,'180', 1500,'276') }),
           @('HDR shadow boost', 'One step below the default'),
           @('Vignette and bloom', 'Off'))
       Note = 'A bright game: the default 203 nits paper white is a bit much for 1000-nit displays. Raising brightness slightly fades the colors; to go brighter (or past the 1500-nit cap) the HDR Fix Adapt ReShade shader is an option.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Indiana Jones'
       Settings = @(
           @('Max luminance', { param($a) if (-not $a.Peak) { return 'About 1.15x your peak' }; "$([int]([Math]::Round($a.Peak * 1.15 / 10) * 10))" }),
           @('Brightness', '10 (the default, about 203 nits paper white)'))
       Note = 'Most light sources come out 10-20% below max luminance, so set it 15% higher and lower it only if bright highlights lose detail. Raising brightness lifts the blacks and shadows. The RenoDX HDR mod fixes the washed-out shadows; with it, brightness 20 gives about 343 nits on a 2000-nit display.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Kingdom Come:? Deliverance (2|II)'
       Settings = @(, @('Peak brightness', 'Automatic, from Windows HDR Calibration (no HDR settings in the game)'))
       Note = 'The sky, clouds and sunlit white surfaces come out far too bright and lose detail, and paper white is fixed at about 203 nits. The RenoDX HDR mod fixes both and adds peak, paper white and black level settings.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^The Last of Us Part (2|II)'
       Settings = @(
           @('Contrast', 'Default'),
           @('Brightness', { param($a) if ($a.Peak -and $a.Peak -ge 1500) { '2 or 3 (3 is about 343 nits paper white)' } else { 'Default (about 203 nits paper white)' } }))
       Note = 'There is no peak setting: the sky reaches 1500-4000 nits and sun reflections up to 10,000, so very bright reflections lose detail. Lowering contrast dims the shadows too much. DLSS keeps fine highlights (like snowflakes) better.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^LEGO.? Batman'
       Settings = @(, @('Peak luminance', { param($a) if (-not $a.Peak) { return 'A little above your peak (up to 2000)' }; "$([int][Math]::Min(2000, [Math]::Round((Get-HdrTableValue $a.Peak @(0,1030, 1000,1030, 2000,2220) -Interpolate) / 10) * 10))" }))
       Note = 'The game outputs a little less than the slider (1000 gives 970, 2000 gives 1800). It uses Unreal Engine 5''s standard HDR, so colors are more saturated and shadows darker than the artists'' SDR look; there are no other HDR settings.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Lords of the Fallen'
       Settings = @(, @('Max luminance', { param($a) if (-not $a.Peak) { return 'Your peak (up to 2000)' }; "$([Math]::Min(2000, $a.Peak))" }))
       Note = 'Black levels are fine on PC, but small highlights shoot far past max luminance (up to 10,000 nits). The RenoDX HDR mod fixes the HDR fully; set its peak and paper white for your display (saturation 60 adds some color).'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Lost Soul Aside'
       Settings = @(, @('Max luminance', { param($a) if (-not $a.Peak) { return 'Your peak (up to 1000)' }; "$([Math]::Min(1000, $a.Peak))" }))
       Note = 'HDR stops at 1000 nits and the game looks dim (about 100-200 nits average in daylight), with a constant thin fog. On PC, the HDR Fix Adapt ReShade shader can raise peak and paper white; the Unreal Engine 4 RenoDX mod is another option.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Mafia:? The Old Country'
       Settings = @(
           @('Peak brightness', '{peak}'),
           @('Brightness (paper white)', 'To taste'),
           @('Black point', '0'))
       Note = 'The in-game sliders are accurate, but the game''s tone mapping lifts the shadows and looks washed out. On PC, the Unreal Engine RenoDX mod looks far better; Lilliums Black Floor Fix removes the slight black raise that remains.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Marathon'
       Settings = @(
           @('Max luminance', '{peak} (your peak on a 10% window)'),
           @('Midpoint', '50 (the default)'))
       Note = 'Max luminance also sets paper white, so if the game looks too bright overall, lower it. Most lights stay well below max luminance. Midpoint is really a shadow slider: raising it lifts the shadows. PC looked a little brighter than PS5 (the reviewer used 1600 on a 2000-nit TV).'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Microsoft Flight Simulator 2024'
       Settings = @(, @('Peak brightness', 'Automatic, from Windows HDR Calibration (no HDR settings in the game)'))
       Note = 'Paper white and UI are fixed at 300 nits, blacks are raised (nights look grey) and bloom washes out daylight. The game checks for HDR only as it starts: if it comes up in SDR, restart it. HDR Game Analysis made a RenoDX mod (on Nexus Mods) that fixes all of this.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Monster Hunter Wilds'
       # Measured peak per Max Brightness value (with Highlight Brightness 20): 10 = 500, 15 = 600,
       # 25 = 700, 50 = 800, 100 = 885 nits. Pick the highest that the display can show.
       Settings = @(
           @('Max brightness', { param($a) if (-not $a.Peak) { return '100' }
                                 if ($a.Peak -lt 500) { return '10 or a little lower' }
                                 "$(Get-HdrTableValue $a.Peak @(500,10, 600,15, 700,25, 800,50, 885,100))" }),
           @('Highlight brightness', '20'),
           @('Overall brightness', { param($a) if ($a.Peak -and $a.Peak -lt 800) { '9 (or 8)' } else { '10 (the default)' } }),
           @('Shadow brightness', '8'),
           @('UI brightness', '10 (150 nits) or 11 (200 nits)'))
       Note = "Don't use the game's peak brightness setup screen: it shows much more than the game outputs. Wilds' HDR stops at about 885 nits. On PC, the RenoDX HDR mod is recommended. Measured in the demo."
       Source = 'HDR Game Analysis' }
    @{ Match = '^NBA 2K27'
       Settings = @(
           @('Peak brightness', 'Automatic, from Windows HDR Calibration'),
           @('Brightness', { param($a) if ($a.Peak -and $a.Peak -ge 1800) { 'Two clicks above the default (about 300-350 nits paper white)' } else { 'The default (about 200-225 nits paper white)' } }))
       Note = 'The game outputs your calibrated peak. Raising brightness too far pushes bright details into the peak, where they lose detail.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^NINJA GAIDEN 4'
       Settings = @(
           @('Max brightness', { param($a) if (-not $a.Peak) { return 'Your peak (up to 1000)' }; "$([Math]::Min(1000, $a.Peak))" }),
           @('Brightness', 'About 203 nits paper white; no higher'))
       Note = 'HDR stops at 1000 nits, cutscenes only reach about 203 nits, and blacks are slightly raised (0.02-0.05 nits) on purpose. There''s no RenoDX mod; the HDR Fix Adapt and Lilliums Black Floor Fix ReShade shaders can raise the peak and lower the blacks.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Nioh 3'
       Settings = @(
           @('Max luminance', '1000 (the most; the game outputs about 860)'),
           @('Volumetric fog', 'Off'),
           @('Chromatic aberration, depth of field', 'Off'),
           @('Saturation', '3'))
       Note = 'Blacks are heavily raised, partly by a constant thin fog; turning off volumetric fog helps the shadows a lot. Lowering brightness (for example 10 to 5) or raising contrast darkens the blacks but dims the game. Lilliums Black Floor Fix (ReShade) helps more. Measured in the demo.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Onimusha:? Way of the Sword'
       # Maximum Brightness vs real peak: 10 = 300, 20 = 360, 30 = 430, 40 = 490, 50 = 530 (default), 60 = 570,
       # 70 = 600, 80 = 630, 90 = 660, 100 = 680 nits.
       Settings = @(
           @('Maximum brightness', { param($a) if (-not $a.Peak) { return '100 (680 nits)' }; Get-HdrTableValue $a.Peak @(0,'10 (300 nits)', 360,'20 (360 nits)', 430,'30 (430 nits)', 490,'40 (490 nits)', 530,'50 (530 nits)', 570,'60 (570 nits)', 600,'70 (600 nits)', 630,'80 (630 nits)', 660,'90 (660 nits)', 680,'100 (680 nits, the most)') }),
           @('Overall brightness', '5 (the default, about 200 nits paper white)'),
           @('Saturation', '25'),
           @('UI brightness', 'Default'))
       Note = 'The setup screen doesn''t match the game: the game peaks at only about 680 nits. HDR is much more saturated than SDR, hence the lower saturation. A RenoDX mod (work in progress, made for the demo) also works in the full game and reaches much higher peaks.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^The Outer Worlds 2'
       Settings = @(, @('With the RenoDX mod', 'Peak brightness {peak}; game brightness 203 for 1000 nits, about 343 for 2000'))
       Note = 'The native RenoDX HDR mod replaces the game''s HDR entirely and gets black levels, paper white, peak and tone mapping right.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Path of Exile 2'
       Settings = @(
           @('Renderer', 'Vulkan (DirectX 12 is 8-bit HDR; DirectX 11 has none)'),
           @('Brightness', { param($a) if (-not $a.Peak) { return '0 to +2' }; Get-HdrTableValue $a.Peak @(0,'0', 800,'+1', 1200,'+2', 1500,'+3') }))
       Note = 'The one brightness slider raises shadows, mid-tones and highlights together (big bright objects: 0 = 500-600, +1 = 800-1000, +2 = 1000-1300, +3 = 1500-2000 nits). Above +3 the shadows get too bright. On PC the RenoDX HDR mod is recommended.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Phantom Blade Zero'
       # Peak slider vs real peak: 1000 = 970, 2000 = 1780, 2800 (the most) = 2360 nits. Mid brightness is
       # middle grey in nits (26 = 203 paper white at peak 1000); paper white also rises with the peak slider.
       Settings = @(
           @('HDR peak brightness', { param($a) if (-not $a.Peak) { return 'A little above your peak' }; if ($a.Peak -le 970) { return "$([int]([Math]::Round($a.Peak * 1.03 / 10) * 10))" }; if ($a.Peak -ge 2360) { return '2800 (the most)' }; "$([int]([Math]::Round((Get-HdrTableValue $a.Peak @(970,1000, 1780,2000, 2360,2800) -Interpolate) / 10) * 10))" }),
           @('HDR mid brightness', { param($a) if (-not $a.Peak) { return '26' }; Get-HdrTableValue $a.Peak @(0,'22', 800,'26', 1500,'30', 1800,'30 to 35') }),
           @('HDR UI brightness', '{paper}'))
       Note = 'Mid brightness is middle grey, not paper white: the default 30 is about 234 nits paper white, and it rises further as you raise the peak. Fog already lifts the shadows, so don''t go above 35. On PC, the Unreal Engine RenoDX mod (Extended version) keeps the artists'' SDR colors and reaches your real peak.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^PRAGMATA'
       # Max Brightness clicks vs real peak: 5 = 325, 6 = 400, 7 = 545*, 8 = 700, 9 = 795*, 10 = 865, 11 = 900,
       # 12+ = 940 nits. *Only after moving Min Brightness right and back; otherwise 400 / 700.
       Settings = @(
           @('Max brightness', { param($a) if (-not $a.Peak) { return '12 clicks (940 nits, the most)' }; if ($a.Peak -lt 325) { return '5 clicks or a little lower' }; Get-HdrTableValue $a.Peak @(325,'5 clicks (325 nits)', 400,'6 clicks (400 nits)', 545,'7 clicks (545 nits, see the note)', 700,'8 clicks (700 nits)', 795,'9 clicks (795 nits, see the note)', 865,'10 clicks (865 nits)', 900,'11 clicks (900 nits)', 940,'12 clicks (940 nits, the most)') }),
           @('Min brightness', 'All the way left'),
           @('Brightness', '-5 from the middle (about 203 nits paper white)'))
       Note = 'Ignore the setup screens: they show very different brightness from the game. HDR stops at 940 nits. 7 and 9 clicks only give 545 and 795 nits if you move min brightness right and back again; otherwise they give 400 and 700. If -5 is too dim, use the middle (about 230 nits). On PC, use the RenoDX HDR mod.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Ratchet (&|and) Clank:? Rift Apart'
       # PC peak slider vs real peak: 480 = 400, 600 = 500, 720 = 600, 840 = 700, 970 = 800, 1225 = 1000,
       # 1500 = 1200 nits (the cap).
       Settings = @(
           @('Peak brightness', { param($a) if (-not $a.Peak) { return '1225 (1000 nits)' }; if ($a.Peak -ge 1200) { return '1500 (the game stops at 1200 nits)' }; if ($a.Peak -le 400) { return "$([int]([Math]::Round($a.Peak * 1.2 / 10) * 10))" }; "$([int]([Math]::Round((Get-HdrTableValue $a.Peak @(400,480, 500,600, 600,720, 700,840, 800,970, 1000,1225, 1200,1500) -Interpolate) / 5) * 5))" }),
           @('Brightness and contrast', 'Defaults'),
           @('Paper white (UI only)', '200'))
       Note = 'The game outputs about 20% less than the peak slider and stops at 1200 nits. Mid-tones rise with the peak on their own, so leave brightness and contrast alone. The "paper white" slider only sets the UI. HDR Game Analysis''s RenoDX mod removes the cap (up to 4000 nits) and adds real paper white control.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Red Dead Redemption 2'
       Settings = @(
           @('HDR', 'Game (not Cinematic)'),
           @('Peak brightness', '{peak}'),
           @('Paper white', '200 (up to 300 in a bright room)'))
       Note = 'Blacks are raised and raising paper white lifts them further and squashes the brighter lights, so stay near 200. The default 100 is far too dim. On PC, the RenoDX HDR mod (Story Mode only) gives darker shadows, better color and room for a higher paper white.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Red Dead Redemption$|^Red Dead Redemption( 1|:? Undead| and Undead)'
       Settings = @(, @('Brightness', { param($a) if (-not $a.Peak -or $a.Peak -ge 1000) { return '9 clicks (about 800 nits peak)' }; "$([int][Math]::Max(1, [Math]::Round($a.Peak * 0.8 / 100) + 1)) clicks (about $([int]([Math]::Round($a.Peak * 0.8 / 10) * 10)) nits peak)" }))
       Note = 'The one brightness slider raises everything: each click adds about 100 nits of peak (11 = 1000, 17 = 2000). Large bright areas are overexposed and shadows lifted, so stay at or below about 800 nits. On PC, RenoDX with Lilliums Black Floor Fix fixes the shadows and lets you use your full peak.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Resident Evil Requiem'
       Settings = @(
           @('Max brightness', { param($a) if (-not $a.Peak) { return 'All the way right (940 nits)' }; Get-HdrTableValue $a.Peak @(0,'Middle (700 nits) or a little lower', 800,'2 clicks right of the middle (800 nits)', 940,'All the way right (940 nits, the most)') }),
           @('Black level', 'All the way left'),
           @('Brightness', 'The middle'),
           @('Depth of field, motion blur, chromatic aberration', 'Off'))
       Note = 'Ignore the setup screen: the game outputs much less than it shows. HDR stops at 940 nits and many lights are dimmer on purpose. Blacks are raised very slightly all the time. From the start of the game; a RenoDX mod was expected.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Resident Evil Village'
       # Max luminance slider: -8 = 500, -4 = 800, 0 = 1000, +2 = 1200, +4 = 1600, +6 = 2000 nits.
       Settings = @(
           @('Max luminance', { param($a) if (-not $a.Peak) { return '0 (1000 nits)' }; if ($a.Peak -lt 500) { return '-8 (500 nits) or lower' }; Get-HdrTableValue $a.Peak @(500,'-8 (500 nits)', 800,'-4 (800 nits)', 1000,'0 (1000 nits)', 1200,'+2 (1200 nits)', 1600,'+4 (1600 nits)', 2000,'+6 (2000 nits)') }),
           @('Brightness (paper white)', { param($a) if (-not $a.Peak) { return '0 (203 nits)' }; Get-HdrTableValue $a.Peak @(0,'0 (203 nits)', 1500,'4 (265 nits)', 2000,'6 (345 nits)') }))
       Note = 'Brightness is a real paper white slider; raising it lifts the shadows a little, so keep 0 if you like the game dark. Measured on PS5 (HDR misbehaved on the reviewer''s PC); on PC the RenoDX HDR mod is recommended.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^(Resonance: )?A Plague Tale:? (Resonance|Legacy)|^Resonance: A Plague Tale'
       # Brightness slider vs paper white: -6 = 130, -5 = 150, -4 = 170, -3 = 200, -2 = 230, -1 = 280, 0 (default) = 330 nits.
       Settings = @(
           @('Peak brightness', 'Automatic, from Windows HDR Calibration'),
           @('Brightness', { param($a) if (-not $a.Peak) { return '-3 (about 200 nits paper white)' }; Get-HdrTableValue $a.Peak @(0,'-6', 500,'-5 (or -4)', 800,'-3', 1300,'-2 (or -1)', 1800,'-1 (or 0)') }))
       Note = 'The default brightness (0) is about 330 nits paper white, too bright for most displays. Lowering it tames the too-bright mid-tones without fixing them. A RenoDX HDR mod (still a draft) already looks better.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Returnal'
       Settings = @(
           @('Peak brightness', 'Automatic, from Windows HDR Calibration (up to 1500 on PC)'),
           @('Brightness and contrast', 'Defaults'))
       Note = 'Paper white is about 203 nits and the game is dark on purpose, so particles pop against true black. Raising brightness lifts the blacks. Above 1500 nits, the HDR Fix Adapt ReShade shader can raise the peak (and paper white with it).'
       Source = 'HDR Game Analysis' }
    @{ Match = '^S\.?T\.?A\.?L\.?K\.?E\.?R\.? 2'
       Settings = @(
           @('HDR white point', { param($a) if (-not $a.Peak) { return 'Your peak (up to 1000)' }; "$([Math]::Min(1000, $a.Peak))" }),
           @('HDR black point', '-1'),
           @('Saturation', '40%'),
           @('HDR brightness', 'Default (raise it in a bright room)'))
       Note = 'For update 2.0. The game uses Unreal Engine''s standard HDR, which is more saturated with darker shadows than intended; these settings bring it closer. The SDR brightness slider also raises the peak above 1000 nits, but lifts everything else. On PC, the Unreal Engine RenoDX mod (Extended version) is recommended.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^SILENT HILL 2'
       Settings = @(
           @('HDR max luminance', '{peak} (your peak on a 10% window)'),
           @('Other HDR settings', 'Defaults'))
       Note = 'Blacks are always raised a little, on purpose, and the sliders can''t remove it. On PC, the full RenoDX HDR mod fixes the blacks, tone maps better and adds paper white control.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^SILENT HILL f'
       Settings = @()
       Note = 'The game''s HDR skips the artists'' color grading and lifts the shadows. On PC, use the RenoDX HDR mod (Nexus Mods): more color and contrast, darker shadows, and a paper white setting.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^SILENT HILL:? Townfall'
       Settings = @(
           @('Peak brightness', 'Fixed at 1000 nits'),
           @('Gamma', 'Default'))
       Note = 'The game uses Unreal Engine 5''s default HDR with no settings. The Unreal Engine RenoDX mod (Extended version) adds peak and paper white sliders and keeps the artists'' colors.'
       Source = 'HDR Game Analysis' }
    @{ Match = "^(Marvel'?s )?Spider-Man 2"
       Settings = @(
           @('Peak brightness', { param($a) if (-not $a.Peak) { return 'Your peak (up to 1500)' }; "$([Math]::Min(1500, $a.Peak))" }),
           @('Brightness and contrast', 'Defaults'),
           @('HDR paper white (UI only)', 'Default (203)'))
       Note = 'An update broke the PC gamma: blacks are raised and the game stops at about 1000 nits. Night scenes also have raised blacks. Mid-tones rise with the peak on their own. HDR Game Analysis''s RenoDX mod fixes all of this and raises the cap to 4000 nits.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Star Wars:? Galactic Racer'
       Settings = @(
           @('Peak brightness', 'Fixed at 1000 nits'),
           @('Brightness', '17% (the default)'))
       Note = 'The setup screen doesn''t match the game, and letterboxed cutscenes reach about 3000 nits. The game has anti-cheat, so ReShade and RenoDX risk a ban online.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Star Wars:? Zero Company'
       # Peak slider vs real peak (brightness 25): 800 = 790, 1000 = 960, 1200 = 1140, 1500 = 1380, 2000 = 1760 nits.
       # Brightness is middle grey in nits: x8 = paper white (25 = 200 nits). UI: 90 = 203, 100 = 226, 140 = 316 nits.
       Settings = @(
           @('Peak brightness', { param($a) if (-not $a.Peak) { return 'A little above your peak' }; if ($a.Peak -le 790) { return "$($a.Peak)" }; if ($a.Peak -ge 1760) { return "$([int]([Math]::Round($a.Peak * 2000 / 1760 / 10) * 10))" }; "$([int]([Math]::Round((Get-HdrTableValue $a.Peak @(790,800, 960,1000, 1140,1200, 1380,1500, 1760,2000) -Interpolate) / 10) * 10))" }),
           @('Brightness', { param($a) if (-not $a.Peak) { return '25 (about 200 nits paper white)' }; Get-HdrTableValue $a.Peak @(0,'10 to 20', 800,'25', 1300,'30 to 35', 1800,'35 to 40') }),
           @('Shadow', '-7'),
           @('UI brightness', { param($a) if (-not $a.Peak) { return '90' }; Get-HdrTableValue $a.Peak @(0,'55', 800,'90', 1300,'115', 1800,'135') }))
       Note = 'The game outputs less than the peak slider on bright displays, hence the higher value. Brightness is middle grey: 8x it is the paper white (25 is about 200 nits). A shadow of -7 gets closer to the darker SDR shadows. On PC, the Unreal Engine RenoDX mod (Extended version) is recommended.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Where Winds? Meets?'
       # Contrast sets max luminance: 5 = 650, 6 = 1000, 7 = 1550, 8 = 2400 nits.
       Settings = @(
           @('Contrast (sets max luminance)', { param($a) if (-not $a.Peak) { return '6 (1000 nits)' }; Get-HdrTableValue $a.Peak @(0,'5 (650 nits)', 1000,'6 (1000 nits)', 1550,'7 (1550 nits)', 2400,'8 (2400 nits)') }),
           @('Brightness', '-4 for true blacks, or less if that''s too dark'))
       Note = 'The default brightness (0) raises the blacks a lot; -4 fixes them but makes an already dim game darker, so find your balance. On PC, the HDR Fix Adapt and Lilliums Black Floor Fix ReShade shaders can brighten it while keeping the blacks.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Windrose'
       Settings = @(, @('In-game HDR', 'Off when using the RenoDX mod'))
       Note = 'The game''s HDR is Unreal Engine''s standard one: fixed at 1000 nits and without the artists'' colors. Use the RenoDX mod: ReShade with full add-on support plus the renodx-ue-extended.addon64 file (from the RenoDX Discord) next to the game''s exe.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^The Witcher 3'
       Settings = @(
           @('Max monitor brightness', { param($a) if ($a.Peak -and $a.Peak -gt 1000) { '800' } else { '600' } }),
           @('Paper white', { param($a) if ($a.Peak -and $a.Peak -gt 1000) { '130' } else { '100' } }),
           @('Bloom and chromatic aberration', 'Off'),
           @('Saturation', '0.2 (the default)'))
       Note = 'Many mid-tones (flowers, hay, walls) shine almost at peak and bright highlights clip with no detail, so low peak and paper white values look most natural even on bright displays. Bloom off also stops it lifting the shadows. On PC, a RenoDX HDR mod is in progress.'
       Source = 'HDR Game Analysis' }
    @{ Match = '^Wuchang:? Fallen Feathers'
       Settings = @(
           @('Max luminance', { param($a) if (-not $a.Peak) { return 'Your peak (up to 2000)' }; "$([Math]::Min(2000, $a.Peak))" }),
           @('Brightness', { param($a) if (-not $a.Peak) { return '3 (about 203 nits paper white)' }; Get-HdrTableValue $a.Peak @(0,'2 or 3', 800,'3 (about 203 nits paper white)', 1400,'4', 1700,'5', 2000,'6 (about 343 nits paper white)') }))
       Note = 'Brightness is a real paper white slider and max luminance is accurate. The game''s HDR skips the artists'' color grading and squashes the shadows on PC; the native RenoDX HDR mod fixes both.'
       Source = 'HDR Game Analysis' }
)
