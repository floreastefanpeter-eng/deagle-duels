# Cumpărături cu Robux

Codul pentru Robux este gata, dar **oprit**: toate id-urile de produs sunt `0`.
Nimic nu se poate cumpăra cu Robux până nu le pui tu.

## Ce se poate vinde

- **Pachete de monede** — `Config.Shop.COIN_PACKS` în `src/shared/Config.luau`
  (acum: 500 și 1500 monede).
- **Skin-uri** (opțional) — tabelul `PRODUCT_IDS` din `src/shared/Skins.luau`.

## Pași

1. Publică jocul (File → Publish to Roblox) dacă nu e publicat.
2. Deschide [Creator Dashboard](https://create.roblox.com/dashboard/creations)
   → jocul tău → **Monetization → Developer Products → Create**.
3. Fă câte un produs pentru fiecare pachet (nume, preț în Robux, imagine).
4. Copiază **Product ID**-ul fiecăruia.
5. Pune id-urile în cod, de exemplu:

   ```lua
   COIN_PACKS = table.freeze({
       table.freeze({ productId = 1234567890, coins = 500, name = "500 Coins" }),
       ...
   ```

   sau pentru un skin, în `Skins.luau`:

   ```lua
   local PRODUCT_IDS: { [string]: number } = {
       Gold = 1234567891,
   }
   ```
6. Salvează; Rojo trimite schimbarea în Studio. În tab-ul **COINS** din
   magazin apar butoanele verzi.

## Testare

- În Studio, cumpărăturile sunt de test: nu se iau Robux adevărați.
  Apeși butonul, confirmi, iar monedele apar în colțul magazinului.
- În Output trebuie să apară `[DeagleDuels:ShopService] <nume> receipt ...`.
- Testul real (cu Robux adevărați) îl faci tu pe serverul public, cu un
  produs ieftin, înainte de lansare.

## Reguli

- Doar `ShopService` setează `MarketplaceService.ProcessReceipt`. Nu adăuga
  alt script care îl setează (Roblox îl păstrează doar pe ultimul).
- Nu schimba un `productId` după ce l-au cumpărat jucători: bonurile vechi
  care se reîncearcă n-ar mai fi recunoscute.
