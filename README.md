# CoreWatt (formerly My Battery)

A free menu bar app for macOS that shows how your MacBook's battery is really doing: how long it lasts in real use, how it ages, what drains it, and how much Low Power Mode saves you. It also works on Mac mini, iMac, Mac Studio and Mac Pro, with different features: power draw, electricity use and cost, CPU, GPU, memory, temperatures and fan.

> **My Battery is now CoreWatt.** Since version 3.8 the app has a new name and icon. Existing installs update on their own and keep all settings, history and the Pro license.

<p align="center"><img src="docs/screenshot-overview.png" alt="CoreWatt overview" width="360"></p>

## Screenshots

<p align="center">
  <img src="docs/screenshot-history.png" alt="Battery level, power and daily usage history" width="260">
  &nbsp;
  <img src="docs/screenshot-apps.png" alt="Energy used by each app" width="260">
  &nbsp;
  <img src="docs/screenshot-stats.png" alt="Runtime report and Low Power savings" width="260">
</p>

## Why CoreWatt?

Most battery apps show the numbers macOS already knows: percent, cycles and health. CoreWatt tells you what those numbers **mean in your real use**, and how they change over time.

- **Real-use runtime, like a car's fuel consumption.** It measures how long a full charge actually lasts in your daily use, with sleep left out. A monthly history shows how that runtime shrinks as the battery ages.
- **It shows what Low Power Mode is worth.** It compares your drain with and without Low Power Mode and shows the extra hours you gained: today, this month and this year.
- **More than macOS shows.**
  - Discharge cycles counted from your real use.
  - Average power in watts per day, week and month.
  - Personal records, such as your longest time on battery.
- **One-click Low Power Mode, or automatic.** Switch it from the menu bar or a keyboard shortcut, or let it turn on below a level you choose. It needs your administrator password only once.
- **It looks ahead.** It forecasts when you'll reach the rated 1000 cycles and when health will drop to 80%, which is when Apple recommends a replacement.
- **It helps you keep the battery healthy.**
  - A 0–100 charging-habits score with concrete tips.
  - Alerts for heat and for drain during sleep (a sign that something keeps your Mac awake).
  - A monthly calibration reminder.
- **It shows which apps drain the battery,** in watts, without needing root.
- **Free.** No subscription, no ads, no account and no tracking. All data stays on your Mac. The optional Pro features are a one-time purchase.
- **Four designs.** Classic glass, Graphite (dark gray with one teal accent), White (warm paper white) and Black (an instrument look with amber values and a tick-mark ring). Pick one at the first launch or any time in Settings.
- **Native, small and fast.** A ~2.5 MB universal app for Apple Silicon and Intel, written in Swift and SwiftUI, in 14 languages, with light and dark mode.
- **Your data is yours.** Export everything to CSV, or get a monthly PDF report.

## Features

- **Small or large window**: a small window under the menu bar icon, or a normal app window you can resize or use full screen.
- **Simple or detailed view**: only the basics, or everything.
- **Quick tour** on the first launch, in your language: what is what in about a minute. Skip it any time, or start it again in About.
- **Why isn't it charging?** The reason in plain words: your limit, heat, a weak charger, a full battery or macOS holding the charge.
- **Battery at a glance**: a large ring with the charge level and time remaining. It is green normally, yellow in Low Power Mode and red below 20%.
- **Battery details**: health %, condition, cycle count (e.g. "60 of 1000"), capacities in mAh, voltage, current, power in watts, temperature (°C/°F), power adapter and serial number.
- **On battery since unplugging**: time and start % → now, for the current battery session. It survives restarts and ends only when you plug in. Click it for details: level chart, average W, runtime at this pace, top apps, and your last sessions.
- **Daily tracking**: time on battery (awake and asleep), time charging and plugged in, % drained and charged, charges and discharge cycles.
- **Runtime report**: how long a full charge lasts in *your* real use (awake time only), the average drain in %/h, and a month-by-month history that shows how runtime shrinks as the battery ages.
- **Average power**: W and Wh used on battery, for today and the last 7 and 30 days.
- **Low Power Mode**:
  - switch it on or off from the menu bar, separately for battery and power adapter
  - optionally have it turn on automatically below a chosen level
  - see how much extra battery time it gained you
