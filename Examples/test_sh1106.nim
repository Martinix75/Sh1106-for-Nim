#[
Test completo (in loop) della libreria sh1106 + frameBuffer.  # [~]
Prova tutte le funzioni disponibili: pixel/getPixel, line, hline, vline, rect (vuoto e pieno),
circle (vuoto e pieno), text (font std/test, size 1-3, a capo, caratteri strani, scritte
"cancellate" con color=0), image (img1, iom1, anche fuori schermo), rotazioni 0..3,
width/height, invert, contrast, powerOff/powerOn, show (con tempo misurato),
aggiornamento parziale (show di una pagina sola), flip hardware,  # [~]
utils (centerText, shiftTextDx/Sx, crossText, shiftCenterText, screenSaver).

Collegamenti (cambiali qui sotto se serve): I2C1, SDA = GP14, SCL = GP15, indirizzo 0x3C.
Per Nim 2.2.x e picostdlib >= 0.4.0
]#

#[ ======================= LEGENDA MODIFICHE (dic 2026) =======================
  # [+] a fine riga = aggiunta   # [~] = vecchia (inizio) / nuova (fine)   # [-] = tolta
  Rispetto a test1.nim (test di ssd1306):
  MOD 1  import sh1106 al posto di ssd1306; utilssh1106 al posto di utilssd1306
         (stessa logica, ma lavora sul tipo SH1106I2C)
  MOD 2  costruttore newSh1106 e scritte "SH1106" / sh1106Ver
  MOD 3  invert: nell'sh1106 il parametro e' bool (nell'ssd1306 e' uint8)
  MOD 4  nuova prova AGGIORNAMENTO: show() parziale (1 pagina) contro show(fullUpDate=true),
         con i tempi misurati, e registerUpDate
  MOD 5  nuova prova FLIP (rotazione di 180 gradi fatta dal chip)
  MOD 6  provaUtils: stessa prova di test1.nim, con utilssh1106
]#

import std/random
import picostdlib
import picostdlib/hardware/[i2c, gpio, timer]
import picostdlib/pico/[time, stdio]
import std/options  # [+] MOD 4: some() per registerUpDate
# >>> MOD 1
# [~] import ssd1306
# [~] import utilssd1306  # [+] MOD 1
import sh1106  # [~]
import utilssh1106  # [~]
# <<< MOD 1

const
  pinSda = 14
  pinScl = 15
  dispAddr = 0x3C'u8
  dispW = 128
  dispH = 64
  pausa = 1500'u32          # ms di pausa tra una prova e l'altra

stdioInitAll()
sleepMs(1500)
# >>> MOD 2
# [~] echo "Test SSD1306 - frameBuffer ", frameBufferVer, " - ssd1306 ", ssd1306Ver
echo "Test SH1106 - frameBuffer ", frameBufferVer, " - sh1106 ", sh1106Ver  # [~]
# <<< MOD 2

discard i2c1.init(400_000)
for pin in [Gpio(pinSda), Gpio(pinScl)]:
  pin.setFunction(I2c)
  pin.pullUp()

# >>> MOD 2 (continua)
# [~] let d = newSsd1306I2C(i2c=i2c1, lcdAdd=dispAddr, width=dispW, height=dispH)
let d = newSh1106(i2c=i2c1, lcdAdd=dispAddr, width=dispW, height=dispH)  # [~] colOffset=0 se la cornice e' spostata
# <<< MOD 2
var rnd = initRand(1975)

# ---------------- funzioni di comodo ----------------
proc centerX(s: string; size=1): int =
  ## x per centrare una stringa (ogni carattere occupa 6 pixel: 5 + 1 di spazio)
  (d.width - len(s)*6*size) div 2

proc titolo(s: string) =
  ## schermata di titolo di ogni prova
  d.clear()
  d.rect(0, 0, d.width, d.height, 1)
  d.text(s, centerX(s), d.height div 2 - 4, 1)
  d.show()
  echo "--- ", s
  sleepMs(900)

proc showTimed(full=false): int =  # [~] MOD 4: anche show completo
  ## show() con misura del tempo (us): il trasferimento I2C e' il collo di bottiglia
  let t0 = timeUs64()
  # [~] d.show()
  d.show(fullUpDate=full)  # [~]
  result = int(timeUs64() - t0)

