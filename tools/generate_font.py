"""Generates the game's pixel fonts as BMFont files (.fnt + .png) in assets/fonts/.

Run from the project root:  python tools/generate_font.py

s0ft          clean body font: squared "terminal" letters with cut corners (top-left
              and bottom-right), 7px capitals, 2px descenders. Used for all UI and dialogue.
s0ft_corrupt  the same letters decayed: dead pixels, slipped rows, stray bits. Used by
              GlitchLabel for headings, swapped in for a split second when they glitch.
s0ft_key      blocky keycap capitals (2px uprights, square corners; lowercase draws as
              capitals): every key or button shown on its own (KeyPrompt.KEY_FONT).
              All three also carry a copy of these letters for keys inside sentences
              (see INLINE_KEY_BASE).
s0ft_tiny     3x5 capitals on a 4x6 cell (lowercase draws as capitals), monospaced: the code
              the title logo's letters are made of (TitleLogo). Its own size: 6. With
              s0ft_tiny_corrupt, its decayed copy (the logo's corrupt words glitch into it).
s0ft_bold     chunky letters for the DOS windows (the title menu, Profiles, Settings): 8px
              capitals, 2px uprights, rounded corners, big lowercase, on a 7x12 cell. With
              s0ft_bold_corrupt (its decayed copy) and s0ft_bold_key (its keycap letters:
              s0ft_key's drawn a row taller, square corners).

Glyphs are drawn below as text: '#' = pixel. Rows 0-6 sit on the baseline; rows 7-8
(optional) are the descender. Godot imports .fnt files as bitmap fonts; with integer
scaling, font sizes 10-19 draw at 1x, 20-29 at 2x, 30-39 at 3x.
"""
import os
import random
from pathlib import Path

from PIL import Image

OUT = Path(os.environ.get("FONT_OUT") or "out/fonts")  # (game-kit: set FONT_OUT to write into your game)
SIZE = 10          # nominal font size (Godot's fixed size)
LINE_HEIGHT = 11
TOP_PAD = 1        # empty row above capitals
BASE = TOP_PAD + 7  # pixels from the top of a line to the baseline
CELL_H = 9         # 7 rows + 2 descender rows

G = {}


def glyph(chars: str, rows: str) -> None:
    lines = [r for r in rows.strip().split()]
    for ch in chars:
        G[ch] = lines


# --- Capitals -----------------------------------------------------------------
glyph("A", ".#### #...# #...# ##### #...# #...# #...#")
glyph("B", "####. #...# #...# ####. #...# #...# ####.")
glyph("C", ".#### #.... #.... #.... #.... #.... ####.")
glyph("D", "####. #...# #...# #...# #...# #...# ####.")
glyph("E", "##### #.... #.... ####. #.... #.... #####")
glyph("F", "##### #.... #.... ####. #.... #.... #....")
glyph("G", ".#### #.... #.... #.### #...# #...# ####.")
glyph("H", "#...# #...# #...# ##### #...# #...# #...#")
glyph("I", "### .#. .#. .#. .#. .#. ###")
glyph("J", "....# ....# ....# ....# #...# #...# ####.")
glyph("K", "#...# #..#. #.#.. ##... #.#.. #..#. #...#")
glyph("L", "#.... #.... #.... #.... #.... #.... #####")
glyph("M", "#...# ##.## #.#.# #.#.# #...# #...# #...#")
glyph("N", "#...# ##..# #.#.# #..## #...# #...# #...#")
glyph("O", ".###. #...# #...# #...# #...# #...# .###.")
glyph("P", "####. #...# #...# ####. #.... #.... #....")
glyph("Q", ".###. #...# #...# #...# #.#.# #..#. .##.#")
glyph("R", "####. #...# #...# ####. #.#.. #..#. #...#")
glyph("S", ".#### #.... #.... .###. ....# ....# ####.")
glyph("T", "##### ..#.. ..#.. ..#.. ..#.. ..#.. ..#..")
glyph("U", "#...# #...# #...# #...# #...# #...# ####.")
glyph("V", "#...# #...# #...# #...# #...# .#.#. ..#..")
glyph("W", "#...# #...# #...# #.#.# #.#.# ##.## #...#")
glyph("X", "#...# #...# .#.#. ..#.. .#.#. #...# #...#")
glyph("Y", "#...# #...# .#.#. ..#.. ..#.. ..#.. ..#..")
glyph("Z", "##### ....# ...#. ..#.. .#... #.... #####")