- **Forecasts**: when you'll reach the rated cycle count, and when health will drop to 80%.
- **Charging habits score (0–100)** with tips, and personal **records**.
- **Apps**: which apps use the most energy on battery.
- **History**: charge and power charts (24 h / 7 days), daily usage (7/30/365 days), sessions and a sleep log.
- **Notifications**:
  - charge level alerts at 100% / 80% / 40% / 20% / 10%
  - high temperature and drain during sleep
  - a weekly summary and a monthly calibration reminder
- **Export**: CSV files and a monthly PDF report (optionally saved automatically).
- **Extras**: a floating mini window, global shortcuts (⌃⌥B open, ⌃⌥L Low Power) and launch at login.
- **Languages**: 14 (English, Srpski, Hrvatski, Deutsch, Français, Español, Italiano, Português, Русский, 中文, 日本語, 한국어, Türkçe, Polski) and light/dark mode.

## CoreWatt Pro

CoreWatt includes **CoreWatt Pro** features. You can try them free for 15 days, and then unlock them with a license key (10 €, one-time, no subscription).

- **Charge limit.** Keep the battery at a level you choose, such as 80%, to slow down battery aging. It needs a Mac with Apple Silicon.
- **Smart charging to 100%.** CoreWatt learns when you usually unplug and fills the battery shortly before that. The rest of the time it stays at your limit. Off until you turn it on.
- **Weak charger alert.** A notification when the charger can't keep up with your Mac.
- **Heat protection, top up and discharge.** Pause charging when the battery is warm, charge to 100% once for a trip, or run down to the limit while plugged in.
- **Calibration, schedule, MagSafe light and power flow.** Calibrate the battery on demand or every month, charge to 100% on a chosen day and time, show the charge state on the MagSafe light, and see how power flows between the charger, the Mac and the battery.
- **Car look and electricity cost.** Switch the app to a car-dashboard look, and see how much energy your Mac draws from the charger, what it costs, the CO₂ for your country and how much the charge limit saves.
- **Quick control.** Change the limit right from the menu bar (80 / 90 / 100%), or from Shortcuts with the "Open URL" action (`corewatt://` works the same as `mybattery://`):
  - `mybattery://limit?value=80`: set the limit (50 to 95; `100` turns it off)
  - `mybattery://topup`: charge to 100% once
  - `mybattery://discharge`: run from the battery down to the limit
  - `mybattery://calibrate`: start a calibration

- **Keep awake.** Keep the Mac awake for a time, until charging is done, while an app runs or while downloading, by hand or automatically. If you like, the mouse moves a little now and then, so chat apps don't show you as away.
- **Progress of the current charge cycle.** See how far the current cycle has come and about how many percent are left until the count goes up.
- **Statistics on desktop Macs.** Click CPU, GPU, memory, a temperature or the fan to see the last 24 hours and which apps were behind any moment.
- **Month comparison and SSD health.** This month vs last month (battery time, drain, electricity and cost), the health of the internal SSD, and the battery temperature in the menu bar.
- **Battery wear, measured by CoreWatt (Beta).** CoreWatt estimates capacity and wear itself from the current flowing in and out, with internal resistance, a wear forecast, a daily stress score, drain during sleep and a charger check.
- **Draining faster than usual.** CoreWatt learns your usual drain and tells you when the battery drains clearly faster, and which apps are behind it.
- **What's heating the Mac.** When the Mac is hot or working hard, CoreWatt explains the likely cause in plain words (Spotlight, Photos, iCloud Drive, a backup, an update, a browser tab or an app), with a tip.
- **Devices.** Battery levels of your Bluetooth mouse, keyboard, trackpad and AirPods (left, right and case), with an alert at 10%.
- **Backup and restore.** Keep all history and settings in iCloud Drive or on a USB drive, and restore them after a factory reset.
- **On Mac mini, iMac and Mac Studio:** see the Pro list under Requirements.

The 15-day trial can be used once per Mac. Everything else in CoreWatt stays free, forever, also after the trial ends.

**How to buy:** click **Buy Pro** in **Settings › CoreWatt Pro**. You pay once through Polar (polar.sh) and get your license key right after the payment. Paste it into the app and Pro is unlocked.

One key works on one Mac. To move it to another Mac, click **Remove key** on the old one first.

*One download includes both the free and the Pro features.*

## Follow CoreWatt

