# SH1106 OLED driver for Raspberry Pi Pico, written in Nim

A pure-Nim driver for the monochrome **SH1106 OLED displays** (usually the 1.3" 128x64 modules) connected via **I2C** to a Raspberry Pi Pico / Pico 2 (RP2040, RP2350), built on [picostdlib](https://github.com/Martinix75/picostdlib).

![shapes](docs/shapes.png)

**Version 1.0.0**: tested on RP2040 with an SH1106 128x64 I2C module, Nim 2.2.x, picostdlib 0.4.x.

## Features

- Pixels, lines in any direction, horizontal/vertical lines, rectangles and circles (outline or filled).
- Text with 5x8 fonts, integer zoom (`size = 2, 3 …`), multi-line text with `\n`, and inverted text.
- Bitmap images, from the library or **defined in your own program**.
- **Your own fonts and characters**, for example a `°` sign or a custom icon, without touching the library.
- **Partial update**: `show()` sends to the display only the parts that changed since the previous `show()`. A counter that changes in one line is updated in about 3.5 ms instead of 27.6 ms.
- **4 rotations** (0°, 90°, 180°, 270°). Every drawing function follows the rotation. Plus a **hardware 180° flip** done by the chip.
- Everything is **clipped**: shapes, text and images may go partly or fully outside the display without errors.
- Text utilities: centered text, text sliding right, left or to the center, text crossing the screen.
- Fast drawing in RAM: filled areas work on 8 rows at a time, and text is copied straight into the buffer.
- A tool (`tools/sh1106_img.py`) that converts ASCII-art drawings and pictures (PNG, BMP …) into ready-to-paste Nim code.

## Contents

| File | What it is |
|---|---|
| `sh1106.nim` | The driver: I2C, display commands, `show()` and all the drawing procedures. **This is the one you import.** |
| `frameBuffer.nim` | The generic drawing engine in RAM. The same file is used by the ssd1306 driver. |
| `font5x8.nim` | The fonts (`std`, `test`), the `FontData` type and `setChar()`. |
| `images.nim` | The library images (`img1`, `iom1`), the `ImageDisplay` type and `makeImg()`. |
| `utilssh1106.nim` | Text utilities: centered text and moving text. |
| `test_sh1106.nim` | A complete demo that tries every function in an endless loop. |
| `tools/sh1106_img.py` | Converts drawings and pictures into Nim code (see [Drawing your own images](#8-drawing-your-own-images)). |

## Table of contents

1. [Requirements](#1-requirements)
2. [Wiring](#2-wiring)
3. [Quick start](#3-quick-start)
4. [How it works (read this first!)](#4-how-it-works-read-this-first)
5. [Rotation and flip](#5-rotation-and-flip)
6. [API reference](#6-api-reference)
7. [Text, fonts and your own characters](#7-text-fonts-and-your-own-characters)
8. [Drawing your own images](#8-drawing-your-own-images)
9. [Animations and speed](#9-animations-and-speed)
10. [Supported displays](#10-supported-displays)
11. [Troubleshooting](#11-troubleshooting)
12. [Changelog](#12-changelog)
13. [License](#13-license)

---

## 1. Requirements

- **Nim ≥ 2.2** (Nim 1.x is not supported).
- **picostdlib ≥ 0.4.0** and the Pico SDK, in a project created as described in the picostdlib documentation.
- A Raspberry Pi Pico or Pico 2 (RP2040 / RP2350).
- An SH1106 OLED module with an **I2C** interface (4 pins: GND, VCC, SCL, SDA).

To use the library, copy `sh1106.nim`, `frameBuffer.nim`, `font5x8.nim`, `images.nim` and, if you want the text utilities, `utilssh1106.nim` into the source folder of your project (next to your main `.nim` file).

> If you also use the ssd1306 driver, `frameBuffer.nim`, `font5x8.nim` and `images.nim` are the same files: one copy serves both drivers.

## 2. Wiring

The examples use **I2C1 on GP14 / GP15**, but any I2C-capable pin pair works.

| OLED module | Raspberry Pi Pico | Notes |
|---|---|---|
| GND | GND (e.g. pin 18) | |
| VCC | 3V3 OUT (pin 36) | Most modules also accept 5 V, but 3.3 V is safest. |
| SDA | GP14 (pin 19) | I2C1 SDA |
| SCL | GP15 (pin 20) | I2C1 SCL |

- **I2C address**: almost always `0x3C`, sometimes `0x3D`. Some modules have a resistor or jumper on the back to choose between them, and the address printed on the board (often "0x78") is the 8-bit form of `0x3C`.
- **Pull-up resistors**: most modules already have them on board. The examples also turn on the Pico's internal pull-ups, which are weak but enough for short wires.
- Keep the wires short (a few cm) at 400 kHz.
- Some 1.3" modules have the pins in the order **VCC, GND, SCL, SDA** instead of GND, VCC …: always read the labels on the board.

## 3. Quick start

```nim
import picostdlib
import picostdlib/hardware/[i2c, gpio]
import picostdlib/pico/[time, stdio]
import sh1106

stdioInitAll()

# 1) initialise the I2C bus (400 kHz) and its pins
discard i2c1.init(400_000)
for pin in [Gpio(14), Gpio(15)]:      # GP14 = SDA, GP15 = SCL
  pin.setFunction(I2c)
  pin.pullUp()

# 2) create the display: I2C block, address, width, height
let d = newSh1106(i2c=i2c1, lcdAdd=0x3C, width=128, height=64)

# 3) draw in RAM...
d.clear()
d.rect(0, 0, d.width, d.height, 1)           # frame on the edges
d.text("Hello Nim!", 34, 10, 1)
d.circle(64, 40, 12, 1, fill=true)

# 4) ...and send it to the display
d.show()

while true:
  sleepMs(1000)
```

> **The golden rule: nothing appears on the display until you call `show()`.**

## 4. How it works (read this first!)

### The buffer in RAM

The library does **not** draw directly on the display. Every drawing procedure writes into an array in the Pico's RAM (the *framebuffer*: 1024 bytes for a 128x64 display). `show()` then sends it to the display over I2C.

So:

- Draw everything you need first, then call `show()` **once**. That is fast.
- `clear()` only clears the buffer. Call `show()` afterwards to clear the display.
- `color = 1` lights a pixel and `color = 0` turns it off. To erase something, draw it again with color 0, or clear an area with a filled rectangle of color 0.

### Coordinates

```
(0,0) ───────────────► x        (width-1, 0)
  │
  │      128 x 64
  │
  ▼ y
(0, height-1)                    (width-1, height-1)
```

- (0, 0) is the **top-left** corner. `x` grows to the right and `y` grows downwards.
- `d.width` and `d.height` give the usable size. They already take the rotation into account (see below).
- Rectangles, text and images are placed by their **top-left corner**. Circles are placed by their **center**.
- Anything outside the display is simply cut off. Negative coordinates are allowed.

### Pages (why the display is "difficult")

The SH1106 memory is organised in **pages**: horizontal stripes 8 pixels tall. Each byte is a **vertical column of 8 pixels**, with **bit 0 at the top**:

```
          x = 0     x = 1     x = 2   ...   x = 127
page 0  [byte 0 ] [byte 1 ] [byte 2 ] ... [byte 127]   rows  0..7
page 1  [byte 128] ...                                  rows  8..15
 ...
page 7  [byte 896] ...                       [byte 1023] rows 56..63

one byte = one column of 8 pixels:   bit 0 → top row of the page
                                       ...
                                     bit 7 → bottom row of the page
```

You never have to handle pages yourself: the library does it for you. But this layout explains **why fonts and images are written column by column, with bit 0 at the top** (sections 7 and 8).

### Partial update: only the changed pages are sent

Unlike the SSD1306, the SH1106 receives the image **one page at a time**. The driver takes advantage of this: every drawing procedure remembers which pages it touched, and `show()` sends **only those pages**. Then it forgets them, until the next drawing.

```nim
d.rect(0, 56, d.width, 8, 0, fill=true)   # clear rows 56..63 (page 7)
d.text("n = " & $n, 0, 56, 1)             # write in page 7
d.show()                                  # sends 1 page instead of 8
```

You do not have to do anything: it just works, and animations in a small area become much faster. Two cases where you have to help the driver:

- If you draw **directly in the framebuffer** with the low-level procedures (`hlineFb`, `pixelFb`, `textFb` …), the driver cannot know it. Tell it which rows changed with `registerUpDate`, or send everything with `show(fullUpDate=true)`:

  ```nim
  import std/options
  d.hlineFb(x=0, y=54, width=128, color=1)    # only in RAM: not marked
  d.registerUpDate(yZero=54, yOne=some(55))   # rows 54..55 -> page 6
  d.show()
  ```

- `show(fullUpDate=true)` always sends the whole screen, for example after a hardware problem (a loose wire, a display powered later than the Pico).

### The 132 columns of the SH1106

The SH1106 chip has memory for **132 columns**, but the panel shows 128 of them. On most modules the visible area starts at column 2, and that is the default of the driver (`colOffset=2`). If your frame looks shifted by 2 pixels, or there is a stripe of noise on one side, try `colOffset=0` (see [Troubleshooting](#11-troubleshooting)).

## 5. Rotation and flip

### Rotation (done by the Pico)

Set the rotation when you create the display (`rotation = 0..3`) or change it at any time with `d.fbRotation`:

```nim
let d = newSh1106(i2c=i2c1, lcdAdd=0x3C, width=128, height=64, rotation=1)
# or later:
d.fbRotation = 2
```

![rotations](docs/rotations.png)

| `rotation` | Turn | Usable size (128x64 panel) | Where the pins end up (usual modules) |
|---|---|---|---|
| 0 | normal | 128 x 64 | top |
| 1 | 90° | 64 x 128 | left |
| 2 | 180° | 128 x 64 | bottom |
| 3 | 270° | 64 x 128 | right |

- After a rotation, `d.width` and `d.height` swap. Use them instead of fixed numbers and your drawings will fit in any orientation.
- Rotation affects **only what you draw afterwards**. What is already in the buffer stays as it is, so call `clear()` after changing it.

### Flip (done by the chip)

`flip()` asks the **SH1106 itself** to turn the image by 180°. The buffer does not change and the Pico does no work: the whole screen, as it is, is turned upside down.

```nim
d.flip(true)     # upside down
d.flip(false)    # normal
d.flip()         # toggle
```

- `flip` redraws the screen by itself (`show(true)`), because the chip applies the new direction only to the data it receives afterwards.
- Use `rotation=2` if you want to draw upside down from the start, and `flip` to turn the screen at run time (for example, a device that can be mounted both ways). They can be used together.

## 6. API reference

All the procedures below are called on the display object (`d.` in the examples). Coordinates are `int`, and `color` is `1` (on) or `0` (off).

### Creation and display control

| Procedure | Description |
|---|---|
| `newSh1106(i2c, lcdAdd, width, height, externalVcc=false, rotation=0, delay=0, colOffset=2)` | Creates and initialises the display. `i2c` = `i2c0` or `i2c1` (initialise it first). `lcdAdd` = address (`0x3C`). `externalVcc` = `true` only for panels powered by an external VCC (rare: it turns off the internal DC-DC converter). `delay` = milliseconds to wait after power on. `colOffset` = first visible column (see [section 4](#the-132-columns-of-the-sh1106)). |
| `show(fullUpDate=false)` | Sends the changed pages to the display (all of them with `fullUpDate=true`). **Without it you see nothing.** |
| `clear(color=0)` | Clears the buffer (`color=1` lights it completely). |
| `contrast(value: uint8)` | Brightness, from 0 (min) to 255 (max). The default after the initialisation is 128. |
| `invert(value: bool)` | `true` = inverted colours, `false` = normal. The display does this itself, so the buffer does not change and no `show()` is needed. |
| `flip(true/false)` / `flip()` | Hardware 180° turn / toggle (see [section 5](#flip-done-by-the-chip)). |
| `powerOff()` / `powerOn()` | Turn the panel off and on. The content is kept. |
| `registerUpDate(yZero, yOne=none(int))` | Marks the rows from `yZero` to `yOne` to be sent by the next `show()`. Only needed after drawing with the `...Fb` procedures. |
| `width` / `height` | Usable size in pixels, rotation included. |
| `fbRotation` | Field: 0, 1, 2, 3 (see [Rotation](#5-rotation-and-flip)). |

### Drawing

| Procedure | Description |
|---|---|
| `pixel(x, y, color)` | One pixel. |
| `getPixel(x, y): int` | Reads a pixel of the buffer: `1`, `0`, or `-1` if (x, y) is outside the display. |
| `line(x1, y1, x2, y2, color)` | Line in any direction, both ends included. |
| `hline(x, y, width, color)` | Horizontal line, `width` pixels long. |
| `vline(x, y, height, color)` | Vertical line, `height` pixels long. |
| `rect(x, y, width, height, color, fill=false)` | Rectangle from the top-left corner. `fill=true` fills it. |
| `circle(xCenter, yCenter, radius, color, fill=false)` | Circle. `fill=true` fills it. |

### Text

| Procedure | Description |
|---|---|
| `text(text, x, y, color, charType="std", size=1, direct=true)` | Text with a font of the library: `"std"` or `"test"`. `size` = integer zoom. `direct=false` uses the font already loaded. |
| `text(text, x, y, color, font=myFont, size=1)` | Text with **your own font** (section 7). |
| `loadChars(charType)` | Loads a font of the library by name. Rarely needed, because `text` does it. |

### Images

| Procedure | Description |
|---|---|
| `image(x, y, color, nameImg="img1")` | Draws an image of the library by name (`"img1"`, `"iom1"`). |
| `image(x, y, color, img=myImage)` | Draws **your own image** made with `makeImg` (section 8). |
| `loadImage(nameImg)` | Loads an image of the library by name. Rarely needed. |

### Text utilities (`import utilssh1106`)

These procedures **call `show()` themselves**. The moving ones erase the text by writing it again with color 0, which also erases any other drawing under the text.

| Procedure | Description |
|---|---|
| `textWidth(text, size=1): int` | Width of a text in pixels. |
| `centerXText(text, size=1): int` | The `x` that centers the text (rotation included). |
| `centerText(text, y, color=1, charType="std", size=1)` | Writes the text centered and shows it. |
| `shiftTextDx(text, x, y, speed=2, hidden=false, charType="std")` | Slides the text from `x` to the right edge. `speed` = pixels per step. `hidden=true` erases it at the end. |
| `shiftTextSx(text, x, y, speed=2, hidden=false, charType="std")` | Slides the text from `x` to the left edge. |
| `crossText(text, y, speed=2, charType="std")` | The text enters from the left and exits on the right. |
| `shiftCenterText(text, y, speed=2, charType="std")` | Slides the text from the left edge to the center. |
| `screenSaver()` | Shows the `iom1` image. |

Thanks to the partial update, the moving texts are faster than on the SSD1306: each step sends only the pages crossed by the text.

### Version constants

`sh1106Ver`, `frameBufferVer`, `utilSh1106Ver` (all `"1.0.0"`).

## 7. Text, fonts and your own characters

### Basics

```nim
d.text("Hello", 0, 0, 1)                        # std font
d.text("Hello", 0, 10, 1, charType="test")      # the other library font
d.text("Big", 0, 20, 1, size=2)                 # 10 x 16 pixels per character
d.text("line 1\nline 2", 0, 44, 1)              # \n = new line under the first
```

- Every character is **5 x 8 pixels**, plus 1 column of space: **6 pixels per character**. On a 128-pixel-wide display that makes **21 characters per row** and **8 rows**. With `size=2` it is 12 pixels per character.
- Width of a text: `len(text) * 6 - 1` pixels (× `size`), or `d.textWidth(text)` from the utilities.
- **Inverted text**: draw a filled rectangle and write on it with color 0:

  ```nim
  d.rect(0, 0, d.width, 12, 1, fill=true)
  d.text("MENU", 2, 2, 0)
  ```

- **Erasing a text**: write it again in the same place with color 0, or clear its area with `d.rect(x, y, w, 8, 0, fill=true)`.

### Which characters exist

The fonts contain the **96 ASCII characters from code 32 (space) to 127**. Character 127 is a small box, and it is also used for every unknown character.

![fonts](docs/fonts.png)

> ⚠️ **Accented letters (è, à, °, €…) are not in the font.** Nim strings are UTF-8, so `"è"` is **2 bytes** and is drawn as **2 boxes**. The solution is to redraw a character you do not use (for example `` ` `` or `~`) as the symbol you need. See the next section.

### How a character is made

A character is **5 numbers, one per column**, from left to right. In every number, **bit 0 is the top pixel** and bit 7 the bottom one. To find the number of a column, **add up the values of its lit pixels**:

| row (bit) | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 |
|---|---|---|---|---|---|---|---|---|
| value (decimal) | 1 | 2 | 4 | 8 | 16 | 32 | 64 | 128 |
| value (hex) | 0x01 | 0x02 | 0x04 | 0x08 | 0x10 | 0x20 | 0x40 | 0x80 |

In the `std` font, rows 0..6 hold the letter and row 7 is used only by the "tails" of g, j, p, q, y and the comma. Keep this convention if you want your characters to line up with the others.

### Step by step: a degree sign `°`

Let's turn the character `` ` `` (code 96), which nobody uses, into a degree sign.

**1. Draw it on a 5 x 8 grid** (on paper, or in a text file):

![degree grid](docs/grid_degree.png)

```
       col 0  col 1  col 2  col 3  col 4
bit 0    .      .      #      #      .
bit 1    .      #      .      .      #
bit 2    .      #      .      .      #
bit 3    .      .      #      #      .
bit 4..7 (all off)
```

**2. Add up every column** using the table above:

| column | lit pixels | sum | hex |
|---|---|---|---|
| 0 | – | 0 | `0x00` |
| 1 | bit 1 + bit 2 | 2 + 4 = 6 | `0x06` |
| 2 | bit 0 + bit 3 | 1 + 8 = 9 | `0x09` |
| 3 | bit 0 + bit 3 | 1 + 8 = 9 | `0x09` |
| 4 | bit 1 + bit 2 | 2 + 4 = 6 | `0x06` |

**3. Put it in your own font** and use it:

```nim
import sh1106

var myFont = initChar("std").byteChar               # copy of the std font
myFont.setChar('`', [0x00, 0x06, 0x09, 0x09, 0x06])  # ` becomes °

d.text("Temp: 21.5`C", 2, 2, 1, font = myFont)       # shows: Temp: 21.5°C
d.text("21`", 2, 28, 1, font = myFont, size = 2)     # the zoom works too
d.text("normal text", 2, 50, 1)                      # without font= it is std again
```

![custom](docs/custom.png)

- `initChar("std").byteChar` gives you a **copy** of the std font. Change only the characters you need with `setChar(character, [5 numbers])`.
- `setChar` accepts decimal or hex numbers, and ignores characters outside 32..127.
- You can change as many characters as you want, and you can have more than one font.
- Your font lives **in your program**, so updating the library will never delete it.
- `text(..., font = myFont)` uses your font only for that call. The next `text` without `font=` goes back to the library font by itself.

**Shortcut with the tool**: draw the character in a text file with `#` for on and `.` for off, one line per row:

```
..##.
.#..#
.#..#
..##.
```

```
$ python3 tools/sh1106_img.py degree.txt --char '`'
myFont.setChar('`', [0x00, 0x06, 0x09, 0x09, 0x06])
```

### A whole new font

If you want to redraw everything, declare a complete table (96 rows of 5 numbers, from code 32 to 127). The easiest way is to copy the `std` table from `font5x8.nim` and edit it:

```nim
const myFont: FontData = [
  [0x00, 0x00, 0x00, 0x00, 0x00],   #  32 (space)
  [0x00, 0x00, 0x5F, 0x00, 0x00],   #  33 !
  # ... 96 rows in total ...
  [0x00, 0x7F, 0x41, 0x7F, 0x00]    # 127 (box)
]
d.text("Hello", 0, 0, 1, font = myFont)
```

If the table does not have exactly 96 rows of 5 values, the program does not compile, so you cannot get it wrong.

### Adding a named font to the library (for contributors)

In `font5x8.nim`, add a `const` table of type `FontData`, then a branch in `initChar`:

```nim
of "myname":
  result = CharDisp(byteChar: myname, xSize: 5, ySize: 8)
```

After that, `d.text("x", 0, 0, 1, charType="myname")` works, and the text utilities can use it too (they only accept fonts by name). Remember that `font5x8.nim` is shared with the ssd1306 driver: the new font works on both displays.

### Limits

- The character size is fixed at 5 x 8 pixels. Bigger text comes from `size` (2, 3 …), which makes it blocky.
- The text utilities (`centerText`, `crossText` …) work only with fonts by name (`charType`), not with `font=`.

## 8. Drawing your own images

### How an image is made

Exactly like a character, but with **any number of columns** and **up to 32 rows**. An image is a list of numbers, **one per column from left to right**, and in every number **bit 0 is the top pixel**. The values of the rows continue the table of section 7: bit 8 = 256 (`0x100`), bit 9 = 512 (`0x200`) … bit 15 = 32768 (`0x8000`) … bit 31 = `0x80000000`.

### Step by step: a heart

**1. Draw it**:

![heart grid](docs/grid_heart.png)

```
       c0 c1 c2 c3 c4 c5 c6
bit 0   .  #  #  .  #  #  .
bit 1   #  #  #  #  #  #  #
bit 2   #  #  #  #  #  #  #
bit 3   .  #  #  #  #  #  .
bit 4   .  .  #  #  #  .  .
bit 5   .  .  .  #  .  .  .
```

**2. Add up every column**:

| column | lit rows | sum | hex |
|---|---|---|---|
| 0 | 1, 2 | 2 + 4 = 6 | `0x06` |
| 1 | 0, 1, 2, 3 | 1 + 2 + 4 + 8 = 15 | `0x0F` |
| 2 | 0..4 | 1 + 2 + 4 + 8 + 16 = 31 | `0x1F` |
| 3 | 1..5 | 2 + 4 + 8 + 16 + 32 = 62 | `0x3E` |
| 4 | 0..4 | 31 | `0x1F` |
| 5 | 0..3 | 15 | `0x0F` |
| 6 | 1, 2 | 6 | `0x06` |

**3. Make the image with `makeImg`** and draw it:

```nim
import sh1106

const heart = makeImg([0x06'u, 0x0F, 0x1F, 0x3E, 0x1F, 0x0F, 0x06], rows = 6)

d.image(10, 20, 1, img = heart)      # top-left corner in (10, 20)
d.image(30, 20, 0, img = heart)      # color 0 = "erases" the shape of the heart
d.show()
```

**Rules for `makeImg`**:

- Write the list as `[first'u, second, third …]`. The `'u` on the **first** value makes the whole list `uint`.
- `rows` is the height of the image, from 1 to 32. A wrong value stops the compilation with a clear message.
- The width is computed by itself (the number of values).
- Use `const`: the image is prepared at compile time and costs nothing at run time.
- ⚠️ On the Pico (32 bits), a value **≥ `0x80000000`** (an image 32 rows tall with its bottom row lit) needs the `'u` too, otherwise it does not compile: `0x80000001'u`. The tool below adds it for you.
- Only the lit pixels are drawn: the off pixels of the image do not erase what is underneath. To draw on a clean area, clear it first with `d.rect(x, y, w, h, 0, fill=true)`.
- The image is clipped at the edges and follows the rotation, like everything else.

### The quick way: the conversion tool

`tools/sh1106_img.py` (Python 3) writes the `makeImg` line for you.

**From a text file** (`#`, `X`, `*`, `1`, `O`, `@` = on; anything else = off):

```
$ cat heart.txt
.##.##.
#######
#######
.#####.
..###..
...#...

$ python3 tools/sh1106_img.py heart.txt
const heart = makeImg([0x6'u, 0xF, 0x1F, 0x3E, 0x1F, 0xF, 0x6], rows = 6)
```

**From a picture** (PNG, BMP, GIF, JPG …). This needs Pillow: `pip install pillow`.

```
$ python3 tools/sh1106_img.py logo.png --name logo
const logo = makeImg([...], rows = 16)
```

- Dark pixels are on. Use `--invert` for light drawings on a dark background, and `--threshold 0..255` to choose the limit (default 128).
- Prepare the picture **already at its final size**, in black and white (any image editor works). One pixel of the picture is one pixel of the display.
- Pictures taller than 32 rows are cut into stripes of 32 rows (`logo0`, `logo1` …). Draw them one under the other, at `y`, `y + 32`, `y + 64` …. The tool tells you where.

### All the options of the tool

| Option | Meaning |
|---|---|
| `--name NAME` | Name of the Nim constant (default: the file name). |
| `--char C` | Make a `setChar` line for character `C` (drawing of at most 5 columns x 8 rows). Put the character between single quotes, so the shell leaves it alone (e.g. `--char 'A'`). |
| `--font NAME` | Name of the font variable in the `setChar` line (default `myFont`). |
| `--invert` | Pictures: light pixels are on (for light drawings on a dark background). |
| `--threshold N` | Pictures: dark limit, 0..255 (default 128). Lower it if too many pixels are on, raise it if too few are on. |
| `--help` | Shows all the options. |

- In text files, `#`, `X`, `x`, `*`, `1`, `O` and `@` mean on. Lines may have different lengths, and the short ones are completed with off pixels.
- Pillow is needed only for pictures (`pip install pillow`, or the `python3-Pillow` package of your Linux distribution).
- You can save the result to a file and include it in your program:

  ```
  $ python3 tools/sh1106_img.py logo.png --name logo > logo_img.nim
  ```

  ```nim
  include logo_img      # now the constant "logo" exists
  d.image(0, 0, 1, img = logo)
  ```

- Tip: draw small things (icons, symbols, characters) in a text file, where you see the result immediately. Keep pictures for logos and bigger drawings.
- The tool is the same as the ssd1306 one (`ssd1306_img.py`): the code it writes works on both displays.

### Images of the library

`images.nim` contains two demo images, used by name: `d.image(x, y, 1, nameImg="iom1")`. To add one (for contributors), add a `const` made with `makeImg` and a branch `of "name": result = name` in `initImg`. An unknown name draws nothing and prints a message on stdio.

## 9. Animations and speed

The classic loop is: clear, draw, show.

```nim
var x = 0
while true:
  d.clear()
  d.circle(x, 32, 6, 1, fill=true)
  d.show()
  x = (x + 2) mod d.width
```

- **Drawing in RAM is fast.** The slow part is `show()`. Measured on an RP2040 at 400 kHz:

  | `show()` | Time | Max frames per second |
  |---|---|---|
  | full screen (8 pages) | about 27.6 ms | about 36 |
  | one page (8 rows) | about 3.5 ms | about 290 |

  A full screen is a little slower than on the SSD1306, because the SH1106 needs a separate address for every page. The demo prints the measured values ("show() medio", and "parziale / completo" in the AGGIORNAMENTO test).
- `clear()` marks the whole screen as changed, so the classic loop above always sends 8 pages. If only a small part of the screen moves, **do not clear everything**: erase only the old object (draw it again with color 0, or a filled rectangle of color 0) and draw the new one. Then `show()` sends only the pages involved:

  ```nim
  var x = 0
  d.clear()
  d.text("Fixed title", 0, 0, 1)
  d.show()
  while true:
    d.rect(0, 26, d.width, 13, 0, fill=true)   # erase only the stripe of the ball
    d.circle(x, 32, 6, 1, fill=true)
    d.show()                                   # 2 pages (rows 24..39) instead of 8
    x = (x + 2) mod d.width
  ```

- Call `show()` **once per frame**, after drawing everything.
- Many modules also work with the bus at 1 MHz (`i2c1.init(1_000_000)`). That is about 2.5 times faster, but it is **outside the SH1106 datasheet** (400 kHz max), so test it with your module and short wires.

## 10. Supported displays

| Display | `width`, `height` | Status |
|---|---|---|
| 1.3" 128x64 SH1106 | 128, 64 | ✅ tested |
| other SH1106 panels, height 8..64 (multiple of 8) | as the panel | supported (`colOffset` may need adjusting), not tested on hardware yet |

> ⚠️ **Not every 1.3" module is an SH1106**, and some modules sold as "SH1106" are SSD1306 (and the other way round). With the wrong driver the image looks shifted by 2 columns, with a stripe of noise on one side, or does not work at all. If this driver gives a scrambled image even with `colOffset=0`, try the ssd1306 driver.

Only I2C modules are supported. SPI modules (7 pins: CS, DC, RES …) are not.

## 11. Troubleshooting

| Problem | Cause / solution |
|---|---|
| Nothing appears | Did you call `show()`? Check the wiring (SDA/SCL swapped? VCC and GND in a different order on some 1.3" modules), the address (`0x3C` / `0x3D`, try an I2C bus scan) and that `i2c1.init(...)` and `setFunction(I2c)` are called **before** `newSh1106`. |
| Image shifted by 2 columns, or a stripe of noise / a missing column on one side | Wrong column offset: try `newSh1106(..., colOffset=0)`. If it is still wrong, the module may be an SSD1306 (see [Supported displays](#10-supported-displays)). |
| A drawing does not appear, but the rest of the screen updates | It was drawn with a low-level `...Fb` procedure: call `registerUpDate` for its rows, or `show(fullUpDate=true)` (see [section 4](#partial-update-only-the-changed-pages-are-sent)). |
| Old garbage on the screen after a reset of the wires | The display missed some data: `show(fullUpDate=true)` sends everything again. |
| Only the upper half works, or lines are doubled | Wrong `height`. |
| Everything is upside down or mirrored | Use `rotation=2`, or `flip(true)`. For a sideways mounting, use rotation 1 or 3. |
| Very dim display | Contrast too low (`d.contrast(255)`), or `externalVcc=true` used on a normal module. |
| `è`, `°`, `€` appear as two boxes | They are UTF-8 characters, not in the font: see [section 7](#which-characters-exist). |
| Text cut on the right | It goes out of the display (21 characters per row at `size=1` on 128 pixels). Use `\n` or a smaller `x`. |
| Drawings disappear after a rotation change | The rotation affects only what you draw afterwards: `clear()` and redraw. |
| `makeImg` does not compile, "int64 … expected uint" | A value ≥ `0x80000000` without `'u` (see [section 8](#8-drawing-your-own-images)). |
| Slow animation | Call `show()` once per frame, not after every drawing call. Do not `clear()` everything if only a small part moves (section 9). Consider 1 MHz. |

## 12. Changelog

### 1.0.0 (2026)

First stable version: a complete review of the old driver (0.4.0), ported to Nim 2.x and picostdlib ≥ 0.4, now sharing `frameBuffer.nim`, `font5x8.nim` and `images.nim` with the ssd1306 driver 1.0.0 (and all its fixes).

- **Fixed**:
  - the buffer had one byte too many (a leftover of the old shared framebuffer);
  - each page sent 129 bytes instead of 128;
  - `show()` copied the whole buffer every time;
  - `flip` ignored the value passed to it, and a 180° rotation gave a mirrored image;
  - rotation 90° and 270° did not work;
  - partial update: the start and end rows were mixed up, and drawings near the bottom edge could go beyond the last page;
  - circles updated only their lower half on the display, and their radius was limited to 13;
  - `text` ignored `size`, and multi-line or zoomed text was not completely updated;
  - images updated a fixed height of 17 rows instead of their own;
  - `externalVcc` was ignored;
  - the I2C bus was never released after a command (no STOP).
- **New**: `rotation` (0..3) and `colOffset` in the constructor, a complete initialisation (the display always starts in the same state, even after a reset of the Pico alone), public `flip` (with `true`/`false` or toggle), `pixel`, `getPixel`, `width`, `height`, `loadChars`, `loadImage`, `circle(..., fill=true)`, your own fonts (`FontData`, `setChar`, `text(..., font=)`), your own images (`makeImg`, `image(..., img=)`), the text utilities (`utilssh1106.nim`) and the `sh1106_img.py` tool.
- **Faster**:
  - each page is copied once into a buffer that already has the I2C control byte, instead of three copies;
  - page and column addressing in a single I2C transaction;
  - all the improvements of `frameBuffer.nim` 1.0.0 (filled areas 8 rows at a time, text copied straight into the buffer, memset, integer-only lines).
- **Changed** (from 0.4.0):
  - `rotate` (in degrees) is now `rotation` (0..3), like in the ssd1306 driver;
  - `text` has the same parameters as in the ssd1306 driver: write `size=2` by name (a `size` passed as the 5th positional parameter no longer compiles).

## 13. License

MIT License. Copyright (c) 2025-2026 Martin Andrea (Martinix75).

`frameBuffer.nim` was originally a port of `framebuf.py` by Damien P. George and Tony DiCola (MIT).