# --- Lowercase ----------------------------------------------------------------
glyph("a", "..... ..... .###. ....# .#### #...# .####")
glyph("b", "#.... #.... ####. #...# #...# #...# ####.")
glyph("c", "..... ..... .#### #.... #.... #.... .####")
glyph("d", "....# ....# .#### #...# #...# #...# .####")
glyph("e", "..... ..... .###. #...# ##### #.... .####")
glyph("f", "..## .#.. #### .#.. .#.. .#.. .#..")
glyph("g", "..... ..... .#### #...# #...# #...# .#### ....# ####.")
glyph("h", "#.... #.... ####. #...# #...# #...# #...#")
glyph("i", "# . # # # # #")
glyph("j", "..# ... ..# ..# ..# ..# ..# ..# ##.")
glyph("k", "#... #... #..# #.#. ##.. #.#. #..#")
glyph("l", "#. #. #. #. #. #. .#")
glyph("m", "..... ..... ####. #.#.# #.#.# #.#.# #.#.#")
glyph("n", "..... ..... ####. #...# #...# #...# #...#")
glyph("o", "..... ..... .###. #...# #...# #...# .###.")
glyph("p", "..... ..... ####. #...# #...# #...# ####. #.... #....")
glyph("q", "..... ..... .#### #...# #...# #...# .#### ....# ....#")
glyph("r", ".... .... #.## ##.. #... #... #...")
glyph("s", "..... ..... .#### #.... .###. ....# ####.")
glyph("t", ".#. .#. ### .#. .#. .#. ..#")
glyph("u", "..... ..... #...# #...# #...# #...# .####")
glyph("v", "..... ..... #...# #...# #...# .#.#. ..#..")
glyph("w", "..... ..... #...# #...# #.#.# #.#.# .#.#.")
glyph("x", "..... ..... #...# .#.#. ..#.. .#.#. #...#")
glyph("y", "..... ..... #...# #...# #...# #...# .#### ....# ####.")
glyph("z", "..... ..... ##### ...#. ..#.. .#... #####")

# --- Digits (slashed zero) ------------------------------------------------------
glyph("0", ".#### #...# #..## #.#.# ##..# #...# ####.")
glyph("1", ".## #.# ..# ..# ..# ..# ..#")
glyph("2", "####. ....# ....# .###. #.... #.... #####")
glyph("3", "####. ....# ....# .###. ....# ....# ####.")
glyph("4", "#...# #...# #...# ##### ....# ....# ....#")
glyph("5", "##### #.... #.... ####. ....# ....# ####.")
glyph("6", ".#### #.... #.... ####. #...# #...# ####.")
glyph("7", "##### ....# ...#. ..#.. ..#.. ..#.. ..#..")
glyph("8", ".#### #...# #...# .###. #...# #...# ####.")
glyph("9", ".#### #...# #...# .#### ....# ....# ####.")

# --- Punctuation and symbols ------------------------------------------------------
glyph(" ", "... ... ... ... ... ... ...")
glyph("!", "# # # # # . #")
glyph("?", "####. ....# ....# ..##. ..#.. ..... ..#..")
glyph(".", ". . . . . . #")
glyph(",", ".. .. .. .. .. .# .# #.")
glyph(":", ". . # . . # .")
glyph(";", ".. .. .# .. .. .# .# #.")
glyph("'’‘", "# # . . . . .")
glyph("\"“”", "#.# #.# ... ... ... ... ...")
glyph("`", "#. .# .. .. .. .. ..")
glyph("-", ".... .... .... #### .... .... ....")
glyph("—", "...... ...... ...... ###### ...... ...... ......")
glyph("_", "..... ..... ..... ..... ..... ..... ..... #####")
glyph("+", "..... ..#.. ..#.. ##### ..#.. ..#.. .....")
glyph("=", ".... .... #### .... #### .... ....")
glyph("*", "..... #.#.# .###. ##### .###. #.#.# .....")
glyph("/", "....# ....# ...#. ..#.. .#... #.... #....")
glyph("\\", "#.... #.... .#... ..#.. ...#. ....# ....#")
glyph("|", "# # # # # # # # #")
glyph("(", ".# #. #. #. #. #. .#")
glyph(")", "#. .# .# .# .# .# #.")
glyph("[", "## #. #. #. #. #. ##")
glyph("]", "## .# .# .# .# .# ##")
glyph("{", ".## .#. .#. #.. .#. .#. .##")
glyph("}", "##. .#. .#. ..# .#. .#. ##.")
glyph("<", ".... ...# ..#. .#.. ..#. ...# ....")
glyph(">", ".... #... .#.. ..#. .#.. #... ....")
glyph("#", ".#.#. .#.#. ##### .#.#. ##### .#.#. .#.#.")
glyph("%", "##..# ##..# ...#. ..#.. .#... #..## #..##")
glyph("&", ".##.. #..#. #.#.. .#... #.#.# #..#. .##.#")
glyph("@", ".#### #...# #.### #.#.# #.### #.... .####")
glyph("$", "..#.. .#### #.#.. .###. ..#.# ####. ..#..")
glyph("^", "..#.. .#.#. #...# ..... ..... ..... .....")
glyph("~", "..... ..... .##.# #.##. ..... ..... .....")
glyph("…", "..... ..... ..... ..... ..... ..... #.#.#")
glyph("•", "... ... .#. ### .#. ... ...")
glyph("×", "..... ..... #...# .#.#. ..#.. .#.#. #...#")
glyph("←", "..... ..#.. .#... ##### .#... ..#.. .....")
glyph("→", "..... ..#.. ...#. ##### ...#. ..#.. .....")
glyph("↑", "..#.. .###. #.#.# ..#.. ..#.. ..#.. .....")
glyph("↓", "..... ..#.. ..#.. ..#.. #.#.# .###. ..#..")
# PlayStation face buttons (Settings.key_name() names them when a PlayStation pad is in
# use): cross, circle, square, triangle, cap height.
glyph("✕", "#.....# .#...#. ..#.#.. ...#... ..#.#.. .#...#. #.....#")
glyph("○", "..###.. .#...#. #.....# #.....# #.....# .#...#. ..###..")
glyph("□", "####### #.....# #.....# #.....# #.....# #.....# #######")
glyph("△", "...#... ..#.#.. ..#.#.. .#...#. .#...#. #.....# #######")