# ---------------- le prove ----------------
proc provaPixel() =
  titolo("PIXEL")
  d.clear()
  var accesi = 0
  for i in 1..600:
    let x = rnd.rand(0 ..< d.width)
    let y = rnd.rand(0 ..< d.height)
    if d.getPixel(x, y) == 0: accesi += 1      # conta solo quelli nuovi
    d.pixel(x, y, 1)
    if i mod 50 == 0: d.show()
  # rilettura: getPixel deve trovare esattamente "accesi" pixel
  var contati = 0
  for x in 0 ..< d.width:
    for y in 0 ..< d.height:
      contati += d.getPixel(x, y)
  echo "pixel accesi: ", accesi, "  riletti: ", contati, (if accesi == contati: "  OK" else: "  ERRORE!")
  echo "getPixel fuori schermo (atteso -1): ", d.getPixel(-1, 0), " ", d.getPixel(d.width, 0)
  d.pixel(-5, -5, 1)                           # fuori: deve essere ignorato, niente crash
  d.pixel(d.width+3, d.height+3, 1)
  d.show()
  sleepMs(pausa)

proc provaLinee() =
  titolo("LINEE")
  # ventaglio dall'angolo in alto a sinistra (tutte le pendenze, anche ripide)
  d.clear()
  for x in countup(0, d.width-1, 8):
    d.line(0, 0, x, d.height-1, 1)
  for y in countup(0, d.height-1, 8):
    d.line(0, 0, d.width-1, y, 1)
  d.show()
  sleepMs(pausa)
  # stella dal centro
  d.clear()
  let cx = d.width div 2
  let cy = d.height div 2
  for x in countup(0, d.width-1, 10):
    d.line(cx, cy, x, 0, 1)
    d.line(cx, cy, x, d.height-1, 1)
  for y in countup(0, d.height-1, 10):
    d.line(cx, cy, 0, y, 1)
    d.line(cx, cy, d.width-1, y, 1)
  d.show()
  sleepMs(pausa)
  # griglia con hline / vline
  d.clear()
  for x in countup(0, d.width-1, 8): d.vline(x, 0, d.height, 1)
  for y in countup(0, d.height-1, 8): d.hline(0, y, d.width, 1)
  d.show()
  sleepMs(pausa)
  # linee che escono dallo schermo (vanno ritagliate, niente crash)
  d.clear()
  d.line(-50, -20, d.width+50, d.height+20, 1)
  d.line(-30, d.height+40, d.width+30, -40, 1)
  d.line(10, -100, 20, 200, 1)
  d.text("fuori schermo", centerX("fuori schermo"), 2, 1)
  d.show()
  sleepMs(pausa)

proc provaRettangoli() =
  titolo("RETTANGOLI")
  # cornici concentriche: la prima deve toccare i 4 bordi
  d.clear()
  for i in countup(0, min(d.width, d.height) div 2 - 1, 4):
    d.rect(i, i, d.width-2*i, d.height-2*i, 1)
  d.show()
  sleepMs(pausa)
  # pieni + buco (color=0 dentro un pieno) + vuoti che sbordano
  d.clear()
  d.rect(4, 4, 50, 30, 1, fill=true)
  d.rect(14, 12, 30, 14, 0, fill=true)          # "buco" spento
  d.rect(70, -10, 40, 30, 1)                    # sborda sopra: niente lato finto sul bordo
  d.rect(d.width-20, 40, 40, 40, 1)             # sborda a destra e sotto
  d.rect(-15, 40, 40, 15, 1, fill=true)         # sborda a sinistra
  d.show()
  sleepMs(pausa)
  # animazione: quadrato che si gonfia (pieno, XOR "povero" con color 0/1 alternati)
  for k in 0..2:
    for s in countup(2, d.height, 4):
      d.rect((d.width-s) div 2, (d.height-s) div 2, s, s, (s div 4 + k) mod 2, fill=true)
      d.show()

