#[
SH1106 OLED display driver (I2C) written in Nim.

Description : Driver for monochrome OLED displays based on the SH1106 controller
              (typically the 1.3" 128x64 modules). All drawing is done in a RAM
              framebuffer (frameBuffer.nim); show() sends to the display only the
              pages (bands of 8 rows) changed since the previous show().
              Software rotation 0/90/180/270, hardware 180° flip, custom fonts and images.
Target      : Raspberry Pi Pico / Pico 2 (RP2040, RP2350)
Depends     : picostdlib >= 0.4.0; frameBuffer.nim, font5x8.nim, images.nim
Bus         : I2C (address 0x3C or 0x3D), up to 400 kHz
Datasheet   : SH1106 - 132 x 64 Dot Matrix OLED/PLED Segment/Common Driver with Controller
              (Sino Wealth)
Version     : 1.0.0
Tested      : Raspberry Pi Pico (RP2040), Nim 2.2.x, picostdlib 0.4.x, SH1106 128x64 I2C module
Author      : Martin Andrea (Martinix75)

MIT License

Copyright (c) 2025-2026 Martin Andrea (Martinix75)

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
]#

## Driver for SH1106 OLED displays (I2C) written in Nim.
## Draw with the procedures of this module, then call `show()` to update the display.

import picostdlib
import picostdlib/hardware/[i2c, gpio]
import picostdlib/pico/[time, stdio]
import std/options
import frameBuffer
export frameBuffer

const
  sh1106Ver* = "1.0.0" # for picostdlib >= 0.4.0
  setContrast = 0x81
  setNormInv = 0xA6
  setDisp = 0xAE
  setScanDir = 0xC0
  setSegRemap = 0xA0
  lowColumnAddress = 0x00
  highColumnAddress = 0x10
  setPageAddress = 0xB0
  setEntireOn = 0xA4
  setDispStartLine = 0x40
  setDispOffset = 0xD3
  setMuxRatio = 0xA8
  setDispClkDiv = 0xD5
  setDcDc = 0xAD
  setComPinCfg = 0xDA
  setPrecharge = 0xD9
  setVcomDesel = 0xDB
  setPumpVoltage = 0x30

type
  SH1106I2C* = ref object of Framebuffer
    i2c: ptr I2cInst
    lcdAdd, pagesToUpDate: uint8
    temp: array[0..1, byte]
    pages: int
    externalVcc, flip_en: bool
    delay: uint32
    colOffset: int       # first visible column in the chip RAM (132 columns, 128 visible)
    pageBuf: seq[byte]   # 0x40 control byte + one page of pixels

# ---------- Private procedures (prototypes) ----------
proc initDisplay(self: SH1106I2C)
proc writeCmd(self: SH1106I2C; cmd: byte)
proc writeCmds(self: SH1106I2C; cmds: openArray[int])
proc writeData(self: SH1106I2C)
proc markArea(self: SH1106I2C; x, y, width, height: int)
# ---------- Public procedures (prototypes) ----------
proc newSh1106*(i2c: ptr I2cInst; lcdAdd: uint8; width, height: int; externalVcc=false, rotation=0, delay=uint32(0); colOffset=2): SH1106I2C
proc flip*(self: SH1106I2C; flag=none(bool); update=true)
proc flip*(self: SH1106I2C; flag: bool; update=true)
proc registerUpDate*(self: SH1106I2C; yZero: int; yOne=none(int))
proc clear*(self:SH1106I2C, color=0)
proc powerOn*(self: SH1106I2C)
proc powerOff*(self: SH1106I2C)
proc width*(self: SH1106I2C): int
proc height*(self: SH1106I2C): int
proc pixel*(self: SH1106I2C; x, y, color: int)
proc getPixel*(self: SH1106I2C; x, y: int): int
proc hline*(self: SH1106I2C; x, y, width, color: int)
proc vline*(self: SH1106I2C; x, y, height, color: int)
proc line*(self: SH1106I2C; xZero, yZero, xOne, yOne, color: int; size=1)
proc rect*(self: SH1106I2C; x, y, width, height, color: int; fill=false)
proc circle*(self: SH1106I2C; xCenter, yCenter, radius, color: int; fill=false)
proc text*(self: SH1106I2C; text: string; x, y, color: int; charType="std"; size=1; direct=true)
proc text*(self: SH1106I2C; text: string; x, y, color: int; font: FontData; size=1)
proc show*(self: SH1106I2C; fullUpDate=false)
proc invert*(self: SH1106I2C; invert=false)
proc contrast*(self: SH1106I2C; contrast: uint8=0)
proc loadChars*(self: SH1106I2C; charType="std")
proc loadImage*(self: SH1106I2C; nameImg="img1")
proc image*(self: SH1106I2C; x, y, color: int; nameImg="img1"; direct=true)
proc image*(self: SH1106I2C; x, y, color: int; img: ImageDisplay)
# ------------------------------------------------------