# --- s0ft_key: keycap letters -------------------------------------------------------------
# Blocky capitals for keys and buttons (KeyPrompt's keycaps, the ability bar, the key lists
# in the menus): 2px-thick uprights and square corners, 6px wide (M, W and Q 7). Keys are
# named in capitals, so the lowercase letters draw the capitals too ("Space" -> SPACE).
# Anything not drawn here comes from s0ft, so every key name has its letters.
K = {}


def key_glyph(chars: str, rows: str) -> None:
    lines = rows.split()
    for ch in chars:
        K[ch] = lines


key_glyph("Aa", "###### ##..## ##..## ###### ##..## ##..## ##..##")
key_glyph("Bb", "#####. ##..## ##..## #####. ##..## ##..## #####.")
key_glyph("Cc", "###### ##.... ##.... ##.... ##.... ##.... ######")
key_glyph("Dd", "#####. ##..## ##..## ##..## ##..## ##..## #####.")
key_glyph("Ee", "###### ##.... ##.... #####. ##.... ##.... ######")
key_glyph("Ff", "###### ##.... ##.... #####. ##.... ##.... ##....")
key_glyph("Gg", "###### ##.... ##.... ##.### ##..## ##..## ######")
key_glyph("Hh", "##..## ##..## ##..## ###### ##..## ##..## ##..##")
key_glyph("Ii", "###### ..##.. ..##.. ..##.. ..##.. ..##.. ######")
key_glyph("Jj", "....## ....## ....## ....## ##..## ##..## ######")
key_glyph("Kk", "##..## ##.##. ####.. ###... ####.. ##.##. ##..##")
key_glyph("Ll", "##.... ##.... ##.... ##.... ##.... ##.... ######")
key_glyph("Mm", "##...## ###.### ####### ##.#.## ##...## ##...## ##...##")
key_glyph("Nn", "##..## ###.## ###.## ###### ##.### ##.### ##..##")
key_glyph("Oo", "###### ##..## ##..## ##..## ##..## ##..## ######")
key_glyph("Pp", "###### ##..## ##..## ###### ##.... ##.... ##....")
key_glyph("Qq", "######. ##..##. ##..##. ##..##. ##.###. ##..##. #######")
key_glyph("Rr", "###### ##..## ##..## #####. ##.##. ##..## ##..##")
key_glyph("Ss", ".##### ##.... ##.... .####. ....## ....## #####.")
key_glyph("Tt", "###### ..##.. ..##.. ..##.. ..##.. ..##.. ..##..")
key_glyph("Uu", "##..## ##..## ##..## ##..## ##..## ##..## ######")
key_glyph("Vv", "##..## ##..## ##..## ##..## ##..## .####. ..##..")
key_glyph("Ww", "##...## ##...## ##...## ##.#.## ####### ###.### ##...##")
key_glyph("Xx", "##..## ##..## .####. ..##.. .####. ##..## ##..##")
key_glyph("Yy", "##..## ##..## ##..## .####. ..##.. ..##.. ..##..")
key_glyph("Zz", "###### ....## ...##. ..##.. .##... ##.... ######")
key_glyph("0", "###### ##..## ##..## ##.### ###.## ##..## ######")      # slashed, unlike O
key_glyph("1", "..##.. .###.. ..##.. ..##.. ..##.. ..##.. ######")
key_glyph("2", "###### ....## ....## ###### ##.... ##.... ######")
key_glyph("3", "###### ....## ....## .##### ....## ....## ######")
key_glyph("4", "##..## ##..## ##..## ###### ....## ....## ....##")
key_glyph("5", "###### ##.... ##.... ###### ....## ....## ######")
key_glyph("6", "###### ##.... ##.... ###### ##..## ##..## ######")
key_glyph("7", "###### ....## ....## ...##. ..##.. ..##.. ..##..")
key_glyph("8", "###### ##..## ##..## ###### ##..## ##..## ######")
key_glyph("9", "###### ##..## ##..## ###### ....## ....## ######")
key_glyph(" ", "... ... ... ... ... ... ...")
key_glyph("+", "...... ..##.. ..##.. ###### ..##.. ..##.. ......")
key_glyph("-", ".... .... .... #### .... .... ....")
key_glyph("/", "....## ....## ...##. ..##.. .##... ##.... ##....")
key_glyph(".", ".. .. .. .. .. ## ##")
key_glyph("?", "###### ....## ....## ..#### ..##.. ...... ..##..")
key_glyph("✕", "##...## ###.### .#####. ..###.. .#####. ###.### ##...##")
key_glyph("○", "..###.. .##.##. ##...## ##...## ##...## .##.##. ..###..")
key_glyph("□", "####### ##...## ##...## ##...## ##...## ##...## #######")
key_glyph("△", "...#... ..###.. ..###.. .##.##. .##.##. ##...## #######")

