#[
# [~] Framebuffer generic for display written in Nim.
# [~] port from framebuffer.py (Damien P. George and Tony DiCola)
# [~] Utilities (centered and moving text) for the ssd1306 display, written in Nim.  # [~]
Utilities (centered and moving text) for the sh1106 display, written in Nim.  # [~] MOD 9
The MIT License (MIT)
Copyright (c) 2022 Martin Andrea (Martinix75)
testet with Nim 1.6.6

author Andrea Martin (Martinix75)
https://github.com/Martinix75/Raspberry_Pico/tree/main/Libs/ssd1306
]#

#[ ======================= LEGENDA MODIFICHE (dic 2026) =======================
  Simboli (sempre gli stessi):
    # [+]  a fine riga ............ riga AGGIUNTA
    # [~]  a inizio riga .......... versione VECCHIA (lasciata commentata)
    # [~]  a fine riga ............ versione NUOVA
    # [-]  a inizio riga .......... riga TOLTA (lasciata commentata)
    # >>> MOD n  /  # <<< MOD n ... inizio / fine del blocco di modifica n

  Elenco modifiche (MOD 1..8 sono quelle di utilssd1306 0.4.0, da cui questo file e' copiato):
    MOD 1  intestazione (era quella del framebuffer) e versione 0.3.1 -> 0.4.0
    MOD 2  textWidth / centerXText: misure del testo corrette (6 pixel per carattere, non 5),
           niente float, con size e con la rotazione (width del display ruotato)
    MOD 3  centerText: usa MOD 2 (prima era spostato di qualche pixel) + parametro size
    MOD 4  shiftTextDx: BUG posizione finale (ignorava x), BUG font non caricato,
           fine corsa calcolata (era 110 fisso)
    MOD 5  shiftTextSx: speed <= 0 non blocca piu' il programma
    MOD 6  crossText: BUG speed ignorato e 128 fisso; ora il testo ENTRA da sinistra ed ESCE
           a destra (prima compariva di colpo a x=0); schermo pulito alla fine
    MOD 7  shiftCenterText: BUG ultimo passo mai mostrato (mancava show), BUG font non caricato
    MOD 8  screenSaver: tolto l'echo di debug, ora mostra l'immagine
    MOD 9  (nuova, per l'SH1106) import sh1106 e tipo SH1106I2C al posto di SSD1306I2C;
           costante versione utilSh1106Ver. La logica e' identica a utilssd1306.
           Nota: con l'SH1106 le animazioni sono piu' veloci, perche' show() spedisce solo
           le pagine dove si muove la scritta.
]#

# >>> MOD 9
# [~] import ssd1306
import sh1106  # [~]
# <<< MOD 9
#import picostdlib/[time]
#import picostdlib/[stdio, gpio, time, i2c] #x test
#stdioInitAll() #per test
const
  # >>> MOD 1: versione
  # [~] utilSsd1306Ver* = "0.3.1"
  # [~] utilSsd1306Ver* = "0.4.0"  # [~]
  utilSh1106Ver* = "0.4.0"  # [~] MOD 9
  # <<< MOD 1

# >>> MOD 2: misure del testo. Ogni carattere occupa 6 colonne (5 di disegno + 1 di spazio),
#            ma l'ultimo non ha lo spazio dopo: larghezza visibile = len*6 - 1 (per size).
#            Prima si usava len*5 e i float: testo "centrato" spostato a sinistra, sempre di
#            piu' quanto piu' era lunga la scritta. Ora con self.width (rotazione compresa).
# [~] proc textWidth*(self: SSD1306I2C; text: string; size=1): int =  # [+]
proc textWidth*(self: SH1106I2C; text: string; size=1): int =  # [~] MOD 9
  ## Width in pixels of *text* on the display (the last char has no trailing space).  # [+]
  if text.len == 0: return 0  # [+]
  result = (text.len*(self.xSizeFont+1) - 1)*size  # [+]

# [~] proc centerXText*(self: SSD1306I2C; text: string; size=1): int =  # [+]
proc centerXText*(self: SH1106I2C; text: string; size=1): int =  # [~] MOD 9
  ## X position that centers *text* horizontally (rotation included).  # [+]
  result = (self.width - self.textWidth(text, size)) div 2  # [+]
# <<< MOD 2

# >>> MOD 3: centratura con MOD 2 e parametro size (default 1 = come prima)
# [~] proc centerText*(self: SSD1306I2C; text: string; y: int; color=1, charType="std") =
# [~]   let
# [~]     dispCenter = (self.fbWidth/2)-1
# [~]     lenText = len(text)*5
# [~]     setX: int = int(dispCenter - (lenText / 2))-2
# [~]   self.text(text, setX, y, color, charType=charType, direct=true)
# [~] proc centerText*(self: SSD1306I2C; text: string; y: int; color=1, charType="std"; size=1) =  # [~]
proc centerText*(self: SH1106I2C; text: string; y: int; color=1, charType="std"; size=1) =  # [~] MOD 9
  ## Write *text* centered horizontally at height *y* and show it.  # [+]
  self.loadChars(charType)  # [+] serve xSizeFont giusto per la misura
  self.text(text, self.centerXText(text, size), y, color, charType=charType, size=size, direct=true)  # [~]
  self.show()
# <<< MOD 3

# [~] proc shiftTextDx*(self: SSD1306I2C; text: string; x, y: int; speed=2, hidden=false, charType="std") =
proc shiftTextDx*(self: SH1106I2C; text: string; x, y: int; speed=2, hidden=false, charType="std") =  # [~] MOD 9
  ## Move *text* from *x* to the right edge of the display.  # [+]
  # >>> MOD 4: - BUG il testo arrivava a "step" invece che a "x + ...": con x diverso da 0
  #              l'ultimo fotogramma saltava indietro.
  #            - fine corsa = bordo destro vero (prima 110 - len*5 fisso, giusto solo per
  #              certe lunghezze su un 128 di larghezza).
  #            - BUG: il font non veniva caricato (direct=false), quindi con charType="test"
  #              usava quello rimasto dall'ultima text().
  #            - speed <= 0 bloccava il programma (countup con passo 0).
  # [~] let step = int(110-(len(text)*5))
  # [~] for i in countup(0, step, speed):
  # [~]   self.text(text, i+x, y, charType=charType, color=1, direct=false)
  # [~]   self.show()
  # [~]   self.text(text, i+x, y, charType=charType, color=0, direct=false)
  # [~] self.text(text, step, y, charType=charType, color=1, direct=false)
  # [~] self.show()
  # [~] if hidden == true:
  # [~]   self.text(text, step, y, charType=charType, color=0, direct=false)
  # [~]   self.show()
  self.loadChars(charType)  # [+]
  let xEnd = self.width - self.textWidth(text)  # [~] ultima x con la scritta tutta dentro
  for i in countup(x, xEnd, max(speed, 1)):  # [~]
    self.text(text, i, y, charType=charType, color=1, direct=false)  # [~]
    self.show()
    self.text(text, i, y, charType=charType, color=0, direct=false)  # [~]
  self.text(text, xEnd, y, charType=charType, color=1, direct=false)  # [~]
  self.show()
  if hidden == true:
    self.text(text, xEnd, y, charType=charType, color=0, direct=false)  # [~]
    self.show()
  # <<< MOD 4

# [~] proc shiftTextSx*(self: SSD1306I2C; text: string; x, y: int; speed=2, hidden=false, charType="std") =
proc shiftTextSx*(self: SH1106I2C; text: string; x, y: int; speed=2, hidden=false, charType="std") =  # [~] MOD 9
  ## Move *text* from *x* to the left edge of the display.  # [+]
  self.loadChars(charType)# deve tirare su (aggiornare) i font ogni volta che si invoca test
  # >>> MOD 5: speed <= 0 bloccava il programma (countdown con passo 0)
  # [~] for step in countdown(x, 0, speed):
  for step in countdown(x, 0, max(speed, 1)):  # [~]
  # <<< MOD 5
    self.text(text, step, y, 1, charType=charType, direct=false)
    self.show()
    self.text(text, step, y, 0, charType=charType, direct=false)
  self.text(text, 0, y, 1, charType=charType, direct=false)
  self.show()
  if hidden == true:
    self.text(text, 0, y, 0, charType=charType, direct=false)
    self.show()
    #print("StepDw: " & $(step+speed) )

# [~] proc crossText*(self: SSD1306I2C; text: string; y:int; speed=2, hidden=false, charType="std") =
proc crossText*(self: SH1106I2C; text: string; y:int; speed=2, hidden=false, charType="std") =  # [~] MOD 9
  ## The text enters from the left edge and exits from the right edge.  # [+]
  ## *hidden* is kept for compatibility: at the end the text is always out of the display.  # [+]
  self.loadChars(charType)# deve tirare su (aggiornare) i font ogni volta che si invoca test
  # >>> MOD 6: - BUG speed non veniva usato (passo fisso 2) e 128 era fisso.
  #            - il testo ora parte da fuori a sinistra (x negativa, prima non si poteva) e
  #              arriva fuori a destra: attraversa davvero lo schermo.
  #            - alla fine show() con la scritta cancellata: schermo pulito.
  # [~] for step in countup(0, 128, 2):
  # [~]   #print("StepUP: " & $step)
  # [~]   self.text(text, step, y, 1, charType=charType, direct=false)
  # [~]   self.show()
  # [~]   if step != 128 or hidden == true:
  # [~]     self.text(text, step, y, 0, charType=charType, direct=false)
  for step in countup(-self.textWidth(text), self.width, max(speed, 1)):  # [~]
    self.text(text, step, y, 1, charType=charType, direct=false)  # [~]
    self.show()  # [~]
    self.text(text, step, y, 0, charType=charType, direct=false)  # [~]
  self.show()  # [+]
  # <<< MOD 6

# [~] proc shiftCenterText*(self: SSD1306I2C; text: string; y: int; speed=2; charType="std") =
proc shiftCenterText*(self: SH1106I2C; text: string; y: int; speed=2; charType="std") =  # [~] MOD 9
  ## Move *text* from the left edge to the center of the display.  # [+]
  # >>> MOD 7: - BUG: mancava lo show() finale: se la distanza non era multipla di speed,
  #              la scritta restava ferma un passo prima del centro.
  #            - BUG: font non caricato (come MOD 4).
  #            - centro calcolato con MOD 2 (prima len*5 e float).
  # [~] let
  # [~]   dispCenter = (self.fbWidth/2)-1
  # [~]   lenText = len(text)*5
  # [~]   setX: int = int(dispCenter - (lenText / 2))
  # [~] for i in countUp(0, setX, speed):
  self.loadChars(charType)  # [+]
  let setX = self.centerXText(text)  # [~]
  for i in countUp(0, setX, max(speed, 1)):  # [~]
    self.text(text, i, y, 1, charType=charType, direct=false)
    self.show()
    self.text(text, i, y, 0, charType=charType, direct=false)
  self.text(text, setX, y, 1, charType=charType, direct=false)
  self.show()  # [+]
  # <<< MOD 7

# [~] proc screenSaver*(self: SSD1306I2C) =
proc screenSaver*(self: SH1106I2C) =  # [~] MOD 9
  # >>> MOD 8: tolto l'echo di debug; ora l'immagine si vede (mancava show)
  # [-] echo("scrensaver")
  self.image(x=3, y=3, color=1, nameImg="iom1")
  self.show()  # [+]
  # <<< MOD 8