proc newSh1106*(i2c: ptr I2cInst; lcdAdd: uint8; width, height: int; externalVcc=false, rotation=0, delay=uint32(0); colOffset=2): SH1106I2C =
  ## Display initiator
  ##
  runnableExamples:
    newSh1106(i2c=i2c1, lcdAdd=0x3C, width=128, height=64)
  ## **Parameters:**
  ## - *i2c* = name of the block where the display is connected (i2c0 or i2c1).
  ## - *lcdAdd* = hardware address of the display (usually 0x3C).
  ## - *width*, *height* = display size in pixels (height: multiple of 8, max 64).
  ## - *externalVcc* = true if the panel is powered by an external VCC (default false).
  ## - *rotation* = 0 normal, 1 = 90°, 2 = 180°, 3 = 270° (default 0).
  ## - *delay* = milliseconds to wait after power on (default 0).
  ## - *colOffset* = first visible column in the chip RAM (default 2; some modules want 0).
  let pagesSh = height div 8
  doAssert height mod 8 == 0 and pagesSh in 1..8, "newSh1106: height must be 8..64, multiple of 8"
  var pageBufSh = newSeq[byte](width+1)
  pageBufSh[0] = 0x40  # control byte: data follows
  result = SH1106I2C(i2c: i2c, lcdAdd: lcdAdd, externalVcc: externalVcc, pages: pagesSh,
                     pagesToUpDate: 0, delay: delay, colOffset: colOffset, pageBuf: pageBufSh,
                     flip_en: false, fbRotation: uint8(rotation and 0x03), fbStride: width,
                     fbWidth: width, fbHeight: height, fbOffset: 0,
                     fbBuff: newSeq[byte](pagesSh*width))
  result.initDisplay()

proc initDisplay(self: SH1106I2C) =
  # Full configuration (datasheet reset values) in one I2C transaction, so the display
  # always starts the same way, even after a reset of the Pico alone.
  self.writeCmds([setDisp or 0x00,
                  setDispClkDiv, 0x50,
                  setMuxRatio, self.fbHeight-1,
                  setDispOffset, 0x00,
                  setDispStartLine or 0x00,
                  setDcDc, if self.externalVcc: 0x8A else: 0x8B,
                  setSegRemap or 0x00,
                  setScanDir or 0x00,
                  setComPinCfg, if self.fbWidth > 2*self.fbHeight: 0x02 else: 0x12,
                  setContrast, 0x80,
                  setPrecharge, 0x22,
                  setVcomDesel, 0x35,
                  setPumpVoltage or 0x02,
                  setEntireOn,
                  setNormInv])
  self.clear(0)
  self.show()
  self.powerOn()

proc writeCmd(self: SH1106I2C; cmd: byte) =
  self.temp[0] = 0x80  # control byte: one command follows
  self.temp[1] = cmd
  let addrElementCmd = self.temp[0].addr
  discard writeBlocking(self.i2c, self.lcdAdd.I2cAddress, addrElementCmd,
                csize_t(self.temp.len()*sizeof(self.temp[0])), false)