# --- s0ft_tiny: the title logo's code -------------------------------------------------------
# Every glyph is 3x5, so the font is monospaced on a 4x6 cell. Printable ASCII, nothing else:
# the zero is square to tell it from the round O, as there's no room for a slash.
TINY_SIZE = 6
TINY_HEIGHT = 5
T = {}


def tiny_glyph(chars: str, rows: str) -> None:
    lines = rows.split()
    for ch in chars:
        T[ch] = lines


tiny_glyph("Aa", ".#. #.# ### #.# #.#")
tiny_glyph("Bb", "##. #.# ##. #.# ##.")
tiny_glyph("Cc", ".## #.. #.. #.. .##")
tiny_glyph("Dd", "##. #.# #.# #.# ##.")
tiny_glyph("Ee", "### #.. ##. #.. ###")
tiny_glyph("Ff", "### #.. ##. #.. #..")
tiny_glyph("Gg", ".## #.. #.# #.# .##")
tiny_glyph("Hh", "#.# #.# ### #.# #.#")
tiny_glyph("Ii", "### .#. .#. .#. ###")
tiny_glyph("Jj", "..# ..# ..# #.# .#.")
tiny_glyph("Kk", "#.# #.# ##. #.# #.#")
tiny_glyph("Ll", "#.. #.. #.. #.. ###")
tiny_glyph("Mm", "#.# ### ### #.# #.#")
tiny_glyph("Nn", "##. #.# #.# #.# #.#")
tiny_glyph("Oo", ".#. #.# #.# #.# .#.")
tiny_glyph("Pp", "##. #.# ##. #.. #..")
tiny_glyph("Qq", ".#. #.# #.# ##. .##")
tiny_glyph("Rr", "##. #.# ##. #.# #.#")
tiny_glyph("Ss", ".## #.. .#. ..# ##.")
tiny_glyph("Tt", "### .#. .#. .#. .#.")
tiny_glyph("Uu", "#.# #.# #.# #.# ###")
tiny_glyph("Vv", "#.# #.# #.# #.# .#.")
tiny_glyph("Ww", "#.# #.# ### ### #.#")
tiny_glyph("Xx", "#.# #.# .#. #.# #.#")
tiny_glyph("Yy", "#.# #.# .#. .#. .#.")
tiny_glyph("Zz", "### ..# .#. #.. ###")
tiny_glyph("0", "### #.# #.# #.# ###")
tiny_glyph("1", ".#. ##. .#. .#. ###")
tiny_glyph("2", "##. ..# .#. #.. ###")
tiny_glyph("3", "##. ..# .#. ..# ##.")
tiny_glyph("4", "#.# #.# ### ..# ..#")
tiny_glyph("5", "### #.. ##. ..# ##.")
tiny_glyph("6", ".## #.. ### #.# ###")
tiny_glyph("7", "### ..# .#. .#. .#.")
tiny_glyph("8", "### #.# ### #.# ###")
tiny_glyph("9", "### #.# ### ..# ##.")
tiny_glyph(" ", "... ... ... ... ...")
tiny_glyph("!", ".#. .#. .#. ... .#.")
tiny_glyph("\"", "#.# #.# ... ... ...")
tiny_glyph("#", "#.# ### #.# ### #.#")
tiny_glyph("$", ".## ##. .#. .## ##.")
tiny_glyph("%", "#.# ..# .#. #.. #.#")
tiny_glyph("&", ".#. #.# .#. #.# .##")
tiny_glyph("'", ".#. .#. ... ... ...")
tiny_glyph("(", ".#. #.. #.. #.. .#.")
tiny_glyph(")", ".#. ..# ..# ..# .#.")
tiny_glyph("*", "... #.# .#. #.# ...")
tiny_glyph("+", "... .#. ### .#. ...")
tiny_glyph(",", "... ... ... .#. #..")
tiny_glyph("-", "... ... ### ... ...")
tiny_glyph(".", "... ... ... ... .#.")
tiny_glyph("/", "..# ..# .#. #.. #..")
tiny_glyph(":", "... .#. ... .#. ...")
tiny_glyph(";", "... .#. ... .#. #..")
tiny_glyph("<", "..# .#. #.. .#. ..#")
tiny_glyph("=", "... ### ... ### ...")
tiny_glyph(">", "#.. .#. ..# .#. #..")
tiny_glyph("?", "##. ..# .#. ... .#.")
tiny_glyph("@", ".#. #.# ### #.. .##")
tiny_glyph("[", "##. #.. #.. #.. ##.")
tiny_glyph("\\", "#.. #.. .#. ..# ..#")
tiny_glyph("]", ".## ..# ..# ..# .##")
tiny_glyph("^", ".#. #.# ... ... ...")
tiny_glyph("_", "... ... ... ... ###")
tiny_glyph("`", "#.. .#. ... ... ...")
tiny_glyph("{", ".## .#. ##. .#. .##")
tiny_glyph("|", ".#. .#. .#. .#. .#.")
tiny_glyph("}", "##. .#. .## .#. ##.")
tiny_glyph("~", "... .## ##. ... ...")

