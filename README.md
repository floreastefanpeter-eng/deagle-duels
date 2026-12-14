# Deagle Duels

Joc Roblox de lupte cu un pistol Deagle animat. Codul stă aici ca fișiere
`.luau` și ajunge în Roblox Studio prin [Rojo](https://rojo.space).

Ce există acum:

- **Doar first person**: camera e blocată la persoana întâi.
- **Lobby**: un hol modern și minimalist (128 × 32 studs), în care mergi de
  două ori mai repede ca să ajungi repede la ușa ARENA. Culori: alb, mai multe nuanțe de gri,
  negru și accente roșii luminoase, cu o vitrină cu Deagle-ul în mijloc și
  ușa „ARENA" la capăt. Se construiește singur când pornește jocul.
- **Deagle**: model original făcut din piese, într-un toc de piele pe șoldul
  drept. Tasta **1** (sau click pe slotul 1 din bara de jos) îl scoate: mâna
  îl trage din toc, îl ridică, mâna stângă trage de închizător, apoi rămâne
  într-o poziție de repaus care „respiră" ușor.
- **Tragere**: cu Deagle-ul în mână ai crosshair în mijlocul ecranului.
  Click stânga trage (semi-automat), încărcătorul are 7 gloanțe, **R**
  reîncarcă (și se reîncarcă singur când e gol). Se văd flacăra, traiectoria
  glonțului, recul și găuri în pereți. Damage doar în duel: 35 în corp,
  100 în cap. În lobby poți trage, dar nu rănești pe nimeni.
- **Dueluri pe harta Fermă**: la ușa ARENA apeși **E** ca să intri în coadă.
  Când sunt 2 jucători, amândoi sunt teleportați în capete opuse ale fermei.
  Ferma are 25 × 25 m (75 × 75 studs) și e în stil desen animat, cu culori
  vii: grajd roșu cu acoperiș albastru, căsuță crem cu acoperiș roz, moară de
  vânt care se învârte, coteț galben cu găini care ciugulesc, o vacă, un
  porc, două grădini cu legume, tractor galben, fântână, meri, brazi, nori
  care plutesc și iarbă scurtă care se leagănă. Duelul se termină când unul
  moare, iese din joc sau se întoarce la lobby de la indicatorul „LOBBY" de
  lângă spawn. În Studio, dacă ești singur, ușa te duce singur în fermă.
- **Cursor**: cât timp Deagle-ul e în toc, mouse-ul e liber (ții click
  dreapta ca să rotești privirea). Când scoți pistolul, cursorul se blochează
  în mijloc pentru țintit.

## Prima dată (Windows / PowerShell)

Ai nevoie de Roblox Studio, Git, Rokit și pluginul Rojo (pe care le ai deja).

```powershell
cd $HOME\Documents
git clone https://github.com/floreastefanpeter-eng/deagle-duels.git
cd deagle-duels
rokit install
```

## Ca să joci

1. În PowerShell, în folderul `deagle-duels`:

   ```powershell
   rojo serve
   ```

   Lasă fereastra deschisă cât lucrezi.
2. În Studio: **File → New → Baseplate** (sau deschide locul salvat).
3. Tabul **Plugins → Rojo → Connect**.
4. Apasă **Play**. Holul apare când pornește jocul (în modul de editare nu se
   vede, fiindcă e construit din cod).

În fereastra **Output** trebuie să vezi:

```text
[DeagleDuels:LobbySystem] lobby built
[DeagleDuels:WeaponSystem] Deagle ready (key 1)
```

## Ca să iei modificările noi

```powershell
git pull
```

Dacă `rojo serve` rulează și Studio e conectat, schimbările apar singure.

## Unde e codul

| Ce | Fișier |
| --- | --- |
| Culorile | `src/shared/Palette.luau` |
| Dimensiuni hol, nume joc, poziția pistolului în mână | `src/shared/Config.luau` |
| Holul | `src/server/World/Lobby.luau` |
| Modelul Deagle și tocul | `src/server/Weapons/DeagleModel.luau` |
| Dă pistolul + tocul pe șold | `src/server/Systems/WeaponSystem.luau` |
| Animația de scoatere și repaus | `src/client/Controllers/DeagleController.luau` |
| Harta fermei | `src/server/World/Farm.luau` |
| Animațiile fermei | `src/client/Controllers/FarmController.luau` |
| Coada de duel și teleportarea | `src/server/Systems/DuelSystem.luau` |
| Tragerea (verificată pe server) | `src/server/Systems/GunSystem.luau` |
| Crosshair, click, efecte | `src/client/Controllers/GunController.luau` |
| Damage, gloanțe, viteză de mers | `src/shared/Config.luau` |
