# Revizie de securitate

Fiecare sistem care folosește remotes sau DataStore primește aici o
secțiune după ce e construit. Regula de bază: **clientul trimite doar
intenția, serverul verifică tot.**

## Faza 0 — modulul Remotes (`src/shared/Remotes.luau`)

Toate remotes sunt declarate într-un singur loc. Pentru fiecare remote
client → server, înainte ca serverul să facă ceva:

1. **Rate limit** per jucător (token bucket, valori în `Config.RateLimits`).
   Apelurile peste limită sunt aruncate.
2. **Verificarea datelor la runtime** (`Util/Validate.luau`): tipul, valori
   finite (fără NaN / infinit), lungimea vectorului etc. Argumentele în plus
   sunt ignorate.
3. Abia apoi se apelează handler-ul, care verifică regulile jocului.

Avertismentele în Output apar cel mult o dată la 5 secunde per jucător, ca
un exploiter să nu poată umple log-ul.

| Remote | Direcție | Date | Verificări pe server |
| --- | --- | --- | --- |
| `FireDeagle` | client → server | `{ origin, direction }` (din Faza 1) | rate 5/s (burst 3), vector finit de ~1 stud; apoi: pistolul e în mână, jucătorul e viu, cadența (`FIRE_INTERVAL`), nu reîncarcă, are muniție. Raycast-ul pornește de pe server, din capul jucătorului. Damage doar între jucători aflați în duel. |
| `ReloadDeagle` | client → server | nimic | rate 2/s; pistolul e în mână, nu reîncarcă deja, încărcătorul nu e plin. Muniția o pune serverul după `RELOAD_TIME`. |
| `DeagleShot` | server → clienți | `ShotEvent` | — (clientul doar desenează efectele) |
| `DuelNotice` | server → un client | text | — |

### Probleme găsite și când le rezolv

- ~~**Nu există încă toleranță la lag**~~ → rezolvat în Faza 1 (mai jos).
- **Damage-ul nu verifică încă „același meci"**, doar că amândoi sunt în
  duel. Acum merge un singur meci odată, deci nu e o problemă azi. → Faza 2,
  când apar mai multe arene.
- **ProximityPrompt-urile** (coada de la ușa ARENA, „Back to lobby") pot fi
  declanșate de un exploiter de la distanță. Efectul e mic (intră/iese din
  coadă), dar în Faza 2 le înlocuiesc cu butonul „Play 1v1", cu rate limit
  și verificări pe server.
- Nu există încă DataStore. → revizie separată în Faza 4.

## Faza 1 — tragerea cu Deagle-ul

`FireDeagle` trimite acum `{ origin, direction }` (poziția camerei și
direcția). Ce poate face un exploiter și ce face serverul:

| Atac | Ce face serverul |
| --- | --- |
| Trimite date stricate (NaN, tabele cu chei în plus, alt tip) | `Validate.fireRequest` acceptă doar un tabel cu exact `origin` (Vector3 finit) și `direction` (vector unitar). Altfel apelul e aruncat. |
| Trage mai repede decât e permis (spam de remote) | Rate limit 5/s în Remotes, apoi `CombatService` cere minim `FIRE_INTERVAL × FIRE_RATE_TOLERANCE` (0,3 × 0,85 s) între focuri. Respins + avertisment în Output. |
| Trage fără muniție / în timp ce reîncarcă / fără pistol în mână / mort | Respins. Muniția e un atribut pe care doar serverul îl scrie. |
| Trage „de departe" (origin mutat lângă țintă) | `origin` e acceptat doar la max. `MAX_ORIGIN_OFFSET` (6 studs) de capul văzut de server și fără perete între cap și origin; altfel serverul trage din cap. |
| Trage prin pereți | Serverul face propriul raycast prin lume; o țintă contează doar dacă e mai aproape decât primul perete. |
| Trimite „am lovit jucătorul X în cap" | Imposibil: clientul nu trimite ținta. Serverul calculează lovitura și zona (cap / corp / picioare) din numele părții lovite. Accesoriile, toc-ul și pistolul nu contează. |
| Abuzează de lag (rewind mare) | Rewind-ul e limitat la `MAX_REWIND` (0,35 s) și se bazează pe ping-ul măsurat de Roblox, nu pe ce spune clientul. |
| Damage în lobby sau pe cineva din afara duelului | Damage doar dacă amândoi au `InDuel`. |

Remotes noi, server → client: `HitConfirm` (doar trăgătorului: cât damage,
ce zonă, dacă a omorât) și `KillCam` (doar victimei: cine a omorât-o). Ele
doar afișează lucruri; nu există niciun remote prin care clientul să
ceară damage.

Memory leaks: istoricul de poziții (`HitboxService`) păstrează doar ultima
secundă și se șterge la ieșirea jucătorului; conexiunile kill cam-ului sunt
într-un Janitor curățat la final sau la respawn; sunetele și efectele se
distrug singure.

### Rămâne pentru mai târziu

- „Același meci" pentru damage → Faza 2 (`targetsFor` în CombatService).
- Poziția brațelor e animată doar pe client, deci pe server brațele stau în
  poza standard. Diferența e mică (câteva zecimi de stud) și nu afectează
  capul sau corpul.