# --- s0ft_bold: the DOS windows' chunky letters ---------------------------------------------
# Cute and heavy, the C64 / EGA kind of weight: 8px capitals and 6px wide (M, W, m, w 7), every
# upright 2px, horizontals 1px, round letters with their corners cut; lowercase with a 6px
# x-height and 2px descenders. Rows 0-7 sit on the baseline, rows 8-9 are the descender.
# Every capital of the drive's haunting (title_menu.gd: KROATOAN and its tear's junk,
# #%&@$*/0) is as wide as C, so the path after it never moves.
BOLD_CAPS = 8
BOLD_LINE_HEIGHT = 11
BOLD_CELL_H = 10
B = {}


def bold_glyph(chars: str, rows: str) -> None:
    lines = rows.split()
    for ch in chars:
        B[ch] = lines


bold_glyph("A", ".####. ##..## ##..## ##..## ###### ##..## ##..## ##..##")
bold_glyph("B", "#####. ##..## ##..## #####. ##..## ##..## ##..## #####.")
bold_glyph("C", ".####. ##..## ##.... ##.... ##.... ##.... ##..## .####.")
bold_glyph("D", "####.. ##.##. ##..## ##..## ##..## ##..## ##.##. ####..")
bold_glyph("E", "###### ##.... ##.... #####. ##.... ##.... ##.... ######")
bold_glyph("F", "###### ##.... ##.... #####. ##.... ##.... ##.... ##....")
bold_glyph("G", ".####. ##..## ##.... ##.... ##.### ##..## ##..## .#####")
bold_glyph("H", "##..## ##..## ##..## ###### ##..## ##..## ##..## ##..##")
bold_glyph("I", "#### .##. .##. .##. .##. .##. .##. ####")
bold_glyph("J", "..#### ....## ....## ....## ....## ##..## ##..## .####.")
bold_glyph("K", "##..## ##.##. ####.. ###... ####.. ##.##. ##..## ##..##")
bold_glyph("L", "##.... ##.... ##.... ##.... ##.... ##.... ##.... ######")
bold_glyph("M", "##...## ###.### ####### ##.#.## ##...## ##...## ##...## ##...##")
bold_glyph("N", "##..## ###.## ###.## ###### ##.### ##.### ##..## ##..##")
bold_glyph("O", ".####. ##..## ##..## ##..## ##..## ##..## ##..## .####.")
bold_glyph("P", "#####. ##..## ##..## ##..## #####. ##.... ##.... ##....")
bold_glyph("Q", ".####. ##..## ##..## ##..## ##..## ##.### .####. ....##")
bold_glyph("R", "#####. ##..## ##..## ##..## #####. ##.##. ##..## ##..##")
bold_glyph("S", ".####. ##..## ##.... .####. ....## ....## ##..## .####.")
bold_glyph("T", "###### ..##.. ..##.. ..##.. ..##.. ..##.. ..##.. ..##..")
bold_glyph("U", "##..## ##..## ##..## ##..## ##..## ##..## ##..## .####.")
bold_glyph("V", "##..## ##..## ##..## ##..## ##..## ##..## .####. ..##..")
bold_glyph("W", "##...## ##...## ##...## ##...## ##.#.## ####### ###.### ##...##")
bold_glyph("X", "##..## ##..## .####. ..##.. ..##.. .####. ##..## ##..##")
bold_glyph("Y", "##..## ##..## ##..## .####. ..##.. ..##.. ..##.. ..##..")
bold_glyph("Z", "###### ....## ....## ...##. ..##.. .##... ##.... ######")