proc writeCmds(self: SH1106I2C; cmds: openArray[int]) =
  ## Several commands in one I2C transaction (control byte 0x00), max 31.
  var buf: array[32, uint8]
  assert cmds.len < buf.len, "writeCmds: too many commands"
  buf[0] = 0x00
  for i, cmd in cmds:
    buf[i+1] = uint8(cmd and 0xFF)
  discard writeBlocking(self.i2c, self.lcdAdd.I2cAddress, buf[0].addr, csize_t(cmds.len+1), false)

proc writeData(self: SH1106I2C) =
  discard writeBlocking(self.i2c, self.lcdAdd.I2cAddress, self.pageBuf[0].addr,
                csize_t(self.pageBuf.len()*sizeof(self.pageBuf[0])), false)

proc flip*(self: SH1106I2C; flag=none(bool); update=true) =
  ## Rotate the display 180° in hardware. *flag* = true flipped, false normal,
  ## none = toggle. With *update* = true the screen is redrawn (needed, see datasheet).
  var
    flagFl: bool
  if isNone(flag):
    flagFl = not self.flip_en
  else:
    flagFl = flag.get()
  let
    segRemapBit = if flagFl: 0x01 else: 0x00
    comScanBit = if flagFl: 0x08 else: 0x00
  self.writeCmds([setSegRemap or segRemapBit, setScanDir or comScanBit])
  self.flip_en = flagFl
  if update == true:
    self.show(true)

proc flip*(self: SH1106I2C; flag: bool; update=true) =
  ## Same as above, but simply `oled.flip(true)` / `oled.flip(false)`.
  self.flip(some(flag), update)

proc markArea(self: SH1106I2C; x, y, width, height: int) =
  # Mark as "to be sent" the pages touched by a rectangle in LOGICAL coordinates
  # (same conversion as toPhys in the framebuffer). Outside the display: clipped.
  if width < 1 or height < 1:
    return
  var yTop, yBottom: int  # physical rows
  case self.fbRotation
  of 1: (yTop, yBottom) = (x, x+width-1)
  of 2: (yTop, yBottom) = (self.fbHeight-y-height, self.fbHeight-1-y)
  of 3: (yTop, yBottom) = (self.fbHeight-x-width, self.fbHeight-1-x)
  else: (yTop, yBottom) = (y, y+height-1)
  yTop = max(yTop, 0)
  yBottom = min(yBottom, self.fbHeight-1)
  if yTop > yBottom:
    return
  for page in (yTop shr 3) .. (yBottom shr 3):
    self.pagesToUpDate = self.pagesToUpDate or uint8(1 shl page)

proc registerUpDate*(self: SH1106I2C; yZero: int; yOne=none(int)) =
  ## Mark the rows from *yZero* to *yOne* (default: only *yZero*) to be sent by the next show().
  ## Useful after drawing directly with the framebuffer procedures (...Fb).
  let yEnd = if isNone(yOne): yZero else: yOne.get()
  let yFirst = min(yZero, yEnd)
  let yLast = max(yZero, yEnd)
  self.markArea(x=0, y=yFirst, width=self.widthFb(), height=yLast-yFirst+1)

proc clear*(self:SH1106I2C, color=0) =
  ## Clear the whole display (color=1: all pixels on). Remember show().
  self.clearFb(color=color)
  self.pagesToUpdate = uint8((1 shl self.pages) - 1)

proc powerOn*(self: SH1106I2C) =
  ## Turn on the display.
  self.writeCmd(setDisp or 0x01)
  if self.delay != 0:
    sleepMs(self.delay)

proc powerOff*(self: SH1106I2C) =
  ## Turn off the display (the RAM content is kept).
  self.writeCmd(setDisp or 0x00)

proc width*(self: SH1106I2C): int =
  ## Usable width in pixels (takes rotation into account).
  self.widthFb()