proc provaCerchi() =
  titolo("CERCHI")
  d.clear()
  let cx = d.width div 2
  let cy = d.height div 2
  for r in countup(2, d.height div 2 - 1, 4):
    d.circle(cx, cy, r, 1)                      # concentrici: devono essere rotondi
  d.show()
  sleepMs(pausa)
  d.clear()
  d.circle(20, 20, 16, 1, fill=true)
  d.circle(20, 20, 8, 0, fill=true)             # ciambella
  d.circle(64, 40, 12, 1)
  d.circle(64, 40, 0, 1)                        # raggio 0 = un punto
  d.circle(d.width-5, 5, 20, 1)                 # mezzo fuori (angolo)
  d.circle(d.width-20, d.height+5, 18, 1, fill=true)  # mezzo fuori (sotto)
  d.show()
  sleepMs(pausa)
  # pallina che rimbalza: misura anche il tempo di show()
  var
    x = 20
    y = 15
    vx = 3
    vy = 2
    tShow = 0
  const r = 6
  for i in 1..120:
    d.clear()
    d.rect(0, 0, d.width, d.height, 1)
    d.circle(x, y, r, 1, fill=true)
    tShow += showTimed()
    x += vx
    y += vy
    if x-r <= 1 or x+r >= d.width-2: vx = -vx
    if y-r <= 1 or y+r >= d.height-2: vy = -vy
  echo "show() medio: ", tShow div 120, " us"

proc provaTesto() =
  titolo("TESTO")
  # tutti i caratteri della tabella (32..127): 21 per riga
  d.clear()
  var riga = ""
  var y = 0
  for c in 32..127:
    riga.add char(c)
    if riga.len == 21 or c == 127:
      d.text(riga, 1, y, 1)
      riga = ""
      y += 9
  d.show()
  sleepMs(pausa*2)
  # font "test", grandezze diverse, a capo
  d.clear()
  d.text("Font std", 0, 0, 1)
  d.text("Font test ABCDEG", 0, 10, 1, charType="test")
  d.text("Size 2", 0, 20, 1, size=2)
  d.text("Sz3", 70, 20, 1, size=3)
  d.text("riga 1\nriga 2", 0, 44, 1)
  d.show()
  sleepMs(pausa*2)
  # caratteri strani: UTF-8, tab, controllo -> quadratini, niente crash
  d.clear()
  d.text("Strani:", 0, 0, 1)
  d.text("città è perché", 0, 12, 1)
  d.text("tab:\there", 0, 24, 1)
  d.text("°±§ " & $char(1) & $char(200), 0, 36, 1)
  d.text("testo lungo che esce dal display a destra", 0, 52, 1)
  d.show()
  sleepMs(pausa*2)
  # testo in negativo (sfondo pieno, scritta con color = 0)
  d.clear()
  d.rect(0, 0, d.width, 22, 1, fill=true)
  d.text("NEGATIVO", centerX("NEGATIVO", 2), 3, 0, size=2)
  d.text("positivo", centerX("positivo"), 34, 1)
  d.show()
  sleepMs(pausa)
  # scritta che scorre (anche con x negativa) su una y non multipla di 8
  # [~] let msg = "Nim su Raspberry Pico - SSD1306"
  let msg = "Nim su Raspberry Pico - SH1106"  # [~] MOD 2
  for x in countdown(d.width, -len(msg)*6, 3):
    d.rect(0, 27, d.width, 10, 0, fill=true)    # cancella solo la striscia
    d.text(msg, x, 29, 1)
    d.show()                                    # (qui l'SH1106 manda solo le pagine 3 e 4)  # [+]

proc provaImmagini() =
  titolo("IMMAGINI")
  d.clear()
  d.image(4, 4, 1, nameImg="img1")
  d.image(30, 4, 1, nameImg="iom1")
  d.image(4, 30, 1, nameImg="iom1")
  d.image(d.width-15, 40, 1, nameImg="iom1")    # ritagliata a destra
  d.image(70, -8, 1, nameImg="img1")            # ritagliata sopra
  d.show()
  sleepMs(pausa)
  # immagine che attraversa lo schermo
  for x in countup(-40, d.width, 2):
    d.clear()
    d.image(x, (d.height-16) div 2, 1, nameImg="iom1")
    d.show()

proc provaRotazioni() =
  titolo("ROTAZIONI")
  for rot in 0..3:
    d.fbRotation = uint8(rot)
    d.clear()
    d.rect(0, 0, d.width, d.height, 1)
    d.text("ROT " & $rot, 3, 3, 1)
    d.text($d.width & "x" & $d.height, 3, 13, 1)
    # freccia che punta in alto (deve puntare sempre verso il "sopra" logico)
    let ax = d.width div 2
    d.line(ax, 26, ax, d.height-6, 1)
    d.line(ax, 26, ax-6, 34, 1)
    d.line(ax, 26, ax+6, 34, 1)
    d.circle(d.width-12, d.height-12, 7, 1, fill=true)  # pallino in basso a destra
    d.show()
    echo "rotazione ", rot, ": ", d.width, " x ", d.height
    sleepMs(pausa)
  d.fbRotation = 0