bold_glyph("a", "...... ...... .####. ....## .##### ##..## ##..## .#####")
bold_glyph("b", "##.... ##.... #####. ##..## ##..## ##..## ##..## #####.")
bold_glyph("c", "...... ...... .####. ##..## ##.... ##.... ##..## .####.")
bold_glyph("d", "....## ....## .##### ##..## ##..## ##..## ##..## .#####")
bold_glyph("e", "...... ...... .####. ##..## ###### ##.... ##.... .####.")
bold_glyph("f", "..### .##.. ####. .##.. .##.. .##.. .##.. .##..")
bold_glyph("g", "...... ...... .##### ##..## ##..## ##..## ##..## .##### ....## #####.")
bold_glyph("h", "##.... ##.... #####. ##..## ##..## ##..## ##..## ##..##")
bold_glyph("i", "## .. ## ## ## ## ## ##")
bold_glyph("j", "..## .... ..## ..## ..## ..## ..## ..## ..## ###.")
bold_glyph("k", "##.... ##.... ##..## ##.##. ####.. ####.. ##.##. ##..##")
bold_glyph("l", "##. ##. ##. ##. ##. ##. ##. .##")
bold_glyph("m", "....... ....... ######. ##.#.## ##.#.## ##.#.## ##.#.## ##.#.##")
bold_glyph("n", "...... ...... #####. ##..## ##..## ##..## ##..## ##..##")
bold_glyph("o", "...... ...... .####. ##..## ##..## ##..## ##..## .####.")
bold_glyph("p", "...... ...... #####. ##..## ##..## ##..## ##..## #####. ##.... ##....")
bold_glyph("q", "...... ...... .##### ##..## ##..## ##..## ##..## .##### ....## ....##")
bold_glyph("r", "..... ..... ##.## ###.. ##... ##... ##... ##...")
bold_glyph("s", "...... ...... .##### ##.... .####. ....## ....## #####.")
bold_glyph("t", ".##.. .##.. ####. .##.. .##.. .##.. .##.. ..###")
bold_glyph("u", "...... ...... ##..## ##..## ##..## ##..## ##..## .#####")
bold_glyph("v", "...... ...... ##..## ##..## ##..## ##..## .####. ..##..")
bold_glyph("w", "....... ....... ##...## ##...## ##.#.## ##.#.## ####### .##.##.")
bold_glyph("x", "...... ...... ##..## .####. ..##.. ..##.. .####. ##..##")
bold_glyph("y", "...... ...... ##..## ##..## ##..## ##..## ##..## .##### ....## #####.")
bold_glyph("z", "...... ...... ###### ...##. ..##.. .##... ##.... ######")

bold_glyph("0", ".####. ##..## ##.### ##.### ###.## ###.## ##..## .####.")
bold_glyph("1", "..##.. .###.. ..##.. ..##.. ..##.. ..##.. ..##.. ######")
bold_glyph("2", ".####. ##..## ....## ...##. ..##.. .##... ##.... ######")
bold_glyph("3", ".####. ##..## ....## ..###. ....## ....## ##..## .####.")
bold_glyph("4", "##..## ##..## ##..## ###### ....## ....## ....## ....##")
bold_glyph("5", "###### ##.... ##.... #####. ....## ....## ##..## .####.")
bold_glyph("6", ".####. ##.... ##.... #####. ##..## ##..## ##..## .####.")
bold_glyph("7", "###### ....## ....## ...##. ..##.. ..##.. ..##.. ..##..")
bold_glyph("8", ".####. ##..## ##..## .####. ##..## ##..## ##..## .####.")
bold_glyph("9", ".####. ##..## ##..## ##..## .##### ....## ....## .####.")

