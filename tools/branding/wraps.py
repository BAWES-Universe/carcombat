"""Rebuild the six Night Shift body wraps. Original artwork, CC0 1.0.

From repo root: python3 tools/branding/wraps.py (Inkscape 1.4).
The atlas is a projection template in car metres. At 220 px/m, the
upper 512 rows hold the bonnet and deck, rotated for the chase view.
The remainder covers both sides, with separate space for the end caps.
Keep these coordinates in sync with night_paint.gdshader.
"""
import subprocess
import tempfile
from pathlib import Path

# Race number, lacquer, shadow, main ink, highlight, foil.
PAINT = {
    "hero":   ("27", "#8f0e21", "#250f22", "#ff3828", "#ffad44", "#fff0c8"),
    "raider": ("13", "#40228d", "#1d103b", "#fb2075", "#36f0e4", "#fff5dc"),
    "scrap":  ("64", "#06646d", "#092838", "#fd6022", "#ffcb54", "#fff6c6"),
    "desert": ("81", "#183d9b", "#071843", "#ff952a", "#ffda57", "#fff6e2"),
    "police": ("05", "#166ebc", "#081f4d", "#18d4db", "#ffac38", "#f6ffff"),
    "toxic":  ("39", "#07694f", "#172038", "#beff36", "#00efc4", "#f5ffda"),
}

# Own block-cut motorsport lettering, no font required.
LETTERS = {
    "0": "M13 0H60L70 11V88L59 100H10L0 88V12Z M23 21V79H47V21Z",
    "1": "M0 17L24 0H50V80H68V100H0V80H24V25L0 39Z",
    "2": "M0 10L11 0H59L70 10V48L58 59L23 66V79H70V100H0V59L11 48L47 41V21H23V33H0Z",
    "3": "M0 0H59L70 10V39L60 50L70 60V89L59 100H0V79H47V61H15V39H47V21H0Z",
    "4": "M0 0H23V50H43V0H66V50H73V71H66V100H43V71H0Z",
    "5": "M0 0H69V21H23V37H60L70 47V89L59 100H0V79H47V58H0Z",
    "6": "M12 0H70V21H23V37H60L70 47V89L59 100H10L0 89V12Z M23 58V79H47V58Z",
    "7": "M0 0H70V23L35 100H9L46 21H0Z",
    "8": "M12 0H59L70 10V40L61 50L70 59V89L59 100H11L0 89V59L10 50L0 40V11Z M23 20V39H47V20Z M23 61V80H47V61Z",
    "9": "M11 0H59L70 10V88L59 100H0V79H47V63H10L0 53V11Z M23 21V42H47V21Z",
    "K": "M0 0H23V40L46 0H72L43 48L73 100H45L23 59V100H0Z",
    "W": "M0 0H17L20 64L29 19H41L50 64L54 0H71L63 100H43L35 63L27 100H8Z",
    "T": "M0 0H70V23H47V100H23V23H0Z",
}


