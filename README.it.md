# Zabbix Problems per Omarchy

[English guide](README.md)

Un widget per la barra di [Omarchy](https://omarchy.org) con i problemi del tuo
Zabbix: i conteggi `disastro/alta/media/avviso` nella barra, l'elenco in un popup
e una notifica quando si rompe qualcosa di serio.

## Crediti

Basato su [geoweir/zabbix-bar](https://github.com/geoweir/zabbix-bar) di George
Weir (MIT, vedi [LICENSE](LICENSE)), che mostra i quattro conteggi nella barra.
Questa versione aggiunge l'elenco nel popup, i problemi ignorati, le notifiche,
l'avviso quando il server non risponde, le traduzioni e il supporto a Zabbix
precedente alla 6.4.

## Uso

- Clic sinistro apre il popup, clic destro aggiorna.
- Clic su una severità filtra l'elenco, su un problema lo apre in Zabbix.
- L'occhio barrato ignora un problema: sparisce dall'elenco e dai conteggi finché
  non rientra. Se scatta di nuovo, ricompare. La riga in fondo al popup mostra
  quelli ignorati, per ripristinarli.
- Un nuovo problema di severità **Alta** o **Disastro** manda una notifica; un
  clic lo apre. Se sono più di tre insieme, la notifica è una sola.
- `⚠ Zabbix` nella barra significa che il server non è leggibile. Il popup dice
  perché e mantiene l'ultimo elenco valido.

L'ignora vale solo su questo computer; in Zabbix non cambia nulla. Sono esclusi i
problemi "informazione" e "non classificato", gli host e i trigger disabilitati e
i trigger dipendenti.

## Requisiti

- Omarchy con la barra Quickshell, `curl`, `jq`, `flock` e `xdg-open`.
- Zabbix 5.4 o successivo e un token API con accesso in lettura.

## Installazione

```bash
omarchy plugin add https://github.com/piermark/omarchy-zabbix-problems.git --enable
```

Crea il token in Zabbix (Utenti > Token API; prima della 6.4, Amministrazione >
Generale > Token API), per un utente che può solo leggere. Poi crea
`~/.config/omarchy/zabbix-bar.env`:

```bash
ZABBIX_URL="https://zabbix.example.com/zabbix"
ZABBIX_API_TOKEN="incolla-qui-il-token"
# Facoltativo
ZABBIX_TIMEOUT_SECONDS=8
# Facoltativo: consenti http in chiaro verso un server senza https (vedi sotto)
# ZABBIX_ALLOW_HTTP=1
```

Contiene il token, quindi rendilo leggibile solo da te:

```bash
chmod 600 ~/.config/omarchy/zabbix-bar.env
```

`ZABBIX_URL` deve usare `https`, perché con `http` il token viaggia in chiaro.
Sono accettati `http://localhost`, `http://127.0.0.1` e `http://[::1]`. Per un
server che offre solo http in chiaro, imposta `ZABBIX_ALLOW_HTTP=1` nello stesso
file. **Attenzione:** chiunque si trovi sul percorso di rete può allora leggere
il tuo token. Usalo solo su una rete di cui ti fidi.
Deve iniziare con `https://` (o `http://`): un indirizzo senza schema viene
rifiutato.

Il file viene letto come impostazioni, non eseguito come script della shell. Si
usano solo `ZABBIX_URL`, `ZABBIX_API_TOKEN` (o `ZABBIX_TOKEN`),
`ZABBIX_TIMEOUT_SECONDS` e `ZABBIX_ALLOW_HTTP`; le altre righe vengono ignorate.
Deve essere tuo e non deve essere scrivibile da altri, altrimenti il widget lo
rifiuta: si risolve con `chmod 600`.

Una risposta del server più grande di 16 MiB viene rifiutata prima di essere
letta o interpretata.

Dopo un aggiornamento esegui `omarchy restart shell` per caricare il codice nuovo.

## Impostazioni

`refreshSeconds` nella voce del widget in `~/.config/omarchy/shell.json`: 60 di
default, minimo 15.

## Se qualcosa non va

```bash
bash ~/.config/omarchy/plugins/community.zabbix-problems/zabbix-counts          # quello che legge la barra
bash ~/.config/omarchy/plugins/community.zabbix-problems/zabbix-counts --debug  # i trigger dietro ai conteggi
```

Provato su un server 6.2 reale; l'autenticazione usata dalla 6.4 in poi solo su
un server simulato.

## File

In `~/.local/state/omarchy/`: `zabbix-ignored.json` (problemi ignorati) e
`zabbix-known.json` (problemi già notificati). Cancellali per ripartire da zero.

## Aggiornare e rimuovere

```bash
omarchy plugin update community.zabbix-problems
omarchy plugin remove community.zabbix-problems
```

Le impostazioni restano in `~/.config/omarchy/zabbix-bar.env` e i file di stato in `~/.local/state/omarchy/` (vedi File); cancellali anche se non ti servono più.
