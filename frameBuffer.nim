#[
Framebuffer generic for display written in Nim.
port from framebuffer.py (Damien P. George and Tony DiCola)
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

  Elenco modifiche:
    MOD 1  import: via picostdlib, stdioInitAll(), options, strutils (il modulo ora e' puro Nim)
    MOD 2  versione 0.9.0 -> 0.10.0
    MOD 3  nuovi campi: fbOffset (byte di controllo in testa al buffer) + cache nome font/immagine
    MOD 4  prototipi aggiornati
    MOD 5  toPhys(): conversione coordinate logiche -> fisiche (rotazione) in un posto solo
    MOD 6  setPixelFb: BUG offset di 1 colonna (il pixel x=0 finiva sul byte 0x40 di controllo)
    MOD 7  getPixelFb: ora pubblica, coordinate logiche, ritorna -1 fuori schermo
    MOD 8  fillFb: BUG l'ultimo byte del buffer non veniva mai pulito + memset veloce
    MOD 9  fillRectD1: riscritta "a pagine" (8 righe per volta) = fino a 8 volte piu' veloce
    MOD 10 rectFb: BUG rotazione 1 e 3 (usava width/height non scambiati); fuori schermo -> return;
           BUG rettangolo vuoto che sborda: disegnava un lato finto sul bordo dello schermo
    MOD 11 pixel -> pixelFb pubblica: senza Option, con clipping (prima fuori schermo = crash)
    MOD 12 lineFb: BUG linee ripide (sommava sX alla Y!), aritmetica intera, orizz./vert. veloci
    MOD 13 circleFb: algoritmo di Bresenham (midpoint) corretto + parametro fill
    MOD 14 textFb: BUG righe multiple sovrapposte, BUG swap larghezza/altezza, tolta la
           "stima" dotCharMax che tagliava il testo in base a fbWidth (il clipping lo fa gia')
    MOD 15 loadCharsFb / loadImageFb: cache, ricarica solo se cambia il nome
    MOD 16 drawChar: caratteri fuori tabella (es. 'è') non mandano piu' in crash + via veloce
    MOD 17 drawImage: clipping invece di "se esce, metti x=1"
    MOD 18 widthFb / heightFb: dimensioni logiche (tengono conto della rotazione)
    MOD 19 font e immagini "personali" definiti nel PROPRIO programma (senza toccare la
           libreria): textFb(..., font = mioFont) e imageFb(..., img = miaImmagine).
           Retrocompatibile: le versioni con charType / nameImg restano identiche.
]#

## Module for writing on the buffer characters, geometric shapes and drawings.

# >>> MOD 1: il framebuffer e' solo memoria: non gli serve picostdlib. stdioInitAll() a livello
#            di modulo e' un effetto collaterale che una libreria non deve avere (lo fa il main).
#            options e strutils non servono piu' (MOD 11 e MOD 14). Bonus: ora compila anche su PC.
# [-] import picostdlib/[stdio, gpio, time, i2c] #solo in test
# [-] import std/[options]
# [-] from strutils import split
# <<< MOD 1
import font5x8
import images
export font5x8, images  # [+] MOD 19: FontData, setChar, makeImg, ImageDisplay arrivano a chi importa ssd1306

# >>> MOD 2: versione
# [~] const frameBufferVer* = "0.9.0" #cambio nomi per compatttibilità
const frameBufferVer* = "0.10.0"  # [~]
# <<< MOD 2
# >>> MOD 1 (continua)
# [-] stdioInitAll()
# <<< MOD 1
type
  Framebuffer* = ref object of RootObj
    fbWidth*, fbHeight*, fbStride*: int #per ora metto tutti i membi acessibili(pubblici poi vediamo s eprivatizzare)
    # >>> MOD 3: fbOffset = indice del primo byte di pixel dentro fbBuff.
    #            ssd1306 tiene in fbBuff[0] il byte di controllo 0x40, quindi fbOffset = 1.
    #            Prima il +1 era "nascosto" solo in fillRectD1, mentre setPixelFb non lo aveva.
    fbOffset*: int  # [+]
    # <<< MOD 3
    xSizeFont*, ySizeFont*: int
    xSizeImg*, ySizeImg*: int #memorizza la grandezza dell'immagine.
    fbRotation*: uint8
    fbBuff*: seq[byte]
    fbFont*: array[0..95, array[0..4, byte]]
    #fbImg*: array[0..15, uint] #vediamo se ba bene!!!! usare uint no byte senno niente numeri >255!!!
    fbImg*: seq[uint] #vediamo se ba bene!!!! usare uint no byte senno niente numeri >255!!!
    #fbFontName: string
    # >>> MOD 3 (continua): cache, per non ricaricare/riconvertire font e immagini a ogni chiamata
    fbFontName: string  # [+]
    fbImgName: string  # [+]
    # <<< MOD 3

# ---------- INIZIO Prototipi Procedure Private ----------
# >>> MOD 4: prototipi aggiornati
proc toPhys(self: Framebuffer; x, y: int): tuple[x, y: int] {.inline.}  # [+]
proc setPixelFb(self: Framebuffer; x, y, color: int)
# [-] proc getPixelFb(self: Framebuffer; x, y: int): uint8
proc fillRectD1(self: Framebuffer; x ,y ,width, height, color: int)
proc fillRect(self: Framebuffer; x, y, width, height, color: int)
# [-] proc pixel(self: Framebuffer; x, y: int; color=none(int)): Option[uint8]
proc drawChar(self: Framebuffer; dcChar: char; x, y, color, txHeight: int; size=1)
proc drawImage(self: Framebuffer; xPos, yPos, color: int)
proc drawImgData(self: Framebuffer; columns: openArray[uint]; width, height, xPos, yPos, color: int)  # [+] MOD 19
proc fillFb(self: Framebuffer; color: int)
# ---------- FINE Prototipi Procedure Private ------------
# ---------- INIZIO Prototipi Procedure Pubbliche --------
proc widthFb*(self: Framebuffer): int  # [+]
proc heightFb*(self: Framebuffer): int  # [+]
proc pixelFb*(self: Framebuffer; x, y, color: int)  # [+]
proc getPixelFb*(self: Framebuffer; x, y: int): int  # [+]
proc clearFb*(self: Framebuffer; color=0)
proc rectFb*(self: Framebuffer; x ,y, width, height, color: int, fill=false)
proc lineFb*(self: Framebuffer, xStr, yStr, xEnd, yEnd, color: int)
proc hlineFb*(self: Framebuffer; x, y, width, color: int)
proc vlineFb*(self: Framebuffer; x, y, height, color: int)
# [~] proc circleFb*(self: Framebuffer; xCenter, yCenter, radius, color: int)
proc circleFb*(self: Framebuffer; xCenter, yCenter, radius, color: int; fill=false)  # [~]
proc textFb*(self: Framebuffer; text: string; x, y, color: int; charType="std"; size=1, direct=true)
proc textFb*(self: Framebuffer; text: string; x, y, color: int; font: FontData; size=1)  # [+] MOD 19
proc loadCharsFb*(self: Framebuffer; charType="std") #: tuple[sizeW, sizeH: int]
proc loadImageFb*(self: Framebuffer; nameImg = "img1")
proc imageFb*(self: Framebuffer; x, y, color: int; nameImg="img1"; direct=true)
proc imageFb*(self: Framebuffer; x, y, color: int; img: ImageDisplay)  # [+] MOD 19
# <<< MOD 4
# ---------- FINE Prototipi Procedure Pubbliche --------

# >>> MOD 8 (continua): memset della libreria C (newlib sul Pico, libc sul PC)
proc cMemset(dest: pointer; c: cint; n: csize_t) {.importc: "memset", header: "<string.h>".}  # [+]
# <<< MOD 8

# >>> MOD 5: UN solo posto dove si converte (x, y) logico -> (x, y) fisico sul display.
#            Prima la stessa logica era copiata in pixel() e (sbagliata) in rectFb().
#            rotazione 1 = 90 gradi, 2 = 180 gradi, 3 = 270 gradi.
proc toPhys(self: Framebuffer; x, y: int): tuple[x, y: int] {.inline.} =  # [+]
  case self.fbRotation  # [+]
  of 1: result = (self.fbWidth-1-y, x)  # [+]
  of 2: result = (self.fbWidth-1-x, self.fbHeight-1-y)  # [+]
  of 3: result = (y, self.fbHeight-1-x)  # [+]
  else: result = (x, y)  # [+]
# <<< MOD 5

# >>> MOD 18: dimensioni "logiche" (quelle che vede chi disegna): con rotazione 1 o 3
#             larghezza e altezza si scambiano. Servono a text, utils, centrature...
proc widthFb*(self: Framebuffer): int =  # [+]
  ## Width in pixels as seen by the drawing procedures (rotation included).  # [+]
  result = if self.fbRotation in {1'u8, 3'u8}: self.fbHeight else: self.fbWidth  # [+]

proc heightFb*(self: Framebuffer): int =  # [+]
  ## Height in pixels as seen by the drawing procedures (rotation included).  # [+]
  result = if self.fbRotation in {1'u8, 3'u8}: self.fbWidth else: self.fbHeight  # [+]
# <<< MOD 18

proc setPixelFb(self: Framebuffer; x, y, color: int) = #ok!
  # >>> MOD 6: BUG. Qui mancava l'offset del byte di controllo (fillRectD1 invece lo aveva):
  #            i pixel singoli (linee, cerchi, immagini) finivano una colonna a sinistra
  #            rispetto a testo/rettangoli, e con x=0 si scriveva sopra il byte 0x40 o
  #            sull'ultima colonna della pagina precedente. Ora maschera a 8 bit pulita
  #            (prima uint8(not(...)) su un int negativo).
  # [~] let index = (y shr 3)*self.fbStride+x
  # [~] let offset = y and 0x07
  # [~] var h: uint8
  # [~] if color != 0:
  # [~]   h = uint8(color shl offset)
  # [~] self.fbBuff[index] = (self.fbBuff[index] and uint8(not(0x01 shl offset))) or h
  let index = self.fbOffset + (y shr 3)*self.fbStride + x  # [~]
  let mask = 1'u8 shl (y and 0x07)  # [~]
  if color != 0:  # [~]
    self.fbBuff[index] = self.fbBuff[index] or mask  # [~]
  else:  # [~]
    self.fbBuff[index] = self.fbBuff[index] and not mask  # [~]
  # <<< MOD 6

# >>> MOD 7: getPixelFb diventa pubblica e lavora in coordinate logiche (con rotazione).
#            Ritorna 1 = acceso, 0 = spento, -1 = fuori dal display (prima: IndexDefect).
# [~] proc getPixelFb(self: Framebuffer; x, y: int): uint8 = #credo uint8, per ora auto..
# [~]   let index = (y shr 3)*self.fbStride+x
# [~]   let offset = y and 0x07
# [~]   result = (self.fbBuff[index] shr offset) and 0x01
proc getPixelFb*(self: Framebuffer; x, y: int): int =  # [~]
  ## Read a pixel: returns 1 (on), 0 (off) or -1 if (x, y) is outside the display.  # [~]
  let p = self.toPhys(x, y)  # [~]
  if p.x < 0 or p.x >= self.fbWidth or p.y < 0 or p.y >= self.fbHeight:  # [~]
    return -1  # [~]
  let index = self.fbOffset + (p.y shr 3)*self.fbStride + p.x  # [~]
  result = int((self.fbBuff[index] shr (p.y and 0x07)) and 0x01)  # [~]
# <<< MOD 7

proc fillFb(self: Framebuffer; color: int) = #ok!
  # >>> MOD 8: BUG il ciclo andava da 1 a len-2: l'ultimo byte (colonna 127 dell'ultima pagina)
  #            non veniva mai pulito. Ora parte da fbOffset fino alla fine, con memset
  #            (della libreria C, molto piu' veloce di un ciclo con i controlli sugli indici).
  # [~] var fill: uint8
  # [~] if color == 1:
  # [~]   fill = 0xFF
  # [~] else:
  # [~]   fill = 0x00
  # [~] for indx in countup(1, len(self.fbBuff)-2):
  # [~]   #print("Fill: " & $fill)
  # [~]   self.fbBuff[indx] = fill
  # [~] #print("FbBuffer: " & $self.fbBuff & "Elenemt = " & $self.fbBuff.len)
  let fill = if color != 0: 0xFF else: 0x00  # [~]
  let nBytes = len(self.fbBuff) - self.fbOffset  # [~]
  if nBytes > 0:  # [~]
    cMemset(self.fbBuff[self.fbOffset].addr, cint(fill), csize_t(nBytes))  # [~]
  # <<< MOD 8

proc fillRectD1(self: Framebuffer; x ,y ,width, height, color: int) = #ok!
  # >>> MOD 9: prima lavorava una riga di pixel per volta (per un rettangolo alto 64
  #            = 64 passate su ogni colonna). Ora lavora per PAGINA (8 righe = 1 byte):
  #            per ogni pagina toccata calcola la maschera dei bit e la applica alle colonne.
  #            Al massimo 8 volte meno accessi al buffer. Usa fbOffset (prima +1 fisso).
  #            Coordinate fisiche e gia' "ritagliate" (ci pensa rectFb).
  # [~] var
  # [~]   frY = y
  # [~]   frHeight = height
  # [~]   index: int
  # [~]   offset: int
  # [~]   h: uint8
  # [~] while frHeight > 0:
  # [~]   index = (frY shr 3)*self.fbStride+x
  # [~]   offset = frY and 0x07
  # [~]   if color != 0:
  # [~]     h = uint8(color shl offset)
  # [~]   for j in countup(1, width):
  # [~]     self.fbBuff[index+j] = (self.fbBuff[index+j] and byte(not(0x01 shl offset))) or h
  # [~]   frY += 1
  # [~]   frHeight -= 1
  var frY = y  # [~]
  let yStop = y + height  # [~] prima riga NON da disegnare
  while frY < yStop:  # [~]
    let bitStart = frY and 0x07  # [~]
    let bitEnd = min(8, bitStart + (yStop - frY))  # [~] primo bit NON da toccare
    let mask = uint8((0xFF shl bitStart) and (0xFF shr (8 - bitEnd)))  # [~]
    let index = self.fbOffset + (frY shr 3)*self.fbStride + x  # [~]
    if color != 0:  # [~]
      for i in index ..< index+width:  # [~]
        self.fbBuff[i] = self.fbBuff[i] or mask  # [~]
    else:  # [~]
      for i in index ..< index+width:  # [~]
        self.fbBuff[i] = self.fbBuff[i] and not mask  # [~]
    frY += bitEnd - bitStart  # [~]
  # <<< MOD 9

proc fillRect(self: Framebuffer; x, y, width, height, color: int) =
  self.rectFb(x=x, y=y, width=width, height=height, color=color, fill=true)

proc rectFb*(self: Framebuffer; x ,y, width, height, color: int, fill=false) = #ok!
  ## Draw a rectangle on the display with the coordinates indicated.
  ##
  runnableExamples:
    rect()
  ## **Parameters:**
  ## - *x*: initial point on the axis of the X of the rectangle.
  ## - *y*: initial point on the axis of the Y of the rectangle.
  ## - *width:* length of the segment on the X axis.
  ## - *height:* length of the segment on the Y axis.
  ## - *color:* if color = 1 lights the pixels, if color = 0 turns off the pixels.
  ## - *fill:* if *false* does not color the rectangle, if *true* it fills it
  # >>> MOD 10 (bis): BUG (ereditato da framebuf.py): il rettangolo VUOTO che usciva in parte
  #                  dal display disegnava i lati sulle coordinate gia' ritagliate, cioe' un
  #                  lato "finto" lungo il bordo dello schermo. Ora i 4 lati sono 4 linee
  #                  piene, ognuna ritagliata per conto suo (e la rotazione la gestiscono loro).
  if fill == false:  # [+]
    if width < 1 or height < 1:  # [+]
      return  # [+]
    self.rectFb(x=x, y=y, width=width, height=1, color=color, fill=true)  # [+] lato sopra
    self.rectFb(x=x, y=y+height-1, width=width, height=1, color=color, fill=true)  # [+] lato sotto
    self.rectFb(x=x, y=y, width=1, height=height, color=color, fill=true)  # [+] lato sinistro
    self.rectFb(x=x+width-1, y=y, width=1, height=height, color=color, fill=true)  # [+] lato destro
    return  # [+]
  # <<< MOD 10 (bis)
  var #!! dove ce x e y forse ma messo rX ed rY
    rX = x
    rY = y
    rWidth = width
    rHeight = height
  # >>> MOD 10: BUG rotazione 1 e 3. Dopo lo scambio larghezza/altezza il codice usava ancora
  #             width/height ORIGINALI (nei calcoli, nel controllo e in xEnd/yEnd): rettangoli
  #             spostati o tagliati. E fuori schermo stampava "errore" ma continuava: crash.
  if self.fbRotation == 1:
    rX = y; rY = x
    rWidth = height; rHeight = width
    # [~] rX = self.fbWidth-rX-width
    rX = self.fbWidth-rX-rWidth  # [~]
  elif self.fbRotation == 2:
    rX = self.fbWidth-rX-width
    rY = self.fbHeight-rY-height
  elif self.fbRotation == 3:
    rX= y; rY = x
    rWidth = height; rHeight = width
    # [~] rY = self.fbHeight-rY-height
    rY = self.fbHeight-rY-rHeight  # [~]
  # [~] if width < 1 or height < 1 or (rX+width) <= 0 or (rY+height) <= 0 or rY >= self.fbHeight or rX >= self.fbWidth:
  # [~]   echo("errore... fors eun raise!")
  # [~] let xEnd = min(self.fbWidth-1, rX+width-1)
  # [~] let yEnd = min(self.fbHeight-1, rY+height-1)
  if rWidth < 1 or rHeight < 1 or (rX+rWidth) <= 0 or (rY+rHeight) <= 0 or rY >= self.fbHeight or rX >= self.fbWidth:  # [~]
    return  # [~] tutto fuori dal display: non c'e' niente da disegnare (come in framebuf.py)
  let xEnd = min(self.fbWidth-1, rX+rWidth-1)  # [~]
  let yEnd = min(self.fbHeight-1, rY+rHeight-1)  # [~]
  # <<< MOD 10
  rX = max(rX, 0)
  rY = max(rY, 0)
  # >>> MOD 10 (bis, continua): qui ormai si arriva solo con fill = true
  # [~] if fill == true:
  # [~]   self.fillRectD1(x=rX ,y=rY ,width=xEnd-rX+1, height=yEnd-rY+1, color=color) #buona x hline
  # [~] elif fill == false:
  # [~]   self.fillRectD1(x=rX ,y=rY ,width=xEnd-rX+1, height=1, color=color) #ok!!
  # [~]   self.fillRectD1(x=rX ,y=rY ,width=1, height=yEnd-rY+1, color=color) #sembra non vada!!
  # [~]   self.fillRectD1(x=rX ,y=yEnd ,width=xEnd-rX+1, height=1, color=color) #ok!!
  # [~]   self.fillRectD1(x=xEnd ,y=rY ,width=1, height=yEnd-rY+1, color=color)# non va!!
  self.fillRectD1(x=rX ,y=rY ,width=xEnd-rX+1, height=yEnd-rY+1, color=color)  # [~]
  # <<< MOD 10 (bis)

# >>> MOD 11: pixel() usava Option sia per leggere che per scrivere (lento: ogni pixel di
#             linee e cerchi creava un Option) e fuori schermo stampava ma scriveva lo stesso
#             -> IndexDefect o memoria sporcata. Ora: pixelFb (scrive, pubblica) e getPixelFb
#             (legge, MOD 7). Fuori dal display il punto viene semplicemente ignorato.
# [~] proc pixel(self: Framebuffer; x, y: int; color=none(int)): Option[uint8] =
# [~]   var
# [~]     pX = x
# [~]     pY = y
# [~]   if self.fbRotation == 1:
# [~]     pX = y; pY = x
# [~]     pX = self.fbWidth-pX-1
# [~]   elif self.fbRotation == 2:
# [~]     pX = self.fbWidth-pX-1
# [~]     pY = self.fbHeight-pY-1
# [~]   elif self.fbRotation == 3:
# [~]     pX = y; pY = x
# [~]     pY = self.fbHeight-pY-1
# [~]   if pX < 0 or pX >= self.fbWidth or pY < 0 or pY >= self.fbHeight:
# [~]     echo "errore, ma dovrebbe torbnare NONE"
# [~]   if isNone(color):
# [~]     result = some(self.getPixelFb(x=pX, y=pY))
# [~]   else:
# [~]     self.setPixelFb(x=pX, y=pY, color=color.get())
# [~]     result = none(uint8)
proc pixelFb*(self: Framebuffer; x, y, color: int) =  # [~]
  ## Light (color=1) or turn off (color=0) a single pixel.  # [~]
  ## Points outside the display are ignored.  # [~]
  let p = self.toPhys(x, y)  # [~]
  if p.x < 0 or p.x >= self.fbWidth or p.y < 0 or p.y >= self.fbHeight:  # [~]
    return  # [~]
  self.setPixelFb(x=p.x, y=p.y, color=color)  # [~]
# <<< MOD 11

proc hlineFb*(self: Framebuffer; x, y, width, color: int) = #ok!
  ## Trace a simple horizontal line.
  ##
  runnableExamples:
    hline(x=5, y=35, width=18, color=1)
  ## **Parameters:**
  ## - *x:* initial point on the axis of the X of the line.
  ## - *y:* initial point on the axis of the Y of the line.
  ## - *width:* length of the segment on the X axis.
  ## - *color:* if color = 1 lights the pixels, if color = 0 turns off the pixels.
  self.rectFb(x=x ,y=y, width=width, height=1, color=color, fill=true)

proc vlineFb*(self: Framebuffer; x, y, height, color: int) = #ok!
  ## Trace a simple vertical line.
  ##
  runnableExamples:
    vline(x=5, y=35, height=18, color=1)
  ## **Parameters:**
  ## - *x:* initial point on the axis of the X of the line.
  ## - *y:* initial point on the axis of the Y of the line.
  ## - *height:* length of the segment on the Y axis.
  ## - *color:* if color = 1 lights the pixels, if color = 0 turns off the pixels.
  self.rectFb(x=x ,y=y, width=1, height=height, color=color, fill=true)

proc lineFb*(self: Framebuffer, xStr, yStr, xEnd, yEnd, color: int) = #ok!
  ## Trace a line that can go in all directions
  ##
  runnableExamples:
    line()
  ## **Parameters:**
  ## - *xStr:* initial point on the axis of the X of the line.
  ## - *yStr:* initial point on the axis of the Y of the line.
  ## - *xEnd:* final point on the axis of the X of the line.
  ## - *yEnd:* final point on the axis of the Y of the line.
  ## - *height:* length of the segment on the Y axis.
  ## - *color:* if color = 1 lights the pixels, if color = 0 turns off the pixels.
  # >>> MOD 12: BUG nel ramo delle linee "ripide" (dY >= dX): faceva lYzero += sX invece di
  #             lXzero += sX, quindi la X non cambiava mai e la Y saltava: linee sbagliate.
  #             Poi: err intero invece di float (l'RP2040 non ha FPU, i float sono emulati
  #             in software = lenti) e linee orizzontali/verticali passate a hline/vline.
  var
    lXzero = xStr
    lYzero = yStr
    lXone = xEnd
    lYone = yEnd
    # [~] err: float
    err: int  # [~]
  let
    dX = abs(lXone-lXzero)
    dY = abs(lYone-lYzero)
    sX = if xStr > xEnd: -1 else: 1
    sY = if yStr > yEnd: -1 else: 1
  if dY == 0:  # [+] orizzontale: usa la via veloce a pagine
    self.hlineFb(x=min(lXzero, lXone), y=lYzero, width=dX+1, color=color)  # [+]
    return  # [+]
  if dX == 0:  # [+] verticale: idem
    self.vlineFb(x=lXzero, y=min(lYzero, lYone), height=dY+1, color=color)  # [+]
    return  # [+]
  if dX > dY:
    # [~] err = float(dX) / 2.0
    err = dX div 2  # [~]
    while lXzero != lXone:
      # [~] discard self.pixel(x=lXzero, y=lYzero,color=some(color))
      # [~] err -= float(dY)
      self.pixelFb(x=lXzero, y=lYzero, color=color)  # [~]
      err -= dY  # [~]
      if err < 0:
        lYzero += sY
        # [~] err  += float(dX)
        err += dX  # [~]
      lXzero += sX
  else:
    # [~] err = float(dY)/2.0
    err = dY div 2  # [~]
    while lYzero != lYone:
      # [~] discard self.pixel(x=lXzero, y=lYzero,color=some(color))
      # [~] err -= float(dX)
      self.pixelFb(x=lXzero, y=lYzero, color=color)  # [~]
      err -= dX  # [~]
      if err < 0:
        # [~] lYzero += sX
        # [~] err += float(dY)
        lXzero += sX  # [~] <-- era QUESTO il bug
        err += dY  # [~]
      lYzero += sY
  # [~] discard self.pixel(x=lXzero, y=lYzero,color=some(color))
  self.pixelFb(x=lXzero, y=lYzero, color=color)  # [~]
  # <<< MOD 12

# [~] proc circleFb*(self: Framebuffer; xCenter, yCenter, radius, color: int) =
proc circleFb*(self: Framebuffer; xCenter, yCenter, radius, color: int; fill=false) =  # [~]
  ## Draw a circle in the coordinates indicated and with the indicated radius.
  ##
  runnableExamples:
    circle(xCenter=110, yCenter=20, radius=12, color=1)
  ## **Parameters:**
  ## - *xCenter:* position of the Center on the Axis X.
  ## - *yCenter:* position of the Center on the Axis Y.
  ## - *radius:* defines the circle radius
  ## - *color:* if color = 1 lights the pixels, if color = 0 turns off the pixels.
  ## - *fill:* if *true* the circle is filled (default *false*: outline only).  # [+]
  # >>> MOD 13: l'algoritmo di framebuf.py parte da x = radius-1 e corregge l'errore in
  #             modo approssimato: cerchio piu' piccolo di 1 pixel e "squadrato" sulle
  #             diagonali. Ora e' il classico midpoint di Bresenham (quello di Adafruit GFX):
  #             raggio esatto, simmetrico, solo interi. Con fill=true disegna linee verticali
  #             (via veloce a pagine) invece di punti. Fuori schermo: clipping (MOD 11).
  # [~] var
  # [~]   x = radius-1
  # [~]   dX = 1
  # [~]   dY = 1
  # [~]   y = 0
  # [~]   err = dX-(radius shl 1)
  # [~] while x >= y:
  # [~]   discard self.pixel(xCenter+x, yCenter+y, color=some(color))
  # [~]   discard self.pixel(xCenter+y, yCenter+x, color=some(color))
  # [~]   discard self.pixel(xCenter-y, yCenter+x, color=some(color))
  # [~]   discard self.pixel(xCenter-x, yCenter+y, color=some(color))
  # [~]   discard self.pixel(xCenter-x, yCenter-y, color=some(color))
  # [~]   discard self.pixel(xCenter-y, yCenter-x, color=some(color))
  # [~]   discard self.pixel(xCenter+y, yCenter-x, color=some(color))
  # [~]   discard self.pixel(xCenter+x, yCenter-y, color=some(color))
  # [~]   if err <= 0:
  # [~]     y += 1
  # [~]     err += dY
  # [~]     dY += 2
  # [~]   if err > 0:
  # [~]     x -= 1
  # [~]     dX += 2
  # [~]     err += dX-(radius shl 1)
  if radius < 0:  # [~]
    return  # [~]
  var  # [~]
    f = 1 - radius  # [~] errore del punto medio
    ddFx = 1  # [~]
    ddFy = -2 * radius  # [~]
    x = 0  # [~]
    y = radius  # [~]
  if fill:  # [~] colonna centrale + i 4 punti cardinali
    self.vlineFb(x=xCenter, y=yCenter-radius, height=2*radius+1, color=color)  # [~]
  else:  # [~]
    self.pixelFb(xCenter, yCenter+radius, color)  # [~]
    self.pixelFb(xCenter, yCenter-radius, color)  # [~]
    self.pixelFb(xCenter+radius, yCenter, color)  # [~]
    self.pixelFb(xCenter-radius, yCenter, color)  # [~]
  while x < y:  # [~]
    if f >= 0:  # [~]
      y -= 1  # [~]
      ddFy += 2  # [~]
      f += ddFy  # [~]
    x += 1  # [~]
    ddFx += 2  # [~]
    f += ddFx  # [~]
    if fill:  # [~]
      self.vlineFb(x=xCenter+x, y=yCenter-y, height=2*y+1, color=color)  # [~]
      self.vlineFb(x=xCenter-x, y=yCenter-y, height=2*y+1, color=color)  # [~]
      self.vlineFb(x=xCenter+y, y=yCenter-x, height=2*x+1, color=color)  # [~]
      self.vlineFb(x=xCenter-y, y=yCenter-x, height=2*x+1, color=color)  # [~]
    else:  # [~]
      self.pixelFb(xCenter+x, yCenter+y, color)  # [~]
      self.pixelFb(xCenter-x, yCenter+y, color)  # [~]
      self.pixelFb(xCenter+x, yCenter-y, color)  # [~]
      self.pixelFb(xCenter-x, yCenter-y, color)  # [~]
      self.pixelFb(xCenter+y, yCenter+x, color)  # [~]
      self.pixelFb(xCenter-y, yCenter+x, color)  # [~]
      self.pixelFb(xCenter+y, yCenter-x, color)  # [~]
      self.pixelFb(xCenter-y, yCenter-x, color)  # [~]
  # <<< MOD 13

proc clearFb*(self: Framebuffer; color=0) =
  ## Delete all drawings and characters on the display.
  ##
  runnableExamples:
    clear()
  ## **Parameters:**
  self.fillFb(color=color)

proc textFb*(self: Framebuffer; text: string; x, y, color: int; charType="std"; size=1; direct=true) =
  ## Print a string on the display in the indicated position.
  ##
  runnableExamples:
    text(text="Hello", x=35, y=17, color=1)
  ## **Parameters:**
  ## - *text:* string to print on the display.
  ## - *x:* initial point on the axis of the X of the text.
  ## - *y:* initial point on the axis of the Y of the text.
  ## - *color:* if color = 1 lights the pixels, if color = 0 turns off the pixels.
  ## - *charType:* choose the type of character you want to use.
  ## - *size:* choose the size with which to multiply the character (only integers).
  ## - *direct:* for internal use of the library.
  # >>> MOD 14: tre BUG + semplificazione:
  #   1) "\n": tY veniva incrementato ma si disegnava sempre a y -> righe una sopra l'altra.
  #   2) fraWidth=fraHeight; fraHeight=fraWidth NON scambia (diventano uguali): con
  #      rotazione 1/3 il clipping era sbagliato. Ora si usano widthFb/heightFb (MOD 18).
  #   3) dotCharMax = ((fbWidth/8)+5)*5 era una "stima" che accorciava la stringa in base
  #      a fbWidth e a 5 pixel per carattere (ma ogni carattere ne occupa 6, e con size>1
  #      molti di piu'): e' la causa dei guai con la grandezza schermo. Tolta: ogni
  #      carattere viene gia' controllato uno per uno e quello sul bordo viene ritagliato.
  #   Inoltre: niente split() (alloca una seq di stringhe a ogni chiamata) e niente float.
  # [~] let
  # [~]
  # [~]   #self.fbRatioSize = 3#int(1.25*float(setxy.sizeW))
  # [~]   dotCharMax = int(((self.fbWidth/8)+5)*5) #calcola i punti massimi utilizzabili dai caratteri (tile per lo schift x)
  # [~]   #ratioSize = int(1.25*float(self.xSizeFont))
  # [~] var
  # [~]   fraWidth = self.fbWidth
  # [~]   fraHeight = self.fbHeight
  # [~]   xChar: int
  # [~]   #self.xSizeFont, txHeight: int
  # [~]   txHeight: int
  # [~]   tY = y
  # [~]   tText = text
  # [~] if direct == true:
  # [~]   self.loadCharsFb(charType)# deve tirare su (aggiornare) i font ogni volta che si invoca test
  # [~] while (len(tText)*5)+int(float(x)*0.9) >= dotCharMax+1: #(1/ratioSize)) >= dotCharMax+1: #x deve valere x*0.8 altrimenti calcola sballato
  # [~]   #print(tText)
  # [~]   tText = tText[0..^2]
  # [~]   if len(tText) == 0:
  # [~]     break
  # [~]
  # [~] if self.fbRotation in [uint8(1), uint8(3)] == true:
  # [~]   fraWidth=fraHeight; fraHeight=fraWidth
  # [~] for chunk in tText.split('\n'):
  # [~]   #self.xSizeFont = setxy.sizeW
  # [~]   txHeight = self.ySizeFont
  # [~]   for index, charFor in pairs(chunk):
  # [~]     xChar = x+(index*(int(self.xSizeFont+1)))*size
  # [~]     if xChar+(self.xSizeFont*size) > 0 and xChar < int(fraWidth) and y+(txHeight*size) > 0 and y < int(fraHeight):
  # [~]       self.drawChar(dcChar=charFor, x=xChar, y=y, color=color, txHeight=txHeight, size=size)
  # [~]   tY += txHeight*size
  if direct == true:  # [~]
    self.loadCharsFb(charType)  # [~] con la cache (MOD 15) se il font e' gia' quello non costa nulla
  let  # [~]
    fraWidth = self.widthFb()  # [~]
    fraHeight = self.heightFb()  # [~]
    txHeight = self.ySizeFont  # [~]
    stepX = (self.xSizeFont+1)*size  # [~] carattere + 1 colonna di spazio
    charW = self.xSizeFont*size  # [~]
    charH = txHeight*size  # [~]
  var  # [~]
    tY = y  # [~]
    column = 0  # [~] posizione del carattere nella riga corrente
  for charFor in text:  # [~]
    if charFor == '\n':  # [~] a capo: riga sotto, si riparte da x
      tY += charH  # [~]
      column = 0  # [~]
      continue  # [~]
    let xChar = x + column*stepX  # [~]
    column += 1  # [~]
    if xChar+charW > 0 and xChar < fraWidth and tY+charH > 0 and tY < fraHeight:  # [~]
      self.drawChar(dcChar=charFor, x=xChar, y=tY, color=color, txHeight=txHeight, size=size)  # [~]
  # <<< MOD 14

proc imageFb*(self: Framebuffer; x, y, color: int; nameImg="img1"; direct=true) =
  self.loadImageFb(nameImg=nameImg)
  self.drawImage(xPos=x, yPos=y, color=color)

# >>> MOD 19: font e immagini definiti nel programma di chi usa la libreria.
#   Sono procedure NUOVE con lo stesso nome (overload): Nim sceglie quella giusta dai parametri.
#   - con charType="..." / nameImg="..." (o senza) -> le versioni di prima, invariate;
#   - con font=... / img=...                       -> queste.
#   Il font personale non tocca la cache dei font per nome: dopo, un text() normale
#   ricarica da solo il suo font ("std" o quello indicato).
proc textFb*(self: Framebuffer; text: string; x, y, color: int; font: FontData; size=1) =  # [+]
  ## Print a string with a font defined in your own program (see FontData / setChar).  # [+]
  ##  # [+]
  ## Example: `d.text("Ciao", 0, 0, 1, font = mioFont)`  # [+]
  self.fbFont = font  # [+]
  self.xSizeFont = 5  # [+]
  self.ySizeFont = 8  # [+]
  self.fbFontName = ""  # [+] "nessun font con nome": il prossimo text(charType=...) lo ricarica
  self.textFb(text=text, x=x, y=y, color=color, size=size, direct=false)  # [+]

proc imageFb*(self: Framebuffer; x, y, color: int; img: ImageDisplay) =  # [+]
  ## Draw an image defined in your own program with makeImg (the library is not touched).  # [+]
  ##  # [+]
  ## Example: `const cuore = makeImg([0x0C'u, 0x1E, 0x3C, 0x1E, 0x0C], rows = 5)` then  # [+]
  ## `d.image(10, 10, 1, img = cuore)`  # [+]
  self.drawImgData(img.byteImg, img.xSizeImg, img.ySizeImg, x, y, color)  # [+] niente copie
# <<< MOD 19

# ---------- Da qui parte lc conversione della classepy BitMapFont ---------------
proc loadCharsFb*(self: Framebuffer; charType="std") = #:tuple[sizeW, sizeH: int] =
  # >>> MOD 15: initChar() converte ogni volta 96x5 valori int -> byte: farlo a ogni text()
  #             (e negli utils a ogni passo dell'animazione) costa. Ora si ricarica solo se
  #             il nome del font cambia.
  if charType == self.fbFontName:  # [+]
    return  # [+] font gia' caricato
  # <<< MOD 15
  let loadFont = initChar(charType) #chiama il modulo dove è definito seix sizey e fonts
  self.fbFont = loadFont.byteChar #carica  i font
  self.xSizeFont = loadFont.xSize
  self.ySizeFont = loadFont.ySize
  self.fbFontName = charType  # [+] MOD 15
  #result = (loadFont.xSizeFont, loadFont.ySizeFont)

proc loadImageFb*(self: Framebuffer; nameImg="img1") = #carica immagine (Ver 0.8.0)
#invenbtya qualcosa del tipo se immagine = a quella vecchia non ricaricare
  # >>> MOD 15 (continua): fatto! se l'immagine e' gia' quella non si ricarica
  if nameImg == self.fbImgName:  # [+]
    return  # [+]
  # <<< MOD 15
  let loadImage = initImg(nameImg = nameImg)
  self.fbImg = loadImage.byteImg
  self.xSizeImg = loadImage.xSizeImg
  self.ySizeImg = loadImage.ySizeImg
  self.fbImgName = nameImg  # [+] MOD 15

proc drawChar(self: Framebuffer; dcChar: char; x, y, color, txHeight: int; size=1) =
  # >>> MOD 16:
  #   BUG: ord(dcChar)-32 con caratteri < 32 (es. '\t', '\r') o > 127 (es. 'è', che in UTF-8
  #        sono 2 byte > 127) usciva dalla tabella (96 caratteri) -> crash. Ora si disegna
  #        l'ultimo carattere della tabella (il "quadratino", codice 127).
  #   Indice calcolato una volta sola (prima dentro il ciclo); tolto il contatore "prova"
  #   (faceva la stessa cosa di charX).
  #   PRESTAZIONI: caso tipico (size=1, rotazione 0, carattere tutto dentro il display) =
  #   ogni colonna del font e' gia' un byte verticale come quelli del display: si scrive
  #   direttamente nel buffer (1 o 2 byte per colonna) invece di chiamare rectFb per ogni
  #   singolo pixel acceso. Altrimenti si passa dalla via generale.
  # [~] var
  # [~]   dcIndexFont: uint8
  # [~]   dcLine: byte
  # [~]   prova = 0
  # [~] for charX in 0..self.xSizeFont-1: #-1 qui ci va!!!
  # [~]   dcIndexFont = uint8(ord(dcChar)-(32))
  # [~]   dcLine = self.fbFont[dcIndexFont][prova] #(0xaa) #1010101 per test
  # [~]   for charY in 0..txHeight-1: #qui -1 non so ma per ora lo metto
  # [~]     if ((dcLine shr charY) and 0x1) == 1 :
  # [~]       self.fillRect(x=x+charX*size, y=y+charY*size, width=size, height=size, color=color)
  # [~]   if prova > 3:
  # [~]     prova = 0
  # [~]   else:
  # [~]     prova += 1
  var dcIndexFont = ord(dcChar) - 32  # [~]
  if dcIndexFont < 0 or dcIndexFont > high(self.fbFont):  # [~]
    dcIndexFont = high(self.fbFont)  # [~] carattere sconosciuto -> quadratino
  if size == 1 and self.fbRotation == 0 and txHeight == 8 and x >= 0 and y >= 0 and  # [~]
     x+self.xSizeFont <= self.fbWidth and y+8 <= self.fbHeight:  # [~]
    # via veloce: il carattere puo' stare a cavallo di 2 pagine (se y non e' multiplo di 8)
    let shift = y and 0x07  # [~]
    var index = self.fbOffset + (y shr 3)*self.fbStride + x  # [~]
    for charX in 0 ..< self.xSizeFont:  # [~]
      let dcLine = uint16(self.fbFont[dcIndexFont][charX]) shl shift  # [~]
      let lowPart = uint8(dcLine and 0xFF)  # [~] parte nella pagina di y
      let highPart = uint8(dcLine shr 8)  # [~] parte nella pagina sotto (solo se shift > 0)
      if color != 0:  # [~]
        self.fbBuff[index] = self.fbBuff[index] or lowPart  # [~]
        if highPart != 0:  # [~]
          self.fbBuff[index+self.fbStride] = self.fbBuff[index+self.fbStride] or highPart  # [~]
      else:  # [~]
        self.fbBuff[index] = self.fbBuff[index] and not lowPart  # [~]
        if highPart != 0:  # [~]
          self.fbBuff[index+self.fbStride] = self.fbBuff[index+self.fbStride] and not highPart  # [~]
      index += 1  # [~]
    return  # [~]
  for charX in 0 ..< self.xSizeFont:  # [~] via generale (rotazione, size > 1, bordi)
    let dcLine = self.fbFont[dcIndexFont][charX]  # [~]
    for charY in 0 ..< txHeight:  # [~]
      if ((dcLine shr charY) and 0x1) == 1:  # [~]
        if size == 1:  # [~]
          self.pixelFb(x=x+charX, y=y+charY, color=color)  # [~]
        else:  # [~]
          self.fillRect(x=x+charX*size, y=y+charY*size, width=size, height=size, color=color)  # [~]
  # <<< MOD 16

proc drawImage(self: Framebuffer; xPos, yPos, color: int) = #traccia immagina a display (Ver 0.8.0).
  # >>> MOD 17: prima se l'immagine usciva dal display la si spostava a x=1 / y=1 (salto
  #             improvviso; e "1" invece di "0" per via del bug di MOD 6). Ora l'immagine si
  #             disegna dove viene chiesta e la parte fuori viene ritagliata (pixelFb), come
  #             testo e figure: cosi' funziona anche con la rotazione. Tolto "cont" (debug).
  #             Colonne vuote saltate subito.
  # [~] var
  # [~]   cont= 1
  # [~]   x=xPos
  # [~]   y=yPos
  # [~] if x+self.xSizeImg > self.fbWidth or x < 1: #posiziona xmax correttamente indipendente da grandezza immagine.
  # [~]   x=1
  # [~] if y+self.ySizeImg > self.fbHeight or y < 1: #posiziona ymax correttamente indipendente da grandezza immagine.
  # [~]   y=1
  # [~] for colonneImg in 0..<self.ySizeImg: #ok valore corretto
  # [~]   for byteImg in 0..<self.xSizeImg: #ok valore corretto
  # [~]     #print($cont & ": " & "Immagine: " & $self.fbImg[byteImg])
  # [~]     cont.inc()
  # [~]     if ((self.fbImg[byteImg] shr colonneImg) and 0x01) == 1:
  # [~]       discard self.pixel(x=x+byteImg, y=y+colonneImg, color=some(color))
  # >>> MOD 19 (continua): il disegno vero passa a drawImgData, che serve a entrambe le image
  # [~] for byteImg in 0 ..< min(self.xSizeImg, len(self.fbImg)):  # una colonna dell'immagine
  # [~]   let column = self.fbImg[byteImg]
  # [~]   if column == 0:
  # [~]     continue
  # [~]   for colonneImg in 0 ..< self.ySizeImg:  # un bit = una riga
  # [~]     if ((column shr colonneImg) and 0x01) == 1:
  # [~]       self.pixelFb(x=xPos+byteImg, y=yPos+colonneImg, color=color)
  self.drawImgData(self.fbImg, self.xSizeImg, self.ySizeImg, xPos, yPos, color)  # [~]
  # <<< MOD 19
  # <<< MOD 17

# >>> MOD 19 (continua): disegna una lista di colonne (bit 0 = in alto) in (xPos, yPos)
proc drawImgData(self: Framebuffer; columns: openArray[uint]; width, height, xPos, yPos, color: int) =  # [+]
  for byteImg in 0 ..< min(width, len(columns)):  # [+] una colonna dell'immagine
    let column = columns[byteImg]  # [+]
    if column == 0:  # [+]
      continue  # [+] colonna vuota: niente da fare
    for colonneImg in 0 ..< height:  # [+] un bit = una riga
      if ((column shr colonneImg) and 0x01) == 1:  # [+]
        self.pixelFb(x=xPos+byteImg, y=yPos+colonneImg, color=color)  # [+]
# <<< MOD 19
