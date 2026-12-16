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
- ~~Damage-ul nu verifică „același meci"~~ → rezolvat în Faza 2.
- ~~ProximityPrompt-urile pot fi declanșate de la distanță~~ → scoase în
  Faza 2, înlocuite cu butoane + remote `MatchRequest`.
- ~~Nu există încă DataStore~~ → Faza 4 (mai jos).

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

- ~~„Același meci" pentru damage~~ → rezolvat în Faza 2.
- Poziția brațelor e animată doar pe client, deci pe server brațele stau în
  poza standard. Diferența e mică (câteva zecimi de stud) și nu afectează
  capul sau corpul.

## Faza 2 — meciuri, coadă, bot

Remote nou client → server: `MatchRequest`, cu una dintre valorile
`"Queue"`, `"Bot"`, `"Leave"` (orice altceva e aruncat de
`Validate.oneOf`). Rate limit 1/s, burst 3.

| Atac | Ce face serverul |
| --- | --- |
| Spam de cereri ca să creeze multe meciuri / arene | Rate limit; un jucător aflat deja într-un meci nu poate porni altul; arenele sunt limitate la `MAX_ARENAS`, apoi cererile primesc „ALL ARENAS BUSY". |
| Intră de două ori în coadă | Coada nu acceptă duplicate. |
| Damage pe cineva din alt meci, din lobby sau în timpul numărătorii | `CombatService` întreabă `MatchService.targetsFor`: singura țintă e adversarul din același meci și doar în faza `Live`. |
| Trage în timpul numărătorii 3-2-1 | Caracterul are atributul `Frozen`; serverul respinge focul (și clientul nici nu-l trimite). |
| Se mișcă în timpul numărătorii | Viteza și săritura sunt 0 pe server (`SpawnService.applyMovement`). Un exploiter poate totuși să-și miște caracterul (fizica e a clientului), dar nu poate trage. |
| Trimite „am câștigat runda" / își schimbă scorul | Nu există așa ceva: scorul, timpul, câștigătorul rundei sunt doar pe server. Clientul primește `MatchState` doar ca să afișeze. |
| Iese din joc ca să nu piardă | Ieșirea sau „LEAVE MATCH" = meci pierdut, adversarul câștigă. |
| Atribute puse de client (`InDuel`, `Frozen`) | Atributele scrise de client nu se replică la server; serverul citește doar valorile lui. |
| Respawn controlat de client | `CharacterAutoLoads` e oprit; doar serverul cheamă `LoadCharacterAsync`. |

Bot-ul trage prin aceleași verificări ca jucătorii (`CombatService.botFire`:
cadență, muniție, pereți, damage pe zone).

Memory leaks: fiecare rundă are un Janitor (conexiunile `Died`) curățat la
final de rundă; bot-ul are propriul Janitor (model, conexiuni, bucla AI);
timer-ele întârziate verifică un `token` și nu fac nimic dacă meciul s-a
schimbat între timp; meciul e scos din listă și arena eliberată la final.

### Rămâne pentru mai târziu

- Un exploiter își poate mișca totuși caracterul în timpul numărătorii (e
  limita fizicii Roblox controlate de client). Un anti-speed/teleport pe
  server e în Faza 8.

## Faza 3 — vot de hartă

Remote nou client → server: `MapVote` (id-ul unei hărți). Rate limit 2/s,
burst 3. Ce verifică serverul:

| Atac | Ce face serverul |
| --- | --- |
| Trimite alt tip sau un text foarte lung | `Validate.stringMax(32)` aruncă orice nu e un text scurt. |
| Votează o hartă care nu e printre opțiuni | E ignorat: votul contează doar dacă id-ul e în opțiunile meciului lui (`table.find(match.mapOptions, ...)`). |
| Votează în alt meci sau după vot | Votul contează doar pentru meciul jucătorului și doar în faza `Vote`. |
| Votează de mai multe ori | Un jucător are un singur vot (ultimul îl înlocuiește). |
| Alege harta forțat | Serverul numără voturile; la egalitate sau fără voturi alege la întâmplare. |

