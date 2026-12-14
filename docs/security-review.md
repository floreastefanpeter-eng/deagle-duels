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
| `FireDeagle` | client → server | direcție `Vector3` | rate 5/s (burst 3), vector finit de ~1 stud; apoi: pistolul e în mână, jucătorul e viu, cadența (`FIRE_INTERVAL`), nu reîncarcă, are muniție. Raycast-ul pornește de pe server, din capul jucătorului. Damage doar între jucători aflați în duel. |
| `ReloadDeagle` | client → server | nimic | rate 2/s; pistolul e în mână, nu reîncarcă deja, încărcătorul nu e plin. Muniția o pune serverul după `RELOAD_TIME`. |
| `DeagleShot` | server → clienți | `ShotEvent` | — (clientul doar desenează efectele) |
| `DuelNotice` | server → un client | text | — |

### Probleme găsite și când le rezolv

- **Nu există încă toleranță la lag** pentru raycast (serverul trage din
  poziția curentă a capului). → Faza 1.
- **Damage-ul nu verifică încă „același meci"**, doar că amândoi sunt în
  duel. Acum merge un singur meci odată, deci nu e o problemă azi. → Faza 2,
  când apar mai multe arene.
- **ProximityPrompt-urile** (coada de la ușa ARENA, „Back to lobby") pot fi
  declanșate de un exploiter de la distanță. Efectul e mic (intră/iese din
  coadă), dar în Faza 2 le înlocuiesc cu butonul „Play 1v1", cu rate limit
  și verificări pe server.
- Nu există încă DataStore. → revizie separată în Faza 4.