bold_glyph(" ", ".... .... .... .... .... .... .... ....")
bold_glyph("!", "## ## ## ## ## .. ## ##")
bold_glyph("?", ".####. ##..## ....## ...##. ..##.. ...... ..##.. ..##..")
bold_glyph(".", ".. .. .. .. .. .. ## ##")
bold_glyph(",", "... ... ... ... ... ... .## .## ##.")
bold_glyph(":", ".. .. ## ## .. .. ## ##")
bold_glyph(";", "... ... .## .## ... ... .## .## ##.")
bold_glyph("'’‘", "## ## ## .. .. .. .. ..")
bold_glyph("\"“”", "##.## ##.## ##.## ..... ..... ..... ..... .....")
bold_glyph("`", "##. .## ... ... ... ... ... ...")
bold_glyph("-", "..... ..... ..... ..... ##### ..... ..... .....")
bold_glyph("—", "........ ........ ........ ........ ######## ........ ........ ........")
bold_glyph("_", "...... ...... ...... ...... ...... ...... ...... ...... ######")
bold_glyph("+", "...... ...... ..##.. ..##.. ###### ..##.. ..##.. ......")
bold_glyph("=", "..... ..... ..... ##### ..... ##### ..... .....")
bold_glyph("*", "...... ...... .#..#. ..##.. ###### ..##.. .#..#. ......")
bold_glyph("/", "....## ...##. ...##. ..##.. ..##.. .##... .##... ##....")
bold_glyph("\\", "##.... .##... .##... ..##.. ..##.. ...##. ...##. ....##")
bold_glyph("|", "## ## ## ## ## ## ## ## ## ##")
bold_glyph("(", ".## ##. ##. ##. ##. ##. ##. .##")
bold_glyph(")", "##. .## .## .## .## .## .## ##.")
bold_glyph("[", "### ##. ##. ##. ##. ##. ##. ###")
bold_glyph("]", "### .## .## .## .## .## .## ###")
bold_glyph("{", "..## .##. .##. ##.. .##. .##. .##. ..##")
bold_glyph("}", "##.. .##. .##. ..## .##. .##. .##. ##..")
bold_glyph("<", "..... ...## ..##. .##.. ##... .##.. ..##. ...##")
bold_glyph(">", "..... ##... .##.. ..##. ...## ..##. .##.. ##...")
bold_glyph("#", ".#..#. .#..#. ###### .#..#. .#..#. ###### .#..#. .#..#.")
bold_glyph("%", "##...# ##..## ...##. ..##.. ..##.. .##... ##..## #...##")
bold_glyph("&", ".###.. ##.##. ##.##. .###.. ####.# ##.##. ##..## .###.#")
bold_glyph("@", ".####. ##..## ##.### ##.#.# ##.### ##.... ##...# .####.")
bold_glyph("$", "..##.. .##### ##.... .####. ....## ....## #####. ..##..")
bold_glyph("^", "..##.. .####. ##..## ...... ...... ...... ...... ......")
bold_glyph("~", "...... ...... ...... .###.# ##.### ...... ...... ......")
bold_glyph("…", "........ ........ ........ ........ ........ ........ ##.##.## ##.##.##")
bold_glyph("•", ".... .... .##. #### #### .##. .... ....")
bold_glyph("×", "...... ...... ##..## .####. ..##.. .####. ##..## ......")
bold_glyph("←", "....... ....... ..#.... .##.... ####### .##.... ..#.... .......")
bold_glyph("→", "....... ....... ....#.. ....##. ####### ....##. ....#.. .......")
bold_glyph("↑", "..##.. .####. ###### ..##.. ..##.. ..##.. ..##.. ..##..")
bold_glyph("↓", "..##.. ..##.. ..##.. ..##.. ..##.. ###### .####. ..##..")


def stretch_key(rows: list, at: int) -> list:
    """A keycap glyph a row taller (s0ft_key's 7 rows to s0ft_bold's 8): row `at` doubled."""
    return rows[:at + 1] + rows[at:]


# The keycap letters for s0ft_bold: s0ft_key's, each doubling its row 5 (the lower half's
# upright) unless another row stretches it better.
KEY_STRETCH = {"V": 4, "v": 4, "W": 2, "w": 2, "K": 6, "k": 6, "?": 4, ".": 4, "✕": 3, "○": 3, "□": 3}
BK = {ch: stretch_key(rows, KEY_STRETCH.get(ch, 5)) for ch, rows in K.items()}
for ch in "✕○□△":  # the PlayStation shapes in the body letters too
    B[ch] = BK[ch]

# Keys named inside a sentence ("[F] take", "Reboot (R)") use the same letters, so every
# font also carries a copy of the keycap font in the Private Use Area: printable ASCII at
# INLINE_KEY_BASE + its code, the PlayStation shapes at INLINE_KEY_BASE + 0x80 + their
# place in INLINE_KEY_SHAPES. Settings.keycap_text() swaps a key's name onto them; keep
# both numbers in sync with Settings.
INLINE_KEY_BASE = 0xE000
INLINE_KEY_SHAPES = "✕○□△"


def inline_keys(body: dict = G, caps: dict = K) -> dict:
    keys = {**body, **caps}
    inline = {chr(INLINE_KEY_BASE + code): keys[chr(code)] for code in range(0x20, 0x7F) if chr(code) in keys}
    for i, ch in enumerate(INLINE_KEY_SHAPES):
        inline[chr(INLINE_KEY_BASE + 0x80 + i)] = keys[ch]
    return inline


def to_pixels(rows: list) -> set:
    return {(x, y) for y, row in enumerate(rows) for x, ch in enumerate(row) if ch == "#"}