Decorul din `ServerStorage.MapDecor` nu ajunge niciodată la client înainte
să fie copiat în hartă, iar clientul nu poate scrie acolo.

Iluminarea per hartă e schimbată doar pe client, deci un client nu poate
schimba ce văd ceilalți.

## Faza 4 — date salvate (DataStore prin ProfileStore)

| Risc | Ce face jocul |
| --- | --- |
| Două servere scriu aceleași date (de ex. jucătorul intră repede pe alt server) | ProfileStore ține un **session lock**: datele sunt deschise pe un singur server. Al doilea server așteaptă să le elibereze primul. Dacă un alt server le preia, jucătorul e dat afară de pe serverul vechi (`OnSessionEnd`), ca să nu joace pe o copie care nu se mai salvează. |
| DataStore-ul Roblox e ocupat sau pică | ProfileStore reîncearcă cu pauze din ce în ce mai mari. Dacă tot nu reușește, jucătorul e dat afară cu un mesaj și **nu** joacă pe date goale care ar suprascrie datele reale. |
| Serverul se închide | ProfileStore salvează tot în `BindToClose`. |
| Date pierdute între salvări | Autosave la câteva minute (ProfileStore) + salvare imediată după fiecare meci (`DataService.saveSoon`). |
| Date stricate sau vechi | `Schema.upgrade` rulează la fiecare încărcare: aplică migrările după `schemaVersion` și repară orice câmp de tip greșit (numere negative, NaN, liste stricate). `Reconcile` adaugă câmpurile noi. |
| Clientul își schimbă monedele / statisticile | Nu există niciun remote care scrie date. Clientul primește doar `ProfileData` ca să afișeze. Doar `DataService.update` schimbă datele, iar acesta e apelat doar de server (`MatchService.settle`). |
| Iese din meci ca să nu piardă | Ieșirea / LEAVE MATCH = înfrângere salvată. Datele se salvează și se eliberează abia după ce înfrângerea a fost scrisă (`task.defer` în `PlayerRemoving`). |
| Farm de monede cu un al doilea cont care iese imediat | Victoria prin abandon dă doar `COINS_FORFEIT_WIN` (20), iar un meci anulat în timpul votului nu dă nimic. |
| Farm de monede contra bot-ului | Contra bot-ului monedele sunt înmulțite cu `BOT_COIN_MULTIPLIER` (0,2), iar victoriile, kill-urile și MMR-ul nu se numără. |
| Meci jucat înainte să se încarce datele | `MatchRequest` e refuzat până se încarcă datele. |
| Cererile de ștergere a datelor (GDPR) | `profile:AddUserId` leagă datele de jucător, ca Roblox să le poată găsi. |

### Rămâne pentru mai târziu

- Kill-urile pe meci se numără pe server; o protecție suplimentară împotriva
  „boosting” (doi prieteni care se lasă să câștige) vine cu MMR-ul în Faza 6.

## Faza 5 — skin-uri, magazin, cutii, Robux

Remote nou client → server: `ShopRequest` `{ action = "Buy" | "Open" | "Equip", id }`.
Rate limit 2/s, burst 4. Răspuns: `ShopResult` (doar pentru jucătorul care a cerut).