proc height*(self: SH1106I2C): int =
  ## Usable height in pixels (takes rotation into account).
  self.heightFb()

proc pixel*(self: SH1106I2C; x, y, color: int) =
  ## Light (color=1) or turn off (color=0) a single pixel.
  self.pixelFb(x=x, y=y, color=color)
  self.markArea(x=x, y=y, width=1, height=1)

proc getPixel*(self: SH1106I2C; x, y: int): int =
  ## Returns 1 (on), 0 (off) or -1 (outside the display).
  self.getPixelFb(x=x, y=y)

proc hline*(self: SH1106I2C; x, y, width, color: int) =
  ## Horizontal line.
  self.hlineFb(x=x, y=y, width=width, color=color)
  self.markArea(x=x, y=y, width=width, height=1)

proc vline*(self: SH1106I2C; x, y, height, color: int) =
  ## Vertical line.
  self.vlineFb(x=x, y=y, height=height, color=color)
  self.markArea(x=x, y=y, width=1, height=height)

proc line*(self: SH1106I2C; xZero, yZero, xOne, yOne, color: int; size=1) =
  ## Line in any direction. *size* is not used (kept for compatibility).
  self.lineFb(xStr=xZero, yStr=yZero, xEnd=xOne, yEnd=yOne, color=color)
  self.markArea(x=min(xZero, xOne), y=min(yZero, yOne), width=abs(xOne-xZero)+1, height=abs(yOne-yZero)+1)

proc rect*(self: SH1106I2C; x, y, width, height, color: int; fill=false) =
  ## Rectangle, empty or filled.
  self.rectFb(x=x, y=y, width=width, height=height, color=color, fill=fill)
  self.markArea(x=x, y=y, width=width, height=height)

proc circle*(self: SH1106I2C; xCenter, yCenter, radius, color: int; fill=false) =
  ## Circle, empty or filled.
  self.circleFb(xCenter=xCenter, yCenter=yCenter, radius=radius, color=color, fill=fill)
  self.markArea(x=xCenter-radius, y=yCenter-radius, width=2*radius+1, height=2*radius+1)

proc textArea(text: string; size: int): tuple[width, height: int] =
  ## Size in pixels of *text* with the 5x8 font (6 columns per char, '\n' = new line).
  var lines, column, longest: int
  lines = 1
  for c in text:
    if c == '\n':
      lines += 1
      column = 0
    else:
      column += 1
      longest = max(longest, column)
  result = (longest*6*size, lines*8*size)

proc text*(self: SH1106I2C; text: string; x, y, color: int; charType="std"; size=1; direct=true) =
  ## Print *text* at (*x*, *y*). *charType* = font name, *size* = 1, 2, 3...
  self.textFb(text=text, x=x, y=y, color=color, charType=charType, size=size, direct=direct)
  let area = textArea(text, size)
  self.markArea(x=x, y=y, width=area.width, height=area.height)

proc invert*(self: SH1106I2C; invert=false) =
  ## true = white background with black pixels, false = normal.
  let sysInvert = if invert == false: 0 else: 1
  self.writeCmd(uint8(setNormInv or (sysInvert and 1)))

proc contrast*(self: SH1106I2C; contrast: uint8=0) =
  ## Contrast (brightness) 0..255.
  self.writeCmds([setContrast, int(contrast)])

proc loadChars*(self: SH1106I2C; charType="std") =
  ## Load a font by name (normally text() does it by itself).
  self.loadCharsFb(charType=charType)

proc loadImage*(self: SH1106I2C; nameImg="img1") =
  ## Load an image by name (normally image() does it by itself).
  self.loadImageFb(nameImg=nameImg)

proc image*(self: SH1106I2C; x, y, color: int; nameImg="img1"; direct=true) =
  ## Draw an image of images.nim by name, with its top left corner in (*x*, *y*).
  self.imageFb(x=x, y=y, color=color, nameImg=nameImg, direct=direct)
  self.markArea(x=x, y=y, width=self.xSizeImg, height=self.ySizeImg)

