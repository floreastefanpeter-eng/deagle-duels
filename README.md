# Deagle Duels

Joc Roblox de dueluri 1v1, doar cu Deagle-ul. Codul stă aici ca fișiere
`.luau` și ajunge în Roblox Studio prin [Rojo](https://rojo.space).

Planul pe faze și regulile tehnice sunt în conversația proiectului; aici e
doar ce îți trebuie ca să pornești jocul.

## Prima dată (Windows / PowerShell)

Ai nevoie de Roblox Studio, Git, Rokit și pluginul Rojo din Studio.

```powershell
cd $HOME\Documents
git clone https://github.com/floreastefanpeter-eng/deagle-duels.git
cd deagle-duels
rokit install
wally install
```

`rokit install` instalează exact versiunile din `rokit.toml`: `rojo`,
`selene` (verifică codul), `stylua` (formatează codul) și `wally`
(pachete). `wally install` descarcă pachetele din `wally.toml` (acum doar
ProfileStore, pentru salvarea datelor) în folderul `ServerPackages`.

Ca salvarea să meargă și în Studio: **Home → Game Settings → Security →
Enable Studio Access to API Services** (locul trebuie să fie publicat pe
Roblox). Fără asta, ProfileStore folosește un depozit temporar și datele
dispar când oprești testul.

## De fiecare dată

1. Ia ultimele modificări și pornește Rojo (lasă fereastra deschisă):

   ```powershell
   cd $HOME\Documents\deagle-duels
   git pull
   wally install
   rojo serve
   ```

2. În Studio: **File → New → Baseplate** (sau locul tău salvat).
3. **Plugins → Rojo → Connect**.
4. Apasă **Play**. Lobby-ul și hărțile se construiesc din cod când pornește
   jocul, deci în modul de editare nu le vezi.

## Ce trebuie să vezi în Explorer după Connect

```text
ReplicatedStorage
  Shared            Config, Remotes, Types, HitZones, Palette, Util (Log, Validate, RateLimiter, Janitor, RayBox)
ServerScriptService
  Server            (scriptul de bootstrap)
    Services        ArenaService, ChallengeService, CombatService, DailyService, DataService, HitboxService, LeaderboardService, LevelService, LobbyService, MatchService, OnboardingService, RangeService, SeasonService, SettingsService, ShopService, SpawnService, WeaponService
    Match           Bot
    Maps            Kit, MapBuilder, Registry, Preview, Farm, Warehouse, Western, Rooftop, RankedArena
    World           Build, Farm, Lobby, Range
    Weapons         DeagleModel
StarterPlayer
  StarterPlayerScripts
    Client          (scriptul de bootstrap)
      Controllers   ArenaLightingController, DeagleController, DuelController, FarmController, GunController, KillCamController, LobbyController, MatchController
      Util          Sfx
```

După **Play**, în **ReplicatedStorage** apare și folderul **Remotes** cu
`FireDeagle`, `ReloadDeagle`, `MatchRequest`, `MapVote`, `QueueState`, `MatchState`, `DeagleShot`,
`HitConfirm`, `KillCam` și `DuelNotice`; în **Workspace** folderul **Arenas** (o copie a
hărții pentru fiecare meci care rulează), iar în Output:

```text
[DeagleDuels:LobbyService] lobby built
[DeagleDuels:ArenaService] 5 arena(s) ready
[DeagleDuels:WeaponService] Deagle ready (key 1)
[DeagleDuels] server started
[DeagleDuels] client started
```

## Structura codului

| Folder | Ce e acolo |
| --- | --- |
| `src/shared` | Cod folosit și de server, și de client. **`Config.luau`** are toate valorile de echilibru (damage, cadență, viteze...). **`Remotes.luau`** declară toate remotes, cu tipul datelor și limita de apeluri. |
| `src/server` | Doar pe server. `init.server.luau` pornește toate `Services`. |
| `src/client` | Doar la jucător. `init.client.luau` pornește toate `Controllers`. |
| `src/shared/Skins.luau` | Toate skin-urile (culori, raritate, preț) și cutiile cu șansele lor. |
| `Config.luau` → `Ranked`, `Modes`, `Daily`, `PromoCodes` | Ranguri și sezoane, modurile de joc și rotația lor, misiunile zilnice și streak-ul, codurile promo. |
| `docs/security-review.md` | Revizia de securitate, completată după fiecare sistem. |
| `docs/robux-purchases.md` | Cum pornești cumpărăturile cu Robux. |
| `docs/launch-checklist.md` | Ce verifici înainte să faci jocul public. |

Regulile pe scurt: `--!strict` peste tot, fără `_G`, serverul verifică tot
ce trimite clientul, comentariile din cod sunt în engleză.

## Verificarea codului (opțional)

```powershell
stylua src          # formatează
selene src          # caută greșeli
```

Aceleași verificări rulează automat pe GitHub la fiecare push.

## Hărți

Cum schimbi sau decorezi hărțile: [docs/decorating-maps.md](docs/decorating-maps.md).