| Atac | Ce face serverul |
| --- | --- |
| Payload stricat, câmpuri în plus, text lung | `Validate.shopRequest`: exact două câmpuri, acțiune din listă, id text ≤ 32. |
| Cumpără un skin care nu există sau e doar din cutii | `Skins.get(id)` + `price` trebuie să existe și să fie > 0. Legendarele nu au preț. |
| Cumpără fără bani / bani negativi | Prețul vine din `Shared/Skins` pe server, nu de la client. Verificarea banilor și scăderea lor se fac în același `DataService.update`, fără `yield` între ele, deci două cereri rapide nu pot cheltui aceiași bani de două ori. |
| Cumpără de două ori același skin | Refuzat dacă îl deține deja. |
| Alege ce iese din cutie | Tragerea e pe server (`Random` de server), întâi raritatea după șansele din `Skins.CRATES` (aceleași cifre afișate în magazin), apoi un skin din raritate. Clientul doar afișează rezultatul. |
| Echipează un skin pe care nu îl are | Refuzat dacă nu e în `ownedSkins`. `Schema.upgrade` resetează la `Default` și un skin echipat care nu mai e deținut. |
| Skin-ul văzut de ceilalți | E vopsit pe server (`WeaponService.applySkin`), deci un exploiter nu poate arăta altora un skin pe care nu îl are (local își poate vopsi doar propriul ecran). |
| Spam la cumpărări | Rate limit + clientul blochează butoanele până la răspuns. |
| Cereri înainte de încărcarea datelor | Refuzate („Your data is still loading”). |

### Robux (`MarketplaceService.ProcessReceipt`)

| Risc | Ce face jocul |
| --- | --- |
| Roblox trimite același bon de mai multe ori | Id-ul bonului (`PurchaseId`) e salvat în `purchaseIds`; un bon văzut deja nu mai dă nimic, doar confirmă. Se păstrează ultimele `MAX_SAVED_RECEIPTS` (50). |
| Jucătorul a ieșit / datele nu sunt încărcate | Răspundem `NotProcessedYet`; Roblox reîncearcă mai târziu (și la următoarea intrare), nimic nu se pierde. |
| Produs necunoscut | `NotProcessedYet` + avertisment în Output. |
| Mai multe scripturi setează `ProcessReceipt` | Doar `ShopService` îl setează. Nu adăuga alt script care îl setează. |
| Clientul „cumpără” fără să plătească | Clientul poate doar deschide fereastra Roblox de plată (`PromptProductPurchase`); premiul îl dă doar serverul, după bonul Roblox. |

### Rămâne pentru mai târziu

- Dacă serverul pică exact între acordarea unui produs Robux și salvare,
  Roblox nu retrimite bonul (am răspuns deja `PurchaseGranted`). Riscul e
  foarte mic (salvăm imediat), dar pentru produse scumpe se poate trece la
  „salvează întâi, apoi confirmă” când produsele devin reale.

## Faza 6 — ranked, clasament, sezoane

Nu există remote nou care scrie ceva: `MatchRequest` primește doar valoarea
nouă `"Ranked"` (aceeași validare `oneOf` și același rate limit), iar
`Leaderboard` merge doar server → client.

| Atac / risc | Ce face jocul |
| --- | --- |
| Clientul își schimbă MMR-ul sau rangul | MMR-ul e doar în datele salvate pe server și se schimbă doar în `MatchService.settleRanked`. Clientul primește doar ce să afișeze. |
| Alege harta sau adversarul în ranked | Harta e mereu `Config.Ranked.MAP` (fără vot, `acquire(..., exact)`), iar perechea o face serverul după MMR. |
| Iese din meci ca să nu piardă MMR | Abandonul = înfrângere, cu MMR scăzut ca la orice înfrângere. |
| „Boosting”: doi prieteni joacă între ei și unul se lasă să piardă | După `REPEAT_LIMIT` (3) meciuri ranked între aceiași doi jucători într-o oră, MMR-ul nu se mai mișcă între ei (pe server; se resetează la restartul serverului). |
| Joacă ranked fără date încărcate | Refuzat: ranked cere date salvate. |
| Clasamentul (OrderedDataStore) e scris de client | Doar `LeaderboardService` scrie, doar după un meci ranked terminat, doar după meciurile de plasare. Scrierile sunt adunate și trimise la 15 s (respectă limitele DataStore). |
| DataStore-ul pentru clasament pică | Toate apelurile sunt în `pcall`; o scriere eșuată se reîncearcă la următorul flush; lista rămâne cea veche. La închiderea serverului se face un ultim flush (`BindToClose`). |
| Recompensa de sezon luată de mai multe ori | `SeasonService.check` rulează doar dacă `data.season` e diferit de sezonul curent și îl setează imediat, în același `DataService.update`. |
| Sezonul schimbat de client | Sezonul vine din data serverului (`os.time()` + `Config.Ranked.SEASONS`). |

