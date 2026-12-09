## Obfuskator VPN 2.2.0 – gry Riot przez WARP

### Poprawka: TFT i League of Legends
Riot (przez Cloudflare) blokował adresy serwerowni, z których wychodzi VPN. Klient Riot
dostawał „Sorry, you have been blocked”, a gra rozłączała się przy ładowaniu.
Teraz serwer wysyła ruch do Riot i cały ruch UDP przez **Cloudflare WARP**, więc Riot
widzi adres Cloudflare. Reszta ruchu idzie tak jak dotąd.

- **Kreator Mikrus** włącza WARP sam. Jeśli masz już serwer z kreatora, wejdź jeszcze raz
  w kreator z tą samą subdomeną i wklej nową komendę w SSH (UUID i ścieżka zostają te same).
- **Działający serwer** (z kreatora albo z systemem kont): uruchom na nim
  [`server/deploy/dodaj_warp.sh`](https://github.com/dominikx2002/obfuskator-vpn/blob/main/server/deploy/dodaj_warp.sh) jako root.
  Skrypt sprawdza WARP przed zmianą, robi kopię configu i można go uruchamiać wielokrotnie.

### Poprawki serwera
- Xray na serwerze pyta o DNS 1.1.1.1 / 8.8.8.8 zamiast resolvera systemu, który potrafił
  czekać 5 s na każde połączenie.

### Instalacja / aktualizacja
Pobierz i uruchom **`ObfuskatorVPN-Setup-2.2.0.exe`**. Wersja przenośna: `ObfuskatorVPN-2.2.0.zip`.
