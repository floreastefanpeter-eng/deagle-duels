# Checklist de lansare

Bifează fiecare punct înainte să faci jocul public. Ordinea contează.

## 1. Cod și unelte

- [ ] `git pull` și `git log -1` arată ultimul commit.
- [ ] `rokit install` și `wally install` rulate fără erori (există folderul `ServerPackages`).
- [ ] `rojo serve`, Connect în Studio. În Output nu apar erori roșii la pornire.
- [ ] În Output apar: `5 arena(s) ready`, `ShopService] 17 skins, 2 crates`, `SeasonService] Season 1 ...`, `featured mode: ...`.

## 2. Setări în Studio / Creator Dashboard

- [ ] Game Settings → Security → **Enable Studio Access to API Services** (pentru test).
- [ ] Game Settings → Security → **Allow HTTP Requests**: oprit (jocul nu are nevoie).
- [ ] Game Settings → Permissions: jocul e **Private** până la final.
- [ ] Game Settings → Avatar: R15 (bot-ul și hitbox-urile sunt făcute pentru R15).
- [ ] Nume, descriere, iconiță, thumbnail-uri. Schimbă `Config.GAME_NAME` dacă jocul are alt nume.
- [ ] Questionnaire-ul de Maturity / Content completat (jocul are arme, fără sânge).

## 3. Test complet (Test → Clients and Servers)

- [ ] 1 jucător: TRAIN VS BOT până la final, monedele cresc puțin.
- [ ] 2 jucători: PLAY 1V1, vot de hartă, 5 runde, ecran de final cu monede.
- [ ] 2 jucători: RANKED, fără vot, pe Ranked Arena, MMR +/- pe ecranul de final.
- [ ] 4 jucători: modul din rotație (2V2 sau FFA). Pune temporar `ROTATION = { "TwoVTwo" }` și apoi `{ "FFA" }` ca să le testezi pe amândouă, apoi pune lista înapoi.
- [ ] HEADSHOTS ONLY: corpul nu ia damage.
- [ ] LEAVE MATCH în mijlocul unui meci: cel care pleacă pierde, celălalt câștigă.
- [ ] Închide fereastra unui jucător în meci: la fel.
- [ ] SHOP: cumpără, echipează, deschide o cutie. Celălalt jucător vede skin-ul.
- [ ] DAILY: misiunile cresc după meciuri; codul `DEAGLE` merge o singură dată.
- [ ] SETTINGS: sensibilitate, FOV, volum; ieși și intră din nou, rămân salvate.
- [ ] Ieși și intră din nou: monedele, skin-urile, statisticile, rangul sunt la fel.

## 4. Mobil

- [ ] Studio → Test → Device emulator: un telefon (de ex. iPhone 14) în landscape.
- [ ] Butoanele din lobby încap pe ecran și se pot apăsa.
- [ ] Scoți arma din bara de jos; apar butoanele **FIRE** și **R**.
- [ ] Glisatul pe ecran rotește camera și NU trage.
- [ ] Panourile SHOP / RANKS / DAILY / SETTINGS încap pe ecran.

## 5. Bani și coduri

- [ ] Developer Products create pentru pachetele de monede (vezi `docs/robux-purchases.md`), id-urile puse în `Config.Shop.COIN_PACKS`.
- [ ] O cumpărare de test în Studio dă monedele o singură dată.
- [ ] Codurile promo din `Config.PromoCodes` sunt cele pe care le vrei (schimbă sau șterge `DEAGLE` / `DUELHALL` dacă nu vrei să fie publice). Pune `expiresAt` la codurile de lansare.

## 6. Sezon și echilibru

- [ ] Datele sezoanelor din `Config.Ranked.SEASONS` sunt corecte (Sezonul 2: 1 martie 2027).
- [ ] Recompensele din `Config.Economy`, `Config.Daily`, prețurile din `Shared/Skins.luau` îți convin.
- [ ] Sunetele din `Config.Sounds` sunt cele finale (acum sunt sunete de test Roblox).

## 7. Publicare

- [ ] File → Publish to Roblox (place-ul corect!).
- [ ] Joacă o dată pe serverul real (nu în Studio) cu un prieten: un 1v1, o cumpărare din SHOP, ieși/intră.
- [ ] Verifică Creator Dashboard → Analytics → Errors după prima zi.
- [ ] Abia apoi Permissions → **Public**.

## După lansare

- [ ] Adaugă Sezonul 4 în `Config.Ranked.SEASONS` înainte să se termine Sezonul 3.
- [ ] Coduri promo noi pentru evenimente.
- [ ] Urmărește Output / Errors pentru `dropped ... bad payload` sau `rate limit` (pot fi exploiteri sau bug-uri).
