# DOTiNK per iPhone — cosa c'è qui dentro

Questa cartella contiene l'app iPhone pronta per essere costruita e spedita ad Apple
**senza possedere un Mac**: un computer Apple in nuvola la compila, la firma e la carica.

L'app apre il sito `https://ordina.dotink.it` dentro una cornice propria: schermo di
«connessione mancante» con il tasto Riprova, trascinamento per aggiornare, condivisione
nativa di iOS, link esterni che si aprono in Safari, allegati da fotocamera, galleria o File.

---

## 1. La chiave che permette di parlare con Apple

1. Apri <https://appstoreconnect.apple.com> e accedi con il tuo Apple ID.
2. Vai su **Users and Access** → scheda **Integrations** → **App Store Connect API** → **Team Keys**.
3. Premi **Generate API Key**.
   - Nome: `dotink-build`
   - Ruolo: **Administrator**
   - Premi **Generate**.
4. Scarica il file `.p8`: **si può scaricare una sola volta**.
5. Annota i due valori che compaiono nella stessa pagina:
   - **Key ID** (10 caratteri, esempio `AB12CD34EF`)
   - **Issuer ID** (un indirizzo lungo, esempio `12ab34cd-...`)
6. Apri il file `.p8` con il Blocco note e tienilo pronto: servirà tra poco.

### Valori già letti dalla pagina Apple (3 dicembre 2026)

- Nome chiave: `dotink-build`, accesso **Amministrazione** ✔
- **Key ID**: `GJ55GH36PL`
- **Issuer ID**: `4fb87185-5746-4992-bd0f-34516ab6831f`
- Mancano ancora: il file `.p8` (scaricabile una sola volta) e il **Team ID**.

## 2. Il numero del tuo gruppo

1. Apri <https://developer.apple.com/account> e accedi.
2. Nella pagina **Membership** leggi **Team ID**: sono 10 caratteri.
3. Annotalo.

## 3. L'app su App Store Connect

1. Su <https://appstoreconnect.apple.com> apri **My Apps**.
2. Premi **+** → **New App**.
   - Platform: **iOS**
   - Name: `DOTiNK`
   - Primary Language: **Italian**
   - Bundle ID: **`it.dotink.app`** (se non compare, scegli *Create new Bundle ID* e scrivilo a mano)
   - SKU: `dotink-iphone`
   - User Access: completo
3. Premi **Create**.

## 4. Il conto GitHub e la cartella

1. Crea un conto gratuito su <https://github.com>.
2. Premi **+** → **New repository**.
   - Nome: `dotink-iphone`
   -Visibility: **Public** (con il conto gratuito i computer Apple in nuvola sono gratis solo per i progetti pubblici)
   - Spunta **Add a README file**
   - Premi **Create repository**.
3. Nella pagina del nuovo archivio premi **uploading an existing file** e trascina dentro
   **tutti i contenuti** di questa cartella, compresa la cartella `.github`.
   (Se non vedi `.github`, trascina la cartella intera: GitHub la riconosce.)
4. Aspetta il caricamento e premi **Commit changes**.

## 5. I quattro valori segreti su GitHub

Nella pagina dell'archivio: **Settings** → **Secrets and variables** → **Actions** →
**New repository secret**, per ognuno di questi quattro.

| Nome | Cosa incollare |
| --- | --- |
| `ASC_KEY_ID` | il Key ID del punto 1 |
| `ASC_ISSUER_ID` | l'Issuer ID del punto 1 |
| `ASC_KEY_CONTENT` | tutto il contenuto del file `.p8`, dalla prima all'ultima riga |
| `APPLE_TEAM_ID` | il Team ID del punto 2 |

## 6. Far partire la costruzione

1. Nella pagina dell'archivio apri la scheda **Actions**.
2. A sinistra scegli **iPhone**.
3. Premi **Run workflow** → **Run workflow**.
   - *Schermate*: apre l'app nel telefono simulato e ne fa le immagini per la scheda di Apple.
   - *Costruzione e invio ad Apple*: compila, firma e carica il pacchetto su App Store Connect.
4. Al termine, sotto **Artifacts** trovi `schermate-iphone` (le immagini) o `pacchetto-iphone`.

La prima costruzione può fallire: in quel caso copiami qui il testo dell'errore e lo correggo.

## 7. I file scaricati dentro l'app

I file che il sito fa scaricare (i TXT per Roly, i PDF, l'Excel del riepilogo) finiscono
nella cartella **Download** dell'app: si apre con l'app **File** del telefono, sotto
*On My iPhone → DOTiNK*. Alla fine di ogni scaricamento l'app mostra anche la finestra
di condivisione, così il file si può mandare subito su WhatsApp o in un'altra app.

## 8. La scheda dell'app

Su App Store Connect, dentro l'app appena creata:

- **Pricing and Availability**: gratis, disponibile in Italia.
- **App Information**: descrizioni, parole chiave, l'indirizzo dell'informativa privacy.
- **App Privacy**: le domande sui dati raccolti.
- **Screenshots**: le immagini fatte al punto 6.
- Poi **Build**: scegli il pacchetto caricato e premi **Submit for Review**.

---

## La cosa da sapere prima di spedire

Apple può rifiutare un'app che sembra «il sito in una cornice» (regola 4.2).
Per questo l'app ha già una schermata propria per la connessione mancante, l'aggiornamento
con il trascinamento, la condivisione nativa, gli allegati da fotocamera e galleria, e
il token delle notifiche di Apple pronto per il prossimo passo.
Se Apple rispondesse con un rifiuto, si interviene su quei punti e si rimanda.