proc provaComandi() =
  titolo("COMANDI")
  d.clear()
  d.text("INVERT", centerX("INVERT", 2), 24, 1, size=2)
  d.show()
  # >>> MOD 3: invert dell'sh1106 vuole un bool
  for i in 1..4:
    # [~] d.invert(uint8(i mod 2))
    d.invert(i mod 2 == 1)  # [~]
    sleepMs(500)
  # [~] d.invert(0)
  d.invert(false)  # [~]
  # <<< MOD 3
  d.clear()
  d.text("CONTRAST", centerX("CONTRAST", 2), 24, 1, size=2)
  d.rect(0, 0, d.width, d.height, 1, fill=false)
  d.show()
  for c in countdown(255, 0, 15):
    d.contrast(uint8(c))
    sleepMs(60)
  for c in countup(0, 255, 15):
    d.contrast(uint8(c))
    sleepMs(60)
  d.contrast(255)
  d.clear()
  d.text("POWER OFF/ON", centerX("POWER OFF/ON"), 28, 1)
  d.show()
  sleepMs(800)
  d.powerOff()
  sleepMs(1000)
  d.powerOn()
  sleepMs(pausa)

# >>> MOD 4: aggiornamento parziale, la particolarita' dell'SH1106: show() spedisce solo le
#            pagine (strisce di 8 righe) toccate dopo l'ultimo show.
proc provaAggiornamento() =  # [+]
  titolo("AGGIORNAMENTO")  # [+]
  d.clear()  # [+]
  d.rect(0, 0, d.width, d.height, 1)  # [+]
  d.text("show parziale", centerX("show parziale"), 4, 1)  # [+]
  d.text("(1 pagina)", centerX("(1 pagina)"), 14, 1)  # [+]
  d.show()  # [+]
  # contatore su una pagina sola (righe 40..47 = pagina 5)
  var tParz = 0  # [+]
  for n in 0..200:  # [+]
    d.rect(2, 40, d.width-4, 8, 0, fill=true)  # [+] cancella la striscia
    d.text("n = " & $n, 8, 40, 1)  # [+]
    tParz += showTimed()  # [+] solo pagina 5
  # stesso contatore, ma spedendo sempre tutto lo schermo
  var tFull = 0  # [+]
  for n in 0..200:  # [+]
    d.rect(2, 40, d.width-4, 8, 0, fill=true)  # [+]
    d.text("n = " & $n & " full", 8, 40, 1)  # [+]
    tFull += showTimed(full=true)  # [+] tutte e 8 le pagine
  echo "show() parziale medio: ", tParz div 201, " us   completo: ", tFull div 201, " us"  # [+] atteso ~8 volte meno
  # registerUpDate: si scrive "di nascosto" nel framebuffer (hlineFb non segna nulla),
  # poi si dice a mano quali righe spedire
  d.hlineFb(x=10, y=54, width=d.width-20, color=1)  # [+] solo memoria
  d.show()  # [+] non deve comparire (pagina 6 non segnata)
  sleepMs(800)  # [+]
  d.registerUpDate(yZero=54, yOne=some(55))  # [+]
  d.show()  # [+] ora compare la linea
  sleepMs(pausa)  # [+]
# <<< MOD 4

# >>> MOD 5: flip hardware, il chip gira lo schermo di 180 gradi (nessun calcolo sul Pico)
proc provaFlip() =  # [+]
  titolo("FLIP")  # [+]
  d.clear()  # [+]
  d.text("FLIP", centerX("FLIP", 2), 4, 1, size=2)  # [+]
  d.line(d.width div 2, 26, d.width div 2, 58, 1)  # [+] freccia in su
  d.line(d.width div 2, 26, d.width div 2 - 6, 34, 1)  # [+]
  d.line(d.width div 2, 26, d.width div 2 + 6, 34, 1)  # [+]
  d.show()  # [+]
  sleepMs(pausa)  # [+]
  for i in 1..4:  # [+]
    d.flip()  # [+] senza parametro: inverte lo stato
    sleepMs(pausa)  # [+]
  d.flip(true)  # [+]
  sleepMs(pausa)  # [+]
  d.flip(false)  # [+] si torna normali
  sleepMs(pausa)  # [+]