def corrupt(ch: str, pixels: set, width: int, cap_rows: int = 7, cell_height: int = CELL_H) -> tuple:
    """Deterministic decay for the corrupt variant: a dead pixel or two, a row that
    slipped sideways, a stray bit. Returns (pixels, width)."""
    rng = random.Random(ord(ch) * 7919)
    pixels = set(pixels)
    if not pixels:
        return pixels, width
    for _ in range(rng.choice((1, 1, 2))):           # dead pixels
        if len(pixels) > 4:
            pixels.discard(rng.choice(sorted(pixels)))
    if rng.random() < 0.55:                          # a slice slips 1px right
        y = rng.randrange(0, cap_rows)
        row = sorted(p for p in pixels if p[1] == y)
        pixels -= set(row)
        pixels |= {(x + 1, y) for x, y in row}
        width = max(width, max((x for x, _ in pixels), default=0) + 1)
    if rng.random() < 0.4:                           # stray bit nearby
        x, y = rng.choice(sorted(pixels))
        stray = (x + rng.choice((-1, 1)), y + rng.choice((-1, 1)))
        if 0 <= stray[0] < width and 0 <= stray[1] < cell_height:
            pixels.add(stray)
    return pixels, width


def build(name: str, glyphs: dict, decayed: bool = False, size: int = SIZE, line_height: int = LINE_HEIGHT,
          top_pad: int = TOP_PAD, base: int = BASE, cell_height: int = CELL_H) -> None:
    order = sorted(glyphs.keys(), key=ord)
    atlas = Image.new("RGBA", (256, 128), (0, 0, 0, 0))
    x = y = 1
    lines = []
    for ch in order:
        rows = glyphs[ch]
        width = max(len(r) for r in rows)
        pixels = to_pixels(rows)
        if decayed and ch != " ":
            pixels, width = corrupt(ch, pixels, width, base - top_pad, cell_height)
        if x + width + 1 > atlas.width:
            x, y = 1, y + cell_height + 1
        assert y + cell_height < atlas.height, f"{name} overflows its atlas"
        for px, py in pixels:
            atlas.putpixel((x + px, y + py), (255, 255, 255, 255))
        advance = len(rows[0]) + 1
        lines.append(f"char id={ord(ch)} x={x} y={y} width={width} height={cell_height} "
                     f"xoffset=0 yoffset={top_pad} xadvance={advance} page=0 chnl=15")
        x += width + 2
    header = [
        f'info face="{name}" size={size} bold=0 italic=0 charset="" unicode=1 stretchH=100 '
        f'smooth=0 aa=1 padding=0,0,0,0 spacing=1,1',
        f"common lineHeight={line_height} base={base} scaleW={atlas.width} scaleH={atlas.height} "
        f"pages=1 packed=0",
        f'page id=0 file="{name}.png"',
        f"chars count={len(lines)}",
    ]
    atlas.save(OUT / f"{name}.png")
    (OUT / f"{name}.fnt").write_text("\n".join(header + lines) + "\n", encoding="utf-8", newline="\n")
    print("wrote", f"{name}.fnt", f"({len(lines)} glyphs)")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for ch, rows in list(G.items()) + list(K.items()):  # every row of a glyph must be the same width
        assert len({len(r) for r in rows}) == 1, f"ragged glyph {ch!r}"
        assert len(rows) in (7, 8, 9), f"glyph {ch!r} has {len(rows)} rows"
    for ch, rows in T.items():  # monospaced: the logo's code keeps to its grid
        assert len(rows) == TINY_HEIGHT and {len(r) for r in rows} == {3}, f"tiny glyph {ch!r} isn't 3x5"
    assert not set(map(chr, range(0x20, 0x7F))) - set(T), "s0ft_tiny should have all of printable ASCII"
    for ch, rows in list(B.items()) + list(BK.items()):
        assert len({len(r) for r in rows}) == 1, f"ragged bold glyph {ch!r}"
        assert len(rows) in (BOLD_CAPS, BOLD_CAPS + 1, BOLD_CAPS + 2), f"bold glyph {ch!r} has {len(rows)} rows"
    assert not set(G) - set(B), f"s0ft_bold is missing {sorted(set(G) - set(B))}"
    haunted = "C" + "KROATOAN" + "#%&@$*/0"  # (title_menu.gd: HAUNT_WORD, TEAR_JUNK)
    assert len({len(B[ch][0]) for ch in haunted}) == 1, "the drive's haunting letters must all be as wide as C"
    inline = inline_keys()
    build("s0ft", {**G, **inline})
    build("s0ft_corrupt", {**G, **inline}, decayed=True)
    build("s0ft_key", {**G, **K, **inline})
    tiny = dict(size=TINY_SIZE, line_height=TINY_SIZE, top_pad=0, base=TINY_HEIGHT, cell_height=TINY_HEIGHT)
    build("s0ft_tiny", T, **tiny)
    build("s0ft_tiny_corrupt", T, decayed=True, **tiny)
    bold_inline = inline_keys(B, BK)
    bold = dict(line_height=BOLD_LINE_HEIGHT, top_pad=TOP_PAD, base=TOP_PAD + BOLD_CAPS, cell_height=BOLD_CELL_H)
    build("s0ft_bold", {**B, **bold_inline}, **bold)
    build("s0ft_bold_corrupt", {**B, **bold_inline}, decayed=True, **bold)
    build("s0ft_bold_key", {**B, **BK, **bold_inline}, **bold)
