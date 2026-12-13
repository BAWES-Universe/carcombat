"""Legacy helmet prototypes for Junkyard Heat. CC0.
Run python3 tools/branding/drivers.py with Inkscape installed to regenerate PNGs.
"""
from pathlib import Path
import subprocess
import tempfile

dest = Path(__file__).resolve().parents[2] / "build/legacy-helmets"
dest.mkdir(parents=True, exist_ok=True)
# Base, mid, gloss, racing stripe, face midtone, shadow and ink.
colours = {
    "hero":   "6b160e ea3916 ff863a fff3d9 d4864d 8c3824 29151d",
    "raider": "100f26 33244f 675782 ffb12a b86a37 772f1c 281324",
    "scrap":  "272925 65743d b7bf79 ffd049 9b542c 642622 24171b",
    "desert": "956347 e5b477 fff2ca b82c1c c57a47 793321 361815",
    "police": "0a254e 125389 51b1de e6ffff b57247 6b2c22 283140",
    "toxic":  "30331a 89ba19 d1fa4c 112934 d58961 893822 2a1726",
}

def portrait(style, scheme):
    base, mid, gloss, mark, skin, shadow, ink = ['#' + col for col in scheme.split()]
    dark = '#08111d'
    pearl = '#fff6df'
    edge = '#aec9d5'
    tilt = dict(hero=5, raider=-9, scrap=3, desert=-6, police=0, toxic=6)[style]
    visor = style in ('police', 'toxic')
    svg = ['<svg width="400" height="400" viewBox="0 0 400 400" xmlns="http://www.w3.org/2000/svg">']
    def path(d, fill, w=0, color=dark, opacity=1):
        svg.append(f'<path d="{d}" fill="{fill}" stroke="{color}" stroke-width="{w}" stroke-linejoin="round" opacity="{opacity}"/>')
    def disk(x, y, r, fill, w=0):
        svg.append(f'<circle cx="{x}" cy="{y}" r="{r}" stroke="{dark}" stroke-width="{w}" fill="{fill}"/>')

    # Shoulder plates, seat belt and collar.
    path("M2 407L14 366 108 309 137 280 278 284 302 316 372 353 414 408Z",dark,9)
    path("M8 399L24 362 116 313 78 402ZM323 334L393 366 405 404 348 402Z",mid)
    path("M19 386L28 365 87 333 63 358ZM348 344L391 365 398 380Z",gloss)
    path("M58 406L107 318 129 298 167 391Z M348 409L317 320 270 302 259 400Z",base,8)
    for side in (-1,1):
        svg.append(f'<g transform="translate(200 0) scale({side} 1)">')
        path("M88 336L107 342 127 407 103 406Z",mark)
        path("M55 354L63 345 86 405 75 406Z",edge)
        for y in range(346,392,10):
            x = (y-345)*0.34+101
            path(f"M{x} {y}l-4 5 7 3 4-4Z",mid)
        svg.append('</g>')
    svg.append(f'<g transform="rotate({tilt} 200 224)">')
    path("M83 296L116 271 287 279 313 319 276 380 208 419 125 371Z",dark,6)
    path("M130 322L278 311 280 345 213 388 172 374Z",ink)
    # Helmet silhouette. Hard, cut-paper shadow and back rim.
    path("M62 208Q42 128 91 72Q133 15 223 22Q300 25 330 89Q355 125 337 217L353 247 325 293 259 334 191 350 116 324 57 255Z",base,10)
    path("M65 193Q47 98 131 46L95 93 86 160 91 229 114 305 71 262Z",gloss)
    path("M76 154Q86 56 173 35Q292 12 326 98L285 127 130 138Z",mid)
    path("M101 108Q126 30 240 31L171 55 155 82Z",gloss)
    path("M116 80Q153 29 234 31L191 39 161 52Z",pearl)
    if style == "hero":
        path("M111 117L152 77 138 113 213 42 186 88 267 45 238 104Z",mark)
    elif style == "raider":
        path("M52 149L81 85 144 54 114 94 259 26 194 107 317 75 292 113Z",mark)
        path("M94 117L185 75 159 112Z",base)
    elif style == "scrap":
        path("M58 136L89 72 120 71 191 25 275 27 291 56 311 71 327 108 212 135Z",'#31413b',7)
        for x in range(128,282,30):
            path(f"M{x} 90l27-44h18l-26 44Z",mark)
        for x in (90,303):
            disk(x,97,7,edge,3)
    elif style == "desert":
        path("M86 105L178 38 198 35 170 69 247 31 224 63 292 49 290 108Z",mark)
        for x in range(140,275,30):
            path(f"M{x} 78l14-14 14 14-14 14z",gloss)
    elif style == "police":
        path("M72 109L167 34 136 82 179 64 253 34 232 78 293 56 303 104Z",mark)
    else:
        path("M107 107L158 68 232 29 229 52 268 43 278 107Z",mark)
        for x in (203,253):
            disk(x,71,19,edge,6)
            disk(x,71,10,dark)
    # Visor gasket and warm reflected light.
    path("M77 143Q167 93 317 111L338 133 325 218 260 257 152 243 104 203Z",dark,6)
    path("M103 159Q179 114 306 123L329 143 320 198 250 242 161 231Z",shadow)
    path("M119 158L166 142 208 149 234 158 273 133 310 131 325 153 289 217 253 225 186 215 166 185Z",skin)
    path("M121 161L182 130 219 143 240 139 301 126 282 143 246 162 205 162 173 148Z",shadow)
    path("M228 159L238 162 247 186 258 205 227 202 236 181Z",'#f4ad70')
    path("M244 187L261 206 241 211 251 204Z",shadow)
    path("M153 193L191 199 212 188 203 208 159 207Z",shadow)
    # Focused eyes and heavy brows. Facial details, scars and eyewear vary by pilot.
    shift = {"hero":-3, "desert":-10, "scrap":-3, "raider":4, "police":-4, "toxic":-7}[style]
    for x,y,scale,flip in [(184,173,1,1),(283,166,.76,-1)]:
        svg.append(f'<g transform="translate({x} {y}) scale({scale*flip} {scale})">')
        path("M-39-6L-30 8Q-16 19 9 14L34 10 23-1-8-11Z",ink)
        path("M-29-2Q-10-9 15 1L26 8 2 12-17 9Z",pearl)
        pupil = 2 + shift * flip
        disk(pupil,2,11,ink)
        disk(pupil,3,7,'#ac5921')
        disk(pupil,1,5,dark)
        disk(pupil+4,-2,2.7,pearl)
        path("M-40-6Q-19-22 16-6L31 5 3-4-26-6-22 3Z",ink)
        path("M-39-14L-20-27 2-24 39-12 42-4 15-8-18-17Z",ink)
        if style in ('hero','toxic','desert'):
            path("M-42-12L-28-9-36-17-17-8-19-5-29-3Z",ink)
        else:
            path("M-34-20L-19-31 31-17 41-9Z",ink)
            path("M-29 13L-21 20 3 23-19 17Z",shadow)
        svg.append('</g>')
    if style in ('scrap','raider'):
        path("M167 129L176 143 168 154 181 201 166 184 162 152Z",'#ffb48f')
    if visor:
        path("M107 153Q178 111 305 123L332 137 324 207 244 235 151 225Z",
             '#40d6fd' if style=='police' else '#e1fe66',0,dark,.38)
        path("M144 143L202 129 144 204 121 181Z M221 126L240 125 174 214 158 210Z M289 121L315 124 254 214 233 214Z",pearl,opacity=.38)
    # Brow guard, visor hinge, chin intake and seat collar.
    path("M73 150L91 109Q167 71 330 92L357 104 340 118Q211 102 108 152L97 173Z",base,7)
    path("M94 122Q164 81 333 95L342 100Q223 92 112 135Z",mark)
    path("M78 192L114 158 138 197 201 213 254 209 304 198 326 172 338 192 332 228 356 247 328 291 263 331 192 349 123 321Z",mid,8)
    path("M122 203L196 228 250 229 307 212 328 185 303 239 208 253 153 246Z",gloss)
    path("M96 211L146 278 223 305 296 281 268 324 191 342 127 318Z",base)
    path("M101 212L173 252 234 259 217 269 166 265 185 277 242 291 194 291 151 274Z",mark)
    path("M124 277L194 317 237 321 191 331 138 306Z",ink)
    path("M216 243L304 228 337 212 350 249 326 287 260 323 228 300 251 264Z",base,6)
    path("M227 243L307 229 333 217 327 229 248 254Z",gloss)
    path("M264 262L334 239 315 280 270 299 246 291Z",dark)
    for j in range(3):
        path(f"M{269-j*4} {267+j*12}l{54-j*3} -20 -4 7 -54 21Z",mark)
    disk(95,179,39,'#31413b' if style=='scrap' else base,7)
    disk(95,179,27,mark,5)
    disk(95,179,16,ink)
    disk(95,179,8,edge)
    path("M99 225L132 269 132 294 104 266 77 221Z",ink)
    if style in ('scrap','toxic'):
        disk(210,274,31,dark,4)
        disk(210,274,23,mark)
        for k in range(3):
            path(f"M191 {262+k*8}l34 2v5l-34-2Z",ink)
    if style == 'desert':
        path("M78 133L125 86Q257 57 385 89L338 109Q204 89 78 133Z",mark,6)
        path("M97 118L133 90 242 77 170 94Z",gloss)
    if style == 'police':
        path("M75 213L52 148 53 54 61 53 72 137Z",dark)
        path("M73 183L66 252 154 295", 'none',9,dark)
        disk(154,295,12,'#4a5665',5)
    svg.append('</g></svg>')
    return ''.join(svg)

with tempfile.TemporaryDirectory() as tmp:
    for style, scheme in colours.items():
        path = Path(tmp)/'driver.svg'
        path.write_text(portrait(style, scheme))
        subprocess.run(['inkscape', str(path), '-o', str(dest / (style+'.png'))], check=True)
