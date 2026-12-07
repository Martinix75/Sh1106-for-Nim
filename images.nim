#[ ======================= LEGENDA MODIFICHE (dic 2026) =======================
  Simboli (sempre gli stessi):
    # [+]  a fine riga ............ riga AGGIUNTA
    # [~]  a inizio riga .......... versione VECCHIA (lasciata commentata)
    # [~]  a fine riga ............ versione NUOVA
    # [-]  a inizio riga .......... riga TOLTA (lasciata commentata)
    # >>> MOD n  /  # <<< MOD n ... inizio / fine del blocco di modifica n

  Elenco modifiche:
    MOD 1  via import picostdlib e stdioInitAll() (una libreria non inizializza lo stdio)
    MOD 2  descrizione del formato delle immagini (base per le istruzioni)
    MOD 3  makeImg(): ogni immagine e' definita insieme alla sua altezza, gia' pronta in
           compilazione (prima: seq di int convertita a ogni caricamento, altezza scritta a parte)
    MOD 4  initImg: niente conversione; immagine sconosciuta -> immagine vuota + messaggio
]#

# modulo dove inserire le immagini!!! x test solo 1.
# >>> MOD 1: nella libreria non serve picostdlib; stdioInitAll() lo chiama il programma
# [-] import picostdlib/[stdio, time] #solo per test
# [-] stdioInitAll() # solo per test poi cancella
# <<< MOD 1

# >>> MOD 2: COME E' FATTA UN'IMMAGINE
#   Un'immagine e' una lista di COLONNE, da sinistra a destra: un numero per colonna.
#   In ogni numero il bit 0 e' il pixel IN ALTO, il bit 1 quello sotto, e cosi' via.
#   Altezza massima: 32 righe (uint sul Pico e' a 32 bit). Larghezza: quante colonne vuoi.
#   Esempio: una freccia 5 x 5 che punta in alto
#        colonna:  0     1     2     3     4
#        bit 0     .     .     #     .     .
#        bit 1     .     #     #     #     .
#        bit 2     #     .     #     .     #
#        bit 3     .     .     #     .     .
#        bit 4     .     .     #     .     .
#   colonna 0 = bit 2          = 0b00100 = 0x04
#   colonna 1 = bit 1          = 0b00010 = 0x02
#   colonna 2 = bit 0..4       = 0b11111 = 0x1F
#   colonna 3 = 0x02, colonna 4 = 0x04
#   ->  const freccia = makeImg([0x04'u, 0x02, 0x1F, 0x02, 0x04], rows = 5)
#   Poi si aggiunge una riga "of" in initImg (in fondo) e si usa: image(x, y, 1, nameImg="freccia")
# <<< MOD 2

type
  ImageDisplay* = object
    #byteImg*: array[0..15, uint] #nonnsi sa quanti bit quindi usa uint e no byte!!
    byteImg*:seq[uint] #nonnsi sa quanti bit quindi usa uint e no byte!!
    xSizeImg*, ySizeImg*: int

# >>> MOD 3: costruisce un'immagine IN COMPILAZIONE (si usa dentro "const"): larghezza
#            calcolata da sola (= numero di colonne), altezza scritta accanto ai dati.
#            Se l'altezza e' fuori da 1..32 il programma non compila (errore chiaro).
proc makeImg*(columns: openArray[uint]; rows: int): ImageDisplay =  # [+]
  ## Builds an image from its columns (bit 0 = top pixel). *rows* = height (1..32).  # [+]
  doAssert rows in 1..32, "makeImg: l'altezza deve essere tra 1 e 32 righe"  # [+]
  result = ImageDisplay(byteImg: @columns, xSizeImg: columns.len, ySizeImg: rows)  # [+]
# <<< MOD 3

const #qui metti le immagini...
  # >>> MOD 3 (continua): stessi dati di prima, con l'altezza accanto
  # [~] img1 = @[0x7FFF, 0x7FF8, 0x7FC0, 0x7E00, 0x7E00, 0x7E00, 0x43E0, 0x77FE, 0x6FFE, 0x43E0, 0x7E00, 0x7E00, 0x7E00, 0x7FC0, 0x7FF8, 0x7FFF]
  # [~] iom1 = @[0x7FE7, 0xFFF7, 0x7FE7, 0x0, 0x0, 0x3C0, 0xFF0, 0x1FF8, 0x3C3C, 0x781E, 0x700E,0xE007, 0xE007,0x700E,0x380E, 0x3c3C, 0x1FF8, 0xFF0,
  # [~]         0x3C0, 0x0, 0x0, 0x7FFe, 0xFFFF, 0x7FFe, 0x0, 0x0, 0x3FE, 0x7FF, 0x3FE, 0x0, 0x0, 0x7FFE, 0xFFFF, 0x7FFE]
  img1 = makeImg([0x7FFF'u, 0x7FF8, 0x7FC0, 0x7E00, 0x7E00, 0x7E00, 0x43E0, 0x77FE, 0x6FFE, 0x43E0, 0x7E00, 0x7E00,  # [~]
                  0x7E00, 0x7FC0, 0x7FF8, 0x7FFF], rows = 16)  # [~]
  iom1 = makeImg([0x7FE7'u, 0xFFF7, 0x7FE7, 0x0, 0x0, 0x3C0, 0xFF0, 0x1FF8, 0x3C3C, 0x781E, 0x700E,0xE007, 0xE007,0x700E,0x380E, 0x3c3C, 0x1FF8, 0xFF0,  # [~]
                  0x3C0, 0x0, 0x0, 0x7FFe, 0xFFFF, 0x7FFe, 0x0, 0x0, 0x3FE, 0x7FF, 0x3FE, 0x0, 0x0, 0x7FFE, 0xFFFF, 0x7FFE], rows = 16)  # [~]
  # <<< MOD 3

proc initImg*(nameImg = "img1"): ImageDisplay =
  ## Returns the requested image. Unknown names give an empty image (nothing is drawn).  # [+]
  # >>> MOD 4: niente piu' conversione int -> uint a ogni caricamento (le immagini sono gia'
  #            pronte, MOD 3); larghezza e altezza arrivano con l'immagine.
  #            Nome sconosciuto: immagine vuota (0 x 0) e un messaggio sulla seriale.
  # [~] #print("initImg....")
  # [~] var
  # [~]   ct: seq[int] #crea la sequenza dove contenere l'immagine scelta
  # [~]   xSize, ySize : int #variabili per valori x e y (dimensioni immagine)
  # [~] case nameImg #da qui selezione l'immagine
  # [~] of "img1":
  # [~]   ct = img1
  # [~]   xSize=len(img1); ySize= 16
  # [~] of "iom1":
  # [~]   ct = iom1
  # [~]   xSize=len(iom1); ySize = 16
  # [~] else:
  # [~]   print("no image!!")
  # [~] var tempArray = newSeq[uint](len(ct)) #sequanza tempoarane per conversione uint--> int
  # [~] #print("Len= " & $len(ct))
  # [~] for k in 0..<len(ct):
  # [~]   tempArray[k] = uint(ct[k]) #converti int-->uint
  # [~] #print("End: " & $tempArray)
  # [~] result = ImageDisplay(byteImg: tempArray, xSizeImg: xSize, ySizeImg: ySize)
  case nameImg  # [~] da qui selezione l'immagine
  of "img1": result = img1  # [~]
  of "iom1": result = iom1  # [~]
  else:  # [~]
    echo "initImg: immagine sconosciuta: ", nameImg  # [~]
    result = ImageDisplay()  # [~] vuota: 0 x 0
  # <<< MOD 4