proc text*(self: SH1106I2C; text: string; x, y, color: int; font: FontData; size=1) =
  ## Print *text* with your own font, e.g. `oled.text("Ciao", 0, 0, 1, font = myFont)`
  self.textFb(text=text, x=x, y=y, color=color, font=font, size=size)
  let area = textArea(text, size)
  self.markArea(x=x, y=y, width=area.width, height=area.height)

proc image*(self: SH1106I2C; x, y, color: int; img: ImageDisplay) =
  ## Draw your own image, e.g. `oled.image(10, 10, 1, img = heart)`
  self.imageFb(x=x, y=y, color=color, img=img)
  self.markArea(x=x, y=y, width=img.xSizeImg, height=img.ySizeImg)

proc show*(self: SH1106I2C; fullUpDate=false) =
  ## Send to the display the pages changed since the last show()
  ## (all of them with *fullUpDate* = true).
  let widthSW = self.fbWidth
  let pageToUpdateSW = if fullUpDate: uint8((1 shl self.pages)-1) else: self.pagesToUpDate
  for pageSW in 0 ..< self.pages:
    if (pageToUpdateSW and uint8(1 shl pageSW)) != 0:
      self.writeCmds([setPageAddress or pageSW,
                      lowColumnAddress or (self.colOffset and 0x0F),
                      highColumnAddress or ((self.colOffset shr 4) and 0x0F)])
      copyMem(self.pageBuf[1].addr, self.fbBuff[self.fbOffset + widthSW*pageSW].addr, widthSW)
      self.writeData()
  self.pagesToUpDate = 0

when isMainModule:
  stdioInitAll()
  sleepMs(2000)
  echo "Test SH1106I2C"
  discard i2c1.init(400_000)
  for pin in [Gpio(14), Gpio(15)]:  # SDA = GP14, SCL = GP15
    pin.setFunction(I2c)
    pin.pullUp()
  let oled = newSh1106(i2c=i2c1, lcdAdd=0x3C, width=128, height=64)
  # 1) title, image, contrast
  let title = "sh1106 Ver: " & sh1106Ver
  oled.text(title, (oled.width - title.len*6) div 2, 5, 1)
  oled.rect(10, 18, 40, 20, 1)
  oled.image(60, 20, 1, "iom1")
  oled.text("Hello", 60, 55, 1)
  oled.contrast(111)
  oled.show()
  sleepMs(3000)
  # 2) geometry: the frame must touch all 4 edges (otherwise try colOffset=0)
  oled.clear(0)
  oled.rect(0, 0, oled.width, oled.height, 1)
  oled.line(4, 4, 30, 59, 1)
  oled.line(4, 59, 60, 4, 1)
  oled.circle(80, 31, 20, 1)
  oled.circle(80, 31, 8, 1, fill=true)
  oled.text("riga 1\nriga 2", 2, 2, 1)
  oled.text("x2", 100, 40, 1, size=2)
  oled.show()
  sleepMs(4000)
  # 3) partial update: only the last page changes, show() sends 1 page instead of 8
  oled.clear(0)
  oled.text("Partial", 0, 0, 1)
  oled.text("update:", 0, 10, 1)
  oled.show()
  for n in 0..300:
    oled.rect(0, 56, oled.width, 8, 0, fill=true)
    oled.text("n = " & $n, 0, 56, 1)
    oled.show()
  sleepMs(1000)
  # 4) hardware flip (180°)
  oled.flip(true)
  sleepMs(2000)
  oled.flip(false)
  sleepMs(1000)
  # 5) software rotations
  for r in 0..3:
    oled.fbRotation = uint8(r)
    oled.clear(0)
    oled.show()
    oled.rect(0, 0, oled.width, oled.height, 1)
    oled.text("rotation " & $r, 4, 4, 1)
    oled.circle(oled.width div 2, oled.height div 2, 10, 1)
    oled.show()
    sleepMs(2500)
  oled.fbRotation = 0
  echo "End of test"
