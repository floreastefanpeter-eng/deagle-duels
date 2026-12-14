# Cum decorezi hărțile

Hărțile sunt construite din cod când pornește serverul (în `src/server/Maps`).
Ai două moduri de a le schimba.

## 1. Din date (cover, poziții, culori)

Fiecare hartă are un fișier: `Farm.luau`, `Warehouse.luau`, `Western.luau`,
`Rooftop.luau`, `RankedArena.luau`. Toate măsurile sunt în **metri**
(1 m = 3 studs). Centrul hărții e (0, 0, 0), spawn-ul tău e la `+Z`.

Fiecare hartă descrie **o singură jumătate**. Serverul o construiește de două
ori, a doua oară rotită 180°, deci harta e mereu corectă pentru ambii
jucători. Dacă muți o ladă în jumătatea ta, se mută și cea a adversarului.

Lista `layout` conține piesele de cover, de exemplu:

```lua
{ kind = "crates", x = -5.6, z = 6.4, levels = 2, size = 1.2 },
{ kind = "barrel", x = 11, z = 1.5, color = C.BLUE },
{ kind = "container", x = 7.5, z = 5, yaw = 90, color = C.ORANGE },
```

- `x` merge stânga-dreapta, `z` merge spre spawn (0 = mijloc, 11 = spawn).
- `yaw` e rotația în grade.
- Tipurile comune sunt `crate`, `crates`, `barrel` și `container`. Fiecare
  hartă mai are tipurile ei, în tabelul `pieces` (de exemplu `pallet`,
  `trough`, `ac`, `pillar`, `lowWall`).

Salvezi fișierul și Rojo îl trimite în Studio. Harta se reconstruiește la
următorul **Play**.

Reguli ca harta să rămână bună:

- **Trei distanțe:** aproape (după clădiri și colțuri), mediu (cover-ul din
  mijloc) și lung (culoarele de pe margini).
- **Înălțimi de cover diferite:** jos (~1 m, capul se vede), mediu
  (~1,6 m) și înalt (2,5 m sau mai mult, acoperă tot).
- **Un singur loc înalt pe jumătate** (balcon, mezanin, acoperiș) și
  întotdeauna ceva din care poate fi contracarat.
- De la spawn până la mijloc ar trebui să alergi 3–6 secunde.

## 2. Decor făcut de mână în Studio

Pentru detalii (afișe, plante, obiecte din Toolbox):

1. În Studio, în modul **edit** (fără Play), deschide **View → Command Bar**
   și rulează:

   ```lua
   require(game.ServerScriptService.Server.Maps.Preview).show("Warehouse")
   ```

   Harta apare în `Workspace.MapPreview`, departe de lobby. Pe lângă ea se
   creează și folderul `ServerStorage.MapDecor.Warehouse`.
2. Pune obiectele tale **în folderul `ServerStorage.MapDecor.Warehouse`**,
   nu în Workspace. Le poți poziționa pe hartă: selectează-le și mută-le
   cum vrei. Ca să le vezi peste previzualizare, le poți trage
   temporar în Workspace și apoi înapoi în folder.
3. Când ai terminat, șterge previzualizarea:

   ```lua
   require(game.ServerScriptService.Server.Maps.Preview).hide()
   ```

4. Salvează place-ul (**File → Save**). `ServerStorage` nu e atins de Rojo,
   deci decorul rămâne în place, nu în GitHub.

În joc, fiecare copie a hărții primește automat o copie a decorului tău,
mutată acolo unde e acea copie.

Sfaturi:

- Decorul care nu trebuie să blocheze gloanțele sau jucătorii: pe fiecare
  `Part` pune `CanCollide = false` și `CanQuery = false`.
- Ține-te de stil: forme simple și groase, culori vii, dar nu stridente,
  materiale ușor de recunoscut (Brick, WoodPlanks, Metal, Concrete).
- Nu pune decor mare în locuri de cover. Ce blochează vederea schimbă
  jocul, deci trebuie să fie în `layout`, ca să rămână simetric.

## Lumina fiecărei hărți

În fiecare fișier de hartă, `lighting` setează ora (`clockTime`),
luminozitatea, `exposure` și culorile. Clientul le aplică doar cât ești pe
acea hartă (`ArenaLightingController`).

## O hartă nouă

1. Copiază un fișier, de exemplu `RankedArena.luau`, și schimbă-i `id`-ul.
2. Adaug-o în `src/server/Maps/Registry.luau`.
3. Adaug-o în `Config.Maps.LIST`, cu numele afișat la vot.