### Rămâne pentru mai târziu

- Limita anti-boosting e ținută doar în memoria serverului. Doi prieteni pot
  schimba serverul ca să o ocolească; dacă devine o problemă, se poate salva
  în datele jucătorului.

## Faza 7 — misiuni zilnice, streak, coduri promo, moduri

Remote nou client → server: `RedeemCode` (textul tastat). `Validate.stringMax(24)`,
rate limit 0,5/s, burst 3. Răspuns: `CodeResult` doar pentru acel jucător.
`MatchRequest` primește valoarea nouă `"Mode"` (coada modului din rotație).

| Atac / risc | Ce face jocul |
| --- | --- |
| Clientul își completează singur misiunile | Progresul vine doar de la `MatchService` (pe server), după meciuri reale. Nu există remote pentru progres sau pentru „claim”: recompensa se dă automat, o singură dată (`done = true` în același `update`). |
| Farm de misiuni contra bot-ului | Meciurile contra bot-ului nu contează la misiuni. |
| Farm „Play 3 matches” intrând și ieșind din meciuri | Cine iese din meci nu primește progres la misiuni (doar înfrângerea). |
| Își schimbă ora ca să ia streak de două ori | Ziua vine din `os.time()` pe server. Streak-ul se plătește doar la prima intrare din zi (`lastLoginDay`). |
| Alte misiuni decât cele primite | Misiunile zilei sunt alese pe server, cu seed din zi + UserId. |
| Ghicește coduri promo | Rate limit + după `PROMO_MAX_FAILS` (8) coduri greșite așteaptă `PROMO_LOCK_TIME` (5 min). |
| Folosește același cod de mai multe ori | Codul e salvat în `redeemedCodes`; verificarea și acordarea sunt în același `DataService.update`. |
| Cod expirat | `expiresAt` e verificat cu ora serverului. |
| Text ciudat în cod | Lungime ≤ 24, spațiile scoase, comparat cu `Config.PromoCodes` (niciun cod nu e executat). |
| Alege modul sau echipele | Modul din rotație e calculat din ora serverului (`Shared/Modes.featured`); echipele sunt amestecate de server. |
| Friendly fire în 2v2 | `targetsFor` dă doar adversarii din alte echipe; coechipierii nu pot fi răniți. |
| Headshots only ocolit | Serverul decide zona lovită (raycast + hitbox) și `setZoneRule` ignoră orice altă zonă. |
| Iese din 2v2 / FFA ca să nu piardă | Cine iese primește înfrângerea imediat; meciul continuă cât timp mai sunt cel puțin două echipe. |

## Faza 8 — revizia finală (tot jocul)

### Toate remotes client → server

| Remote | Validare payload | Rate limit (pe s / burst) | Ce mai verifică serverul |
| --- | --- | --- | --- |
| `FireDeagle` | `fireRequest`: exact `origin` (Vector3 finit) + `direction` (vector unitar) | 5 / 3 | arma în mână, viu, nu `Frozen`, cadența, muniția, originea lângă cap fără perete, raycast propriu + hitbox cu lag compensation, ținte doar din regula meciului |
| `ReloadDeagle` | fără payload | 2 / 2 | arma în mână, nu deja în reload, încărcătorul nu e plin |
| `MatchRequest` | una din `Queue/Ranked/Mode/Bot/Leave` | 1 / 3 | date încărcate, nu deja în meci, ranked cere date salvate |
| `MapVote` | text ≤ 32 | 2 / 3 | doar în faza Vote a meciului tău, doar o hartă din opțiuni |
| `ShopRequest` | exact `action` + `id` ≤ 32 | 2 / 4 | prețuri din cod, banii verificați și scăzuți în același update, tragerea pe server |
| `RedeemCode` | text ≤ 24 | 0,5 / 3 | cod din Config, neexpirat, nefolosit, blocare după 8 greșeli |
| `SaveSettings` | exact 3 numere finite | 1 / 3 | valorile sunt aduse în intervalele din `Config.Settings` (oricum schimbă doar ecranul jucătorului) |

