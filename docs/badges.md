# Badge-uri Roblox pentru realizări

Realizările (panoul **AWARDS**) merg și fără badge-uri: dau monede și apar
în joc. Dacă vrei să apară și ca badge pe profilul Roblox al jucătorului:

1. Publică jocul (File → Publish to Roblox).
2. [Creator Dashboard](https://create.roblox.com/dashboard/creations) → jocul
   tău → **Engagement → Badges → Create a Badge**. Pune nume, descriere și o
   imagine (512×512). Roblox dă gratuit un număr mic de badge-uri pe zi;
   peste el, crearea costă Robux (vezi
   [documentația](https://create.roblox.com/docs/production/publishing/badges)).
3. Copiază **Badge ID**-ul.
4. În `src/shared/Achievements.luau`, pune id-ul ca ultim argument la
   realizarea respectivă, de exemplu:

   ```lua
   a("FirstWin", "First Win", "Win a match", "wins", 1, 50, 1234567890),
   ```

5. `git pull` / salvează și testează în jocul publicat (badge-urile nu se
   dau în Studio). Jucătorii care aveau deja realizarea primesc badge-ul la
   următoarea intrare.
