<p align="center">
  <img src="brand/logo/tinop-mark-128.png" width="96" height="96" alt="Tinop">
</p>

<h1 align="center">Tinop</h1>

<p align="center"><strong>Reminds you to stand up and move.</strong><br>
A small, free app for Windows 10 and 11 that lives by the clock, stays quiet while you work, and gets you up for a minute or two before sitting starts to hurt.</p>

<p align="center"><a href="https://github.com/Opokuyaw/tinop/releases/latest"><strong>Download Tinop for Windows</strong></a></p>

<p align="center"><img src="docs/images/break-screen.png" alt="Tinop's break screen: a countdown ring, what to do, and a health tip" width="820"></p>

## What it does

- **Reminds you on a rhythm that suits you.** Pick a routine (Balanced, Pomodoro, Deep focus, Move often, Light touch) or set your own and save it.
- **Gives you fair warning.** A heads-up appears a minute before each break, so you can finish your sentence or snooze. In the last few minutes, a pause in your typing or a switch to another app starts it early, at a natural stopping point.
- **Makes the break count.** A calm full-screen break, on every monitor, tells you exactly what to do ("Do 10 calf raises"). Its timer pauses while you go back to work in another app, and one break after another works a different part of the body. Every few breaks, a longer rest.
- **Waits when you're busy.** Breaks and small notes hold while you're on a call, presenting or in a full-screen app, and come once you're free. With Windows' Do not disturb on, Tinop keeps quiet.
- **Plans around your calendar.** Paste your calendar's private link (Google, Outlook or iCloud) and breaks come before meetings, never during them.
- **Looks after your music.** Videos pause for the break while your music keeps playing (or pauses too, if you prefer). Focus music can start your playlist when your laptop starts, or each time you get back to work, and never restarts music you paused yourself.
- **Shows your week.** Left-click the icon for breaks done, time moving, your streak and a day-by-day chart, plus today's goal, time sitting, your longest stretch and one suggestion.
- **Helps with the small habits.** Count glasses of water, rest your eyes every 20 minutes, switch between sitting and standing at a standing desk, and get a nudge to wrap up after a long day. All optional.
- **Stays out of the way.** Ctrl+Alt+B for a break now and Ctrl+Alt+S to snooze, from any app (change them in Settings > Habits; if they type a letter on your keyboard, or another app already has them, Tinop adds Shift), and a less-motion option that follows Windows' animation setting.
- **Works for everyone.** The break screen works from the keyboard (S to snooze, K to skip, W for water), Settings and Your week do too, screen readers hear the notes and the heads-up, the dark look steps aside for Windows' high contrast, and text follows Windows' Text size setting.

<p align="center">
  <img src="docs/images/heads-up.png" alt="The heads-up before a break" width="380">
  &nbsp;
  <img src="docs/images/your-week.png" alt="Your week: breaks done, time moving and a day-by-day chart" width="340">
</p>

## Install

1. Download **TinopSetup** from the [latest release](https://github.com/Opokuyaw/tinop/releases/latest) and run it. It installs just for you; no admin password.
2. Windows may say *"Windows protected your PC"*, because the setup file isn't code-signed yet. Click **More info**, then **Run anyway**.
3. Look for the gold Tinop icon by the clock (click the **^** arrow if it's hidden). Right-click it for options; left-click it for your week.

**Updating:** Tinop checks once a day whether a newer version is out and tells you; it never installs anything by itself. Run the new setup file over the old one and your settings and stats stay.
**Uninstalling:** Settings > Apps > Tinop > Uninstall. Your settings and stats stay in `%APPDATA%\Tinop` until you delete that folder.

<p align="center"><img src="docs/images/settings.png" alt="Tinop's Settings: schedule, breaks, habits, sounds and music" width="560"></p>

## Your privacy

Everything stays on your PC: your settings, your stats, your music choices and your calendar link. Tinop goes online only for the once-a-day update check, which asks GitHub for the latest release of this repository, and, if you add one, to read your calendar link every 15 minutes. Neither sends anything about you, and both can be turned off in Settings.

## For developers

Tinop is PowerShell 5.1 with WinForms and WPF, in one starting script and a `lib` folder of parts.

| | |
| --- | --- |
| `Tinop.ps1` | Starts Tinop and lists its parts, in load order. |
| `lib/` | The parts: timer and breaks, break screen, pop-ups, settings, tray, music, updates. |
| `Install Tinop.cmd` | Installs this folder as Tinop for your user (and updates it after a change). |
| `Build Setup.cmd` | Checks every file, runs the self-test, and builds `dist/TinopSetup-<version>.exe` with [Inno Setup](https://jrsoftware.org/isinfo.php). |
| `brand/` | The brand identity: logo files, colours, type, voice, illustration, social, web, store and print files, and the brand guidelines PDF. |

Run the self-test any time:

```powershell
powershell -ExecutionPolicy Bypass -File Tinop.ps1 -SmokeTest
```

It ends with `SMOKE OK`. New releases: raise `$TinopVersion` in `Tinop.ps1`, build, and publish a GitHub release tagged `v<version>` with the setup file attached.

## Licence and credits

Tinop is free and open source under the [MIT License](LICENSE): use it, change it and share it, keeping the copyright notice.

Tinop's typeface is [Poppins](https://github.com/itfoundry/Poppins) by the Poppins Project Authors, under its own licence, the SIL Open Font License 1.1 (see `fonts/OFL.txt`). Health tips are general wellbeing advice, not medical advice.