Toate trec prin `Remotes.luau`: orice apel peste limită sau cu payload greșit e aruncat
înainte să ajungă la cod, cu un avertisment în Output (cel mult o dată la 5 s pe jucător).

### Date

- Doar serverul scrie date (`DataService.update`). Nu există niciun remote care scrie
  direct monede, MMR, skin-uri sau statistici.
- ProfileStore: session lock, retry cu backoff, autosave, `BindToClose`.
  `Schema.upgrade` repară orice câmp stricat la încărcare.
- Clasamentul (OrderedDataStore) e scris doar de server, în pachete, cu `pcall`.

### Performanță și memory leaks

| Ce | Cum e rezolvat |
| --- | --- |
| Personaje vechi rămase în memorie | `Workspace.PlayerCharacterDestroyBehavior = Enabled`: personajul vechi e distrus la respawn, cu toate conexiunile lui. |
| Conexiuni per rundă | Fiecare rundă are un `Janitor` curățat la final (Died etc.). |
| Tabele per jucător | Curățate la `PlayerRemoving` (cozi, meciuri, rate limit, avertismente, coduri greșite); `lastShot` are chei slabe. |
| Anti-boosting | Înregistrările mai vechi de o oră sunt șterse la fiecare minut. |
| UI-ul meciului | Se actualizează de 20 de ori pe secundă, nu la fiecare cadru. |
| Hărți | O copie de fiecare la pornire, refolosite; maxim `MAX_ARENAS` (10). Doar părți, fără terrain. |
| Sunete | Se distrug singure după ce se termină (cel mult 5 s). |
| Efecte de tragere | Într-un singur folder, curățate după animație. |

### Riscuri care rămân (de știut înainte de lansare)

- Mișcarea jucătorilor e cea standard Roblox (clientul o controlează). Un exploiter
  poate merge mai repede sau zbura; serverul nu verifică viteza. Pentru un joc de
  dueluri pe hărți mici se poate adăuga mai târziu o verificare de viteză pe server.
- Limita anti-boosting e ținută doar pe server (se pierde la restart).
- Cumpărăturile Robux sunt confirmate după salvarea în memorie, nu după scrierea în
  DataStore (vezi Faza 5). Riscul e foarte mic.

## Extra 1 — provocări, rematch, kill feed

| Remote | Validare | Rate (pe s / burst) | Ce verifică serverul |
| --- | --- | --- | --- |
| `ChallengeRequest` | `challengeRequest`: doar `action` + `userId` (număr întreg pozitiv; lipsește la `Cancel` / `Rematch`) | 2 / 5 | ținta e în server și nu ești tu, niciunul nu e în meci, date încărcate, o singură invitație trimisă odată, max. 5 primite, 8 s pauză înainte să inviți iar același jucător, invitația expiră după 20 s |
| `ChallengeState` | server → un client | — | doar afișare |
| `KillFeed` | server → jucătorii unui meci | — | doar afișare, numai jucătorilor din același meci |

| Atac | Ce face serverul |
| --- | --- |
| Spam de invitații către cineva | Rate limit, o singură invitație deschisă per expeditor, pauză de 8 s per țintă, max. 5 invitații primite. |
| Acceptă o invitație care nu există / a expirat | Ignorat: serverul acceptă doar invitația pe care chiar a trimis-o celălalt, încă validă. |
| Farmează monede sau statistici cu un prieten | Duelurile prietenești dau jumătate din monede și nu numără victorii, kill-uri, misiuni. Rematch-ul unui duel prietenesc e tot prietenesc. |
| Rematch în ranked (ca să boosteze MMR) | Ranked și meciurile cu bot-ul nu au rematch. |
| Pornește un rematch fără acordul celuilalt | Rematch-ul pornește doar când au votat toți jucătorii meciului, în 20 s, și toți sunt liberi. |