# <<< MOD 5

# >>> MOD 6: stessa prova di test1.nim (gli utils ora sono quelli di utilssh1106)
proc provaUtils() =
  titolo("UTILS")
  # centratura: la cornice dei due rettangoli deve avere margini uguali a destra e sinistra
  d.clear()
  d.vline(d.width div 2, 0, d.height, 1)  # riga di mezzo: le scritte devono essere simmetriche
  d.centerText("HH", 2)
  d.centerText("centrato", 14)
  d.centerText("BIG", 26, size=2)
  d.centerText("font test", 46, charType="test")
  sleepMs(pausa*2)
  d.clear()
  d.shiftTextDx("-> destra", 10, 4, speed=3)  # parte da x=10, si ferma sul bordo destro
  d.shiftTextSx("sinistra <-", d.width-20, 20, speed=3)  # fino al bordo sinistro
  d.crossText("attraversa!", 36, speed=3)  # entra da sinistra, esce a destra
  d.shiftCenterText("al centro", 52, speed=3)
  sleepMs(pausa)
  d.clear()
  d.screenSaver()
  sleepMs(pausa)
# <<< MOD 6

# >>> MOD 2: font e disegnini definiti nel programma (la libreria non si tocca)
const cuore = makeImg([0x0C'u, 0x1E, 0x3E, 0x7C, 0x3E, 0x1E, 0x0C], rows = 7)  # [+] 7 x 7
const smile = makeImg([0x3C'u, 0x42, 0x95, 0xA1, 0xA1, 0x95, 0x42, 0x3C], rows = 8)  # [+] 8 x 8
var fontMio = initChar("std").byteChar  # [+] parto dal font std...
fontMio.setChar('o', [0x38, 0x44, 0x54, 0x44, 0x38])  # [+] ...la "o" con il puntino dentro
fontMio.setChar('*', [0x08, 0x2A, 0x1C, 0x2A, 0x08])  # [+] ...e un asterisco diverso

proc provaPersonali() =  # [+]
  titolo("PERSONALI")  # [+]
  d.clear()  # [+]
  d.text("font mio: o*o", 2, 2, 1, font = fontMio)  # [+]
  d.text("font std: o*o", 2, 12, 1)  # [+] subito dopo torna lo std da solo
  d.text("mio x2", 2, 24, 1, font = fontMio, size = 2)  # [+]
  for i in 0..5:  # [+]
    d.image(4 + i*12, 46, 1, img = cuore)  # [+]
  d.image(90, 44, 1, img = smile)  # [+]
  d.image(110, 44, 1, img = smile)  # [+]
  d.image(d.width-4, 30, 1, img = smile)  # [+] ritagliato sul bordo
  d.show()  # [+]
  sleepMs(pausa*2)  # [+]
# <<< MOD 2

# ---------------- loop infinito ----------------
var giro = 1
while true:
  echo "===== giro ", giro, " ====="
  d.clear()
  # >>> MOD 2 (continua)
  # [~] d.text("TEST SSD1306", centerX("TEST SSD1306"), 8, 1)
  d.text("TEST SH1106", centerX("TEST SH1106"), 8, 1)  # [~]
  d.text("fb " & frameBufferVer, centerX("fb " & frameBufferVer), 24, 1)
  # [~] d.text("drv " & ssd1306Ver, centerX("drv " & ssd1306Ver), 34, 1)
  d.text("drv " & sh1106Ver, centerX("drv " & sh1106Ver), 34, 1)  # [~]
  # <<< MOD 2
  d.text("giro " & $giro, centerX("giro " & $giro), 50, 1)
  d.show()
  sleepMs(pausa)
  provaPixel()
  provaLinee()
  provaRettangoli()
  provaCerchi()
  provaTesto()
  provaImmagini()
  provaRotazioni()
  provaComandi()
  provaAggiornamento()  # [+] MOD 4
  provaFlip()  # [+] MOD 5
  provaUtils()  # MOD 6
  provaPersonali()  # [+] MOD 2
  giro += 1