Website: [dejanvukovar.github.io](https://dejanvukovar.github.io/)

News and tips on Facebook: [CoreWatt on Facebook](https://www.facebook.com/profile.php?id=61596785024731)

## Requirements

- macOS 13 Ventura or later. The glass look needs macOS 26 or later.
- A Mac with Apple Silicon or Intel. The app is a universal binary.
- **Works on MacBook, Mac mini, iMac and Mac Studio, with different features.** MacBooks get everything about the battery. On Macs without a battery (Mac mini, iMac, Mac Studio, Mac Pro) the battery parts are hidden and the app shows what matters there: CPU, GPU, memory, temperatures and fan at the top, the Mac's power draw right now (also in the menu bar), a one-hour power chart, electricity used per day, month and year, the apps using the most power and system info. "No battery detected" is shown only the first time.
  - **Pro on Mac mini, iMac and Mac Studio:** awake, asleep and unused time, the electricity cost while the Mac is awake but unused, a sleep tip with the saving, this month vs last month, SSD health, heat and power alerts, a monthly electricity PDF, watts or CPU temperature in the menu bar, cost and CO₂, and Keep awake.

## Install

1. Download `MyBattery-x.y.dmg` from [Releases](../../releases). Download the .dmg. The .sha256 is only for verifying the file.
2. Open it and drag **CoreWatt** into **Applications**.
3. Start CoreWatt from Applications. It runs in the menu bar and has no Dock icon.

### Opening an unsigned app

CoreWatt isn't signed with an Apple Developer ID, so the first time you open it macOS will say it can't verify the developer. On macOS 15 and later, right-click › Open no longer gets around this. Instead:

1. Try to open CoreWatt once and close the warning.
2. Open **System Settings › Privacy & Security**.
3. Scroll down to the message about "CoreWatt" and click **Open Anyway**.
4. Confirm with your password or Touch ID.

You only have to do this once.

## Updates

CoreWatt updates itself. It checks right after it is installed and then once a week the [latest release](../../releases/latest) on GitHub. If a newer version is there, it downloads the `.dmg` over HTTPS and checks it against the `.sha256` file published with the release. Only if the two match does it replace the app and restart. Your data is never touched.

You can turn automatic checking or installing off, or check manually, in **Settings › Updates**.

## Low Power helper (optional)

macOS only lets an administrator change Low Power Mode. The first time you use the Low Power button, the app asks for your administrator password once and installs a tiny helper:

- `/Library/LaunchDaemons/io.github.mybattery.helper.plist`
- `/Library/PrivilegedHelperTools/io.github.mybattery.helper.sh`

The helper can do exactly one thing: turn Low Power Mode on or off, for battery and/or power adapter, with `pmset`. It reads your choice from `/Library/Application Support/MyBattery/powermode`, accepts nothing else, and re-applies the choice after a restart.

To remove it, go to **Settings › Energy mode › Uninstall helper**. Your current Low Power settings stay as they are.

Everything else in the app works without the helper and without an administrator password.

## Privacy

All your data stays on your Mac, in `~/Library/Application Support/MyBattery/data.json`. To reset everything, delete that folder.

The app connects to GitHub (`api.github.com` and `github.com` release downloads) to check for and download updates. You can turn this off in **Settings › Updates**.

If you enter a license key (CoreWatt Pro), the app checks it with Polar (`api.polar.sh`), the shop that sells the keys: once when you activate it, then about once a day, and once more if you remove it. This check sends:
- the license key;
- your Mac's name and model, so you can recognise the Mac among your activations;
- an anonymous Mac ID (a one-way hash; the serial number never leaves your Mac) and the app version.

There are no analytics and no accounts, and nothing else is ever sent.

All paths in this README are standard macOS locations that are created on each user's own Mac. `~` means the current user's home folder.

## Contact

Dejan Njegić · dejan.njegic@hotmail.com

## License

Copyright (c) 2026 Dejan Njegić. All rights reserved. The app is free to download and use; the source code is not public.

---

## Srpski

**CoreWatt** (ranije My Battery) je besplatna aplikacija za meni traku na macOS-u. Pokazuje koliko baterija tvog MacBook-a stvarno traje, kako stari, šta je najviše troši i koliko štednja energije produžava rad. Radi i na Mac mini, iMac, Mac Studio i Mac Pro, sa drugačijim funkcijama: potrošnja i cena struje, procesor, grafika, memorija, temperature i ventilator.

Od verzije 3.8 My Battery se zove CoreWatt i ima novu ikonicu. Postojeće instalacije se same ažuriraju i zadržavaju sva podešavanja, istoriju i Pro licencu.

**Zašto CoreWatt?**

Većina aplikacija za bateriju pokazuje ono što macOS već zna: procente, cikluse i zdravlje. CoreWatt pokazuje šta ti brojevi znače u tvom stvarnom korišćenju i kako se menjaju vremenom:

- **Stvarno trajanje baterije, kao potrošnja auta na 100 km.** Meri se koliko puna baterija zaista traje dok radiš, bez spavanja, i kako to trajanje opada iz meseca u mesec kako baterija stari.
- **Koliko ti štednja energije stvarno donosi:** dodatni sati danas, ovog meseca i ove godine.
- **Više od onoga što macOS pokazuje:**
  - ciklusi pražnjenja iz stvarnog korišćenja
  - prosečna snaga u vatima po danu, nedelji i mesecu
  - lični rekordi
- **Štednja energije jednim klikom ili automatski,** uz administratorsku lozinku samo jednom.
- **Prognoze:** kada ćeš dostići 1000 ciklusa i kada će zdravlje pasti na 80% (tada Apple preporučuje zamenu).
- **Briga o bateriji:**
  - ocena navika punjenja (0–100) sa savetima
  - upozorenja na toplotu i na pražnjenje tokom spavanja
  - podsetnik za kalibraciju
- **Koje aplikacije najviše troše,** u vatima.
- **Besplatna:** bez pretplate, reklama, naloga i praćenja. Svi podaci ostaju na tvom Macu. Dodatne Pro funkcije se plaćaju jednom.
- **Mala i brza:** oko 2,5 MB, za Apple Silicon i Intel, na 14 jezika.
- **Izvoz podataka:** CSV i mesečni PDF izveštaj.

**Radi na MacBook-u, Mac mini, iMac i Mac Studio, sa različitim mogućnostima.** MacBook dobija sve o bateriji. Na Mac-ovima bez baterije (Mac mini, iMac, Mac Studio, Mac Pro) delovi o bateriji su sakriveni, a aplikacija prikazuje ono što je tu važno: procesor, grafiku, memoriju, temperature i ventilator na vrhu, trenutnu potrošnju struje celog Maca (i u meni traci), grafikon za poslednji sat, potrošenu struju po danu, mesecu i godini, aplikacije koje najviše troše i informacije o sistemu. Poruka da baterija nije pronađena pojavljuje se samo prvi put.

**Pro na Mac mini, iMac i Mac Studio:** vreme rada, spavanja i nekorišćenja, trošak struje dok je Mac budan a niko ga ne koristi, savet za spavanje sa uštedom, ovaj mesec prema prošlom, zdravlje SSD diska, upozorenja na toplotu i potrošnju, mesečni PDF o struji, vati ili temperatura procesora u meni traci, cena i CO₂, i Keep awake.

**Instalacija**

1. Preuzmi `.dmg` iz [Releases](../../releases), otvori ga i prevuci **CoreWatt** u **Applications**. Preuzmi .dmg; fajl .sha256 služi samo za proveru preuzetog fajla.
2. Pri prvom pokretanju macOS će upozoriti da aplikacija nije potpisana.
3. Idi u **System Settings › Privacy & Security** i klikni **Open Anyway** pored poruke o "CoreWatt". To se radi samo jednom.

**Štednja energije**

Za uključivanje štednje iz aplikacije macOS jednom traži administratorsku lozinku i instalira mali pomoćni program. Taj program može samo da uključi ili isključi štednju energije. Uklanja se u Podešavanja › Režim energije › Ukloni pomoćni program.

**Privatnost**

Svi podaci ostaju na tvom Macu. Aplikacija se povezuje sa GitHub-om radi provere i preuzimanja ažuriranja. Proveru ažuriranja možeš isključiti u Podešavanja › Ažuriranja. Ako uneseš Pro ključ, aplikacija ga proverava kod Polar-a (api.polar.sh), gde se ključevi kupuju: pri aktivaciji, zatim otprilike jednom dnevno i pri uklanjanju ključa. Tada šalje ključ, ime i model Maca, anonimni ID Maca i verziju aplikacije. Nema analitike ni naloga, i ništa drugo se ne šalje. Putanje navedene ovde su standardne macOS lokacije koje se prave na Macu svakog korisnika ("~" je korisnikov početni folder).

**Kontakt:** dejan.njegic@hotmail.com