class Plate:
    def __init__(self, variant):
        self.variant = variant
        self.number, self.base, self.ink, self.main, self.light, self.foil = PAINT[variant]
        self.svg = []

    def path(self, d, fill, stroke="none", width=1):
        self.svg.append(f'<path fill="{fill}" fill-rule="evenodd" stroke="{stroke}" stroke-width="{width}" d="{d}"/>')

    def line(self, d, color, width):
        self.path(d, "none", color, width)

    def circle(self, x, y, r, fill, stroke="none", width=1):
        self.svg.append(f'<circle cx="{x}" cy="{y}" r="{r}" fill="{fill}" stroke="{stroke}" stroke-width="{width}"/>')

    def group(self, transform):
        self.svg.append(f'<g transform="{transform}">')

    def end(self):
        self.svg.append('</g>')

    def letters(self, x, y, text, scale, color):
        self.group(f'translate({x} {y}) scale({scale})')
        for i, letter in enumerate(text):
            self.group(f'translate({i * 82} 0)')
            self.path(LETTERS[letter], color)
            self.end()
        self.end()

    def weave(self, x, y, count, step):
        """Stepped diamonds and fine parallel stripes inspired by al-Sadu textiles."""
        self.group(f'translate({x} {y}) scale({step / 48})')
        self.path(f'M-30 0H30V{48 * count}H-30Z', self.ink)
        for s in (-1, 1):
            for w, a, col in [(4, 27, self.foil), (3, 21, self.main)]:
                self.line(f'M{a*s} 0v{48 * count}', col, w)
        for i in range(count):
            self.group(f'translate(0 {24 + i * 48})')
            self.path('M0 -22L18 0L0 22L-18 0Z', self.foil)
            self.path('M0 -16H4V-10H10V-4H15V4H10V10H4V16H-4V10H-10V4H-15V-4H-10V-10H-4V-16Z', self.main)
            self.path('M0 -7L6 0L0 7L-6 0Z', self.ink if i % 2 else self.light)
            self.end()
        self.end()

    def top(self):
        base, ink, main, light, foil = self.base, self.ink, self.main, self.light, self.foil
        self.group("translate(0 512) rotate(-90)")
        self.path("M0 0H512V1024H0Z", base)
        self.path("M106 0H406L361 430L475 1024H37L151 430Z", ink)
        # Port and starboard motifs wrap the deck and repeat at the nose.
        for side in (-1, 1):
            self.group(f'translate(256 0) scale({side} 1)')
            if self.variant == "hero":
                self.path("M0 0H238V78L192 213L209 449L180 651L252 968V1024H87L52 681L121 338L43 180Z", main)
                self.path("M201 89L228 19L235 393L191 602L209 368L183 485Z", light)
                self.path("M190 436L227 644L198 565L244 854L158 674Z", ink)
                self.path("M0 0H61L44 84L54 100L0 223Z", light)
                self.line("M13 88L53 209V941", foil, 5)
                self.weave(107, 7, 18, 56)
            elif self.variant == "raider":
                self.path("M256 0H66L120 248L54 207L151 566L99 421L153 942L256 832V688L180 752L140 426L224 517L167 154Z", main)
                self.path("M19 0H51L117 280L76 242L122 427L48 209L108 251Z", foil)
                self.path("M221 0H256V80L203 186L238 483L195 325L227 629L156 258L174 292L137 155Z", light)
                self.path("M3 320L112 645L78 565L121 1024H40L55 832Z", light)
                self.path("M21 44L94 245L0 137V70Z", base)
                for j in range(12):
                    self.path(f'M246 {580+j*21}l-74 40v-10l74 -40Z', foil if j < 3 else main)
            elif self.variant == "scrap":
                self.path("M0 0H180L224 447L204 481V1024H83L60 513L90 273L0 215Z", main)
                self.path("M2 0H111L89 171L0 211Z", ink)
                self.line("M4 203L103 249V725L155 830V1024", foil, 11)
                self.line("M112 268V715L166 823V1024", ink, 5)
                for j in range(13):
                    self.path(f'M132 {j*81}l65 -37v41l-65 37Z', ink)
                self.circle(0, 125, 66, "none", light, 9)
                self.path("M0 57H9V123H40V114L59 125L40 139V131H9V163Q31 155 45 141L51 151L0 183Z", foil)
                self.circle(0, 86, 11, ink, foil, 5)
            elif self.variant == "desert":
                self.path("M0 57Q138 106 250 6V383L158 549L242 787V996H66L102 765L135 480L0 260Z", main)
                for i in range(6):
                    self.line(f'M0 {257+i*16}Q78 {279+i*16} 148 {205+i*22}T255 {168+i*25}', light if i % 2 else foil, 5)
                    self.line(f'M0 {1027-i*27}Q112 {1038-i*33} 224 {800-i*28}T245 {532-i*24}', ink, 12)
                # Hawk rising from the sand.
                self.path("M0 50L38 114L126 66L207 49L133 111L61 147L38 142L78 172L174 115L127 173L63 206L22 177L52 220L0 240Z", ink)
                self.path("M0 97L50 151L27 143L0 198Z M54 127L178 64L138 101L74 134Z", foil)
                self.path("M205 319L108 687L85 638L167 356Z", light)
                self.path("M228 213L170 580L181 556L161 726L213 578Z", ink)
            elif self.variant == "police":
                self.path("M0 0H204L154 86L239 430L190 938L248 969L216 1024H33L89 750L59 397L0 286Z", main)
                self.path("M210 174Q80 243 184 460Q272 682 129 962H215Q110 688 216 433Z", foil)
                self.path("M229 235Q79 318 94 503T98 900Q162 749 123 569T229 235Z", ink)
                for j in range(3):
                    self.line(f'M4 {272+j*19}Q56 {216+j*23} 150 {273+j*19}T234 {229+j*21}', foil, 8)
                self.circle(0, 148, 93, ink, foil, 9)
            elif self.variant == "toxic":
                self.path("M0 59H148V159L217 243V446L144 511L184 563V722L97 830V1012H49V799L141 703L89 656V470L35 412L72 208Z", main)
                self.line("M220 0V159L243 202V445L181 510L213 542V720L130 837V1018", light, 10)
                for y in range(0, 1024, 47):
                    for k in range(3):
                        self.group(f'translate({84+k*41} {y+23*(k%2)})')
                        self.path("M-24 0L-12 -21H12L24 0L12 21H-12Z", ink if (y//47+k)%4 else base)
                        self.end()
                self.path("M0 30C74 135 156 213 0 268Z", main, ink, 10)
                self.path("M0 106C42 146 59 206 0 230Z", ink)
            self.end()
        if self.variant == "police":
            # Three water towers on Gulf Road. The smaller sphere is the viewing deck.
            self.circle(218, 132, 43, light)
            for x, tip, globes in [(260, 44, [(119, 14), (175, 26)]), (304, 93, [(176, 17)]), (215, 94, [])]:
                self.path(f'M{x} {tip}L{x+10} 234H{x-10}Z', foil)
                for y, r in globes:
                    self.circle(x, y, r, main, foil, 4)
                    self.line(f'M{x-r} {y}h{r*2}', ink, 3)
        # The spoiler on Inferno and Raider reads normally in chase view.
        if self.variant in ("hero", "raider"):
            self.path("M124 910H398L380 992H110Z", ink)
            self.letters(186, 930, "KWT", .45, foil)
            self.letters(299, 930, self.number, .45, light)
        self.end()

    def flanks(self):
        base, ink, main, light, foil = self.base, self.ink, self.main, self.light, self.foil
        self.path("M0 512H1024V1024H0Z", base)
        # Shoulder silhouettes, kept clear of the racing number at the door.
        if self.variant == "hero":
            self.path("M0 769V573H1024L884 646L935 599L694 694L782 630L551 753L285 653L322 694Z", main)
            self.group("translate(14 642) rotate(-82)")
            self.weave(0, 0, 18, 60)
            self.end()
            self.group("translate(495 724) rotate(-104)")
            self.weave(0, 0, 11, 48)
            self.end()
        elif self.variant == "raider":
            self.path("M0 570L263 648L108 568L416 642L354 588L558 652L699 580L631 626L1024 546V598L771 666L887 607L619 708L754 700L530 756Z", main)
            self.path("M0 608L345 642L286 615L439 672L405 644L638 711L393 682L437 696L0 631Z", light)
            for i in range(10):
                self.path(f'M{635+i*36} 679l26 -56h17l-26 56Z', foil)
        elif self.variant == "scrap":
            self.path("M0 579H1024V629L647 675L539 768H195L260 677L0 651Z", main)
            self.path("M0 601H1024V628H0Z", light)
            for i in range(19):
                self.path(f'M{i*58} 601h29l-46 47h-29Z', ink)
            self.line("M0 668H316L392 722H639L752 650H1024", foil, 10)
        elif self.variant == "desert":
            self.path("M0 574H1024V645Q866 594 636 701T275 673T0 693Z", main)
            for i in range(6):
                y = 597 + i * 20
                self.line(f'M-50 {y}Q169 {y-32} 312 {y+37}T589 {y+8}T983 {y-21}', light if i < 3 else foil, 6)
            self.path("M168 526L298 601L178 559L415 705L366 648L469 694L581 636L512 709L344 725Z", ink)
        elif self.variant == "police":
            self.path("M0 590H1024V719H0Z", main)
            self.path("M0 594Q158 607 296 642T583 658T1024 611V637Q788 623 616 700T288 687T0 644Z", foil)
            self.path("M0 624L288 682L564 728L822 691L636 752H0Z", ink)
            self.line("M0 598Q183 591 337 618T588 641T1024 601", light, 10)
        elif self.variant == "toxic":
            self.path("M0 580H1024V631H789L662 721H418L306 635H0Z", main)
            for i in range(24):
                self.group(f'translate({43*i} {623+12*int(8<i<16)})')
                self.path("M-24 0L-12 -21H12L24 0L12 21H-12Z", ink, light, 2)
                self.circle(0, 0, 12 if i%4 else 5, main)
                self.end()
            self.line("M0 663H303L392 731H689L760 678H1024", light, 10)
        # Body number plate, set just above the steel rocker.
        self.group("translate(512 673) skewX(-12)")
        self.path("M-86 -66H90V54L78 66H-86Z", ink, foil, 5)
        self.path("M-78 -57H73L79 -50V48L69 58H-78Z", foil)
        self.letters(-62, -44, self.number, .86, ink)
        self.path("M-77 -55H-65V55H-77Z M67 -55H77V43L67 54Z", main)
        self.end()
        self.path("M0 512H1024V590H0Z", ink)
        self.path("M0 578H1024V589H0Z M0 530H1024V540H0Z", light)
        for k in range(4):
            self.path(f'M{383+k*12} 546h7l-10 26h-7Z M{600+k*12} 546h7l-10 26h-7Z', main)
        self.letters(447, 545, "KWT", .28, foil)
        self.letters(522, 545, "965", .28, light)
        # Tail and nose. End cap horizontal trim at local y=0.09.
        self.path("M0 795H1024V1024H0Z", ink)
        self.path("M0 825H1024V867H0Z M0 922H1024V935H0Z", main)
        self.group("translate(0 891) rotate(-90)")
        self.weave(0, 0, 32, 32)
        self.end()

    def render(self):
        self.top()
        self.flanks()
        return '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024">' + ''.join(self.svg) + '</svg>'


def main():
    path = Path(__file__).resolve().parents[2] / "assets/livery"
    path.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as work:
        svg = Path(work) / "wrap.svg"
        for variant in PAINT:
            svg.write_text(Plate(variant).render())
            subprocess.run(["inkscape", str(svg), "--export-area-page", "--export-png-color-mode=RGB_8",
                            f"--export-filename={path / (variant + '.png')}"], check=True)


if __name__ == "__main__":
    main()