Memorie: invitațiile, voturile de rematch și pauzele se șterg când jucătorul iese.

## Extra 2 — nivel, XP, drum de recompense, titluri

| Remote | Validare | Rate | Ce verifică serverul |
| --- | --- | --- | --- |
| `SetTitle` | text ≤ 24 | 1 / 3 | titlul există în `Levels.TITLES` și e deblocat la nivelul tău (sau `""` = fără titlu) |
| `LevelUp` | server → un client | — | doar afișare |

- XP-ul îl dă doar serverul, la finalul meciului (`MatchService.settleFighter` → `LevelService.addXp`). Nu există remote care dă XP.
- Cine iese din meci nu primește XP. Victoria prin abandon dă doar XP-ul de meci, fără bonusul de victorie (nu se poate farma cu un cont care iese). Bot ×0,25, prietenesc ×0,5.
- Recompensele drumului se dau o singură dată: `rewardedLevel` ține minte ultimul nivel plătit, în același `DataService.update` cu XP-ul.

## Extra 3 — poligon de antrenament (AIM RANGE) și tutorial

| Remote | Validare | Rate | Ce verifică serverul |
| --- | --- | --- | --- |
| `RangeRequest` | `Start` sau `Leave` | 1 / 3 | nu ești în meci, ești viu, există o linie liberă (4), o singură sesiune per jucător |
| `RangeState` | server → un client | — | doar afișare |
| `TutorialDone` | fără payload | 0,2 / 2 | doar setează `tutorialDone`; nu dă nimic |

| Atac | Ce face serverul |
| --- | --- |
| Trimite „am lovit ținta" | Nu există așa ceva. Ținta e lovită doar dacă raycast-ul serverului (același ca la dueluri, cu toate verificările de tragere) atinge o țintă a liniei tale (`RangeOwner` = UserId-ul tău). |
| Trage în țintele altcuiva | Nu primește puncte (ținta nu e a lui). |
| Farmează XP în poligon | Maxim 8 XP pe sesiune (30 s), iar `Leave` înainte de final nu dă XP. Poligonul nu dă monede. |
| Scor fals salvat | Scorul îl ține doar serverul; `rangeBest` se scrie din sesiunea de pe server. |

Țintele sunt create, mutate și șterse pe server; o sesiune se curăță la ieșire, la moarte și când începe un meci.

## Extra 4 — Quick Draw, serii de kill-uri, final de meci

Niciun remote nou. Ce contează:
- Momentul „DRAW!" e ales pe server și **nu e trimis dinainte**: clientul primește doar `steady = true`, apoi `drawAt` abia când a trecut. Un script nu poate „ști" când să scoată arma.
- Scoaterea armei înainte de DRAW! e văzută pe server (Tool-ul apare în caracter) și pierde runda.
- În Quick Draw orice lovitură omoară (`CombatService.setDamageRule`), doar în meciurile Quick Draw și tot cu toate verificările de tragere.
- Jucătorii stau pe loc (`Rooted`, viteza 0 pe server) dar pot trage. Mișcarea rămâne controlată de client (vezi riscurile de mai sus).
- Seriile de kill-uri și animația de victorie sunt doar anunțuri / efecte, fără recompense.

## Extra 5 — realizări și badge-uri

Niciun remote nou de la client. `AchievementUnlocked` (server → un client) e doar afișare.
- Realizările se verifică pe server după fiecare `DataService.update`, din datele salvate.
  Monedele se dau o singură dată: id-ul intră în `achievements` în același update.
- `flawlessWins` crește doar la victorii normale (nu abandon), fără bot și fără dueluri prietenești.
- Badge-urile se dau cu `BadgeService:AwardBadgeAsync` în `pcall`, în alt thread (o eroare Roblox nu oprește jocul).
