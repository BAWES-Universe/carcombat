"""Original pit lane prints for Junkyard Heat. CC0.

Run with Python 3 and Inkscape 1.4. The dimensions and crops line up with
driver_faces.gd. The invitations and body paint live in challengers.gd.
No typeface, linked photographs or other external assets are used here.
"""
import json
from pathlib import Path
import subprocess
import tempfile
from math import cos, sin

ROOT = Path(__file__).resolve().parents[2]
INK = "0c101e"
LIGHT = "fff0ce"
VETERANS = [
    ("hero", "cf3227", "ffad42"), ("raider", "362a68", "22e6f2"),
    ("scrap", "656732", "ff9a29"), ("desert", "eba124", "df3928"),
    ("police", "215185", "dae4ce"), ("toxic", "4a355a", "c9ed32"),
]
GUESTS = [(a.lower(), p, trim) for a, _, _, _, _, p, trim in
          (json.loads(line.strip().rstrip(",")) for line in
           (ROOT / "scripts/game/challengers.gd").read_text().splitlines()
           if line.lstrip().startswith('["'))]
# Individual cast directions. Side, tilt, width, skin, expression, styling.
CAST = {
    'hero':    (1,-10,.96,1,'grin','mane pony liner goggles garage'),
    'raider':  (-1,7,1,2,'smirk','pomade pencil racer'),
    'scrap':   (1,3,1.17,3,'glare','wild beard weld works'),
    'desert':  (1,-6,.94,2,'glare','scarf liner wind'),
    'police':  (-1,-9,1.09,2,'laugh','grey stache cap aviator sailing'),
    'toxic':   (1,11,.92,1,'smirk','bob liner visor hoops works'),
    'amal':    (-1,7,.96,2,'grin','bob darkhood hoops garage'),
    'fahad':   (1,10,.99,3,'glare','buzz pencil band visor racer'),
    'lulwa':   (1,-2,1,3,'smirk','darkhood liner radio sailing'),
    'saleh':   (-1,-7,1.12,2,'grin','grey beard cap works'),
    'mariam':  (-1,4,.93,1,'focus','pony liner band shades wind'),
    'hamad':   (1,-5,1.03,1,'grin','buzz chops radio hardhat works'),
    'wafa':    (-1,-9,1.04,1,'laugh','scarf round wind'),
    'yousif':  (1,4,.91,2,'smirk','pomade beard round garage'),
    'mona':    (1,5,.97,1,'glare','liner bob hardhat works'),
    'turki':   (-1,-6,.99,1,'grin','wild band goggles pencil wind'),
    'fajer':   (1,6,1.02,3,'glare','mane hoops racer'),
    'nasser':  (-1,9,1.12,2,'focus','buzz stache shades radio works'),
    'ali':     (1,-5,1.02,3,'focus','mane chops round band garage'),
    'dana':    (1,8,.9,1,'smirk','liner pony hoops fringe sailing'),
    'jassim':  (-1,-3,1,1,'glare','grey thin stache round garage'),
    'shahad':  (-1,-7,.98,2,'grin','liner pony cap wind'),
    'omar':    (1,4,1.05,2,'smirk','beanie beard racer'),
    'dalal':   (-1,10,1.02,2,'glare','liner bob radio round racer'),
    'talal':   (1,5,1,2,'laugh','wild chops shades works'),
    'sara':    (1,-10,.95,2,'smirk','scarf liner cap sailing'),
    'khaled':  (-1,9,1.11,1,'grin','grey chops goggles beanie works'),
    'anoud':   (1,3,.95,1,'focus','darkhood liner shades wind'),
    'saad':    (-1,3,.97,3,'glare','pomade beard racer'),
    'reem':    (-1,-9,.98,3,'laugh','liner mane band goggles sailing'),
    'nawaf':   (1,7,1.13,1,'glare','grey wild beard band sailing'),
    'latifa':  (-1,-5,.91,1,'grin','pony fringe radio visor racer'),
}


def tint(col, k):
    return ''.join('%02x' % max(0, min(255, round(int(col[i:i+2], 16)*k))) for i in (0,2,4))


def portrait(name, enamel, trim):
    side, tilt, width, tone, expression, styling = CAST[name]
    tags = styling.split()
    skin, shade, rim, ink = [
        ('f3aa72','ad4f39','ffce92','643040'),
        ('d77a43','98412c','ffb264','612533'),
        ('ac5b37','6b3027','f19450','421a2a')][tone-1]
    mid, gloss, deep = enamel, tint(enamel,1.52), tint(enamel,.40)
    pale = 'cedfe0' if 'grey' in tags else '534353'
    hair = '55616b' if 'grey' in tags else '211828'
    bright = 'fff5cc' if 'grey' in tags else '985443'
    svg = ['<svg width="400" height="400" xmlns="http://www.w3.org/2000/svg">']
    def p(d, c=INK, w=0, stroke=INK):
        svg.append(f'<path d="{d}" fill="#{c}" stroke="#{stroke}" stroke-width="{w}" stroke-linejoin="round"/>')
    def dot(x,y,r,c=INK,w=0,s=INK):
        svg.append(f'<circle cx="{x}" cy="{y}" r="{r}" fill="#{c}" stroke="#{s}" stroke-width="{w}"/>')
    def group(s):
        svg.append(f'<g transform="{s}">')
    def end():
        svg.append('</g>')
    def cloth(x,y,n,s):
        for i in range(n):
            group(f'translate({x+i*s*2},{y}) scale({s})')
            p('M-1 0L0 -1.5 1 0 0 1.5Z',trim)
            p('M-.48 0L0 -.7 .48 0 0 .7Z',deep)
            end()
    group('translate(400 0) scale(-1 1)' if side == -1 else 'translate(0 0)')
    # Leather shoulders, harness and colour-blocked rank panels.
    p('M-40 434L9 346 108 306 194 276 331 324 376 351 420 421Z',deep,10)
    p('M-19 405L14 353 112 311 185 402Z M348 405L292 311 373 355 408 405Z',mid)
    p('M1 376L15 350 99 316 58 340 49 356Z M322 333L370 351 388 381 354 353Z',gloss)
    p('M41 343L120 315 79 405H21Z M303 344L336 341 379 404H327Z',INK)
    p('M50 345L82 336 51 405H21Z M327 346L335 347 369 404H358Z',trim)
    p('M88 398L112 343 111 412Z M186 398L197 355 227 338 276 349 299 411Z',mid)
    p('M110 403L145 311 225 318 271 370 287 402Z',INK)
    p('M135 298L129 214 255 227 252 322 217 382Z',ink,7)
    p('M141 291L138 242 174 293 213 349 144 315Z M238 287L252 275 249 326 223 359 241 308Z',shade)
    # Stitched shoulder seams and two reflective chips by the harness.
    for i in range(7):
        p(f'M{60 + i*3} {396 - i*7}l2 0 2 -5 -2 1Z', LIGHT)
    p('M366 369L374 377 363 379 354 371Z M377 380L383 389 375 390 365 382Z', trim)
    if 'garage' in tags or 'works' in tags:
        p('M90 285L137 246 160 307 202 392 111 337Z M262 274L314 323 280 323 292 376 242 340Z',mid,6)
        p('M95 287L132 256 119 292 157 344Z M270 284L303 317 274 306 249 339Z',gloss)
        if 'works' in tags:
            p('M48 401L84 311 108 311 92 399Z M330 407L300 324 326 330 363 410Z',deep,7)
            for x in [88,322]:
                dot(x,353,13,trim,3)
                dot(x-2,350,5,LIGHT)
        else:
            cloth(102,386,5,6)
    elif 'sailing' in tags:
        p('M162 393L96 312 67 247 145 263 209 379Z M247 376L286 241 336 271 287 363Z',mid,7)
        p('M76 254L121 267 162 348 103 294Z M320 286L300 258 273 336Z',trim)
        p('M106 309L160 372 95 329Z M303 340L265 380 287 348Z',gloss)
    elif 'racer' in tags:
        p('M110 308L153 261 204 363 213 404 122 347Z M229 379L271 260 306 334 262 399Z',mid,7)
        p('M121 308L142 296 198 374 121 325Z M269 300L296 333 276 334 243 383Z',trim)
        p('M93 352L167 397 103 378Z M249 400L290 347 309 346Z','fd4e79')
    group(f'translate(205 175) rotate({tilt}) scale({width} 1) translate(-205 -175)')
    # Irregular inked curls and back light.
    def lock(x, y, r):
        group(f'translate({x} {y}) scale({r/30:.3f})')
        dot(0,0,30,hair,3.5)
        p('M-24 2Q-18 -38 21 -18Q-15 -25 -24 2Z',bright)
        p('M-28 15Q-4 36 12 3Q-3 20 -28 15Z')
        p('M14 -22Q37 -14 21 12Q29 -10 14 -22Z',pale)
        end()
    if 'pony' in tags:
        p('M124 106Q3 35 44 213Q75 319 -38 295Q101 393 109 213L164 111Z',hair,9)
        p('M84 119Q28 122 64 225Q60 118 111 132L116 94Z',pale)
        p('M81 146L77 111 98 79 123 76 113 151Z',mid,4)
        if 'mane' in tags:
            for i in range(11):
                lock(38 + 23*sin(i*1.9), 122+i*17, 24+i%3*4)
    if 'bob' in tags:
        p('M121 51Q43 153 99 266L86 300 164 275 301 276 326 237Q331 47 267 49Z',hair,7)
        p('M99 282L114 140 125 228 128 258Z',pale)
    if 'mane' in tags or 'wild' in tags:
        for i in range(16):
            a = 1.5 + i*.275
            lock(200+110*cos(a),162+101*sin(a),36+8*sin(11*a))
    # Three-quarter face and reflected light on the far cheekbone.
    p('M107 117L158 68 234 56 288 88 312 127 306 166 312 197 298 245 275 286 244 310 209 306 147 267 112 221 91 175Z',shade,7)
    p('M291 110L300 156 296 175 307 193 290 242 272 283 246 304 218 300 175 256 155 190 174 148 196 99Z',skin)
    p('M153 174L162 113 226 101 181 136 161 213 162 244 143 213Z',ink)
    p('M280 92L303 125 301 162 284 134 243 135 219 103Z M291 196L305 191 293 231 278 221Z M262 278L250 298 229 292 219 273Z',rim)
    p('M180 203L235 192 222 214 190 230 178 222Z',rim)
    p('M202 211L220 216 204 233 191 239 197 233Z M271 224L287 228 283 240Z',shade)
    p('M115 174L93 156Q69 161 90 212L112 229 135 224 142 198Z',skin,5)
    p('M123 219L100 203 102 175 119 189 108 192Z',ink)
    # Nose and eyebrows. Heavy-trimmed optional upper lash.
    p('M242 170L254 178 273 210 252 223 226 214 225 204 239 210Z',shade)
    p('M253 176L277 212 256 220 229 216 238 212 251 217 265 210Z')
    p('M256 185L267 207 250 207Z',LIGHT)
    smile = expression in ['smirk','grin','laugh']
    for x, y, scale in [(196,174,1.0),(287,168,-.64)]:
        group(f'translate({x} {y}) scale({scale} 1)')
        p('M-46 -17L30 -11 43 13 -8 27 -34 5Z',shade)
        p('M-43 -18L-16 -34 9 -28 35 -9 28 -3 3 -14 -15 -20Z' if not smile else
          'M-43 -22L-11 -38 12 -34 32 -17 0 -24 -15 -27Z',hair,2)
        p('M-32 6Q-18 -19 29 4L40 15 8 20 -19 17Z',ink)
        if expression == 'laugh':
            p('M-32 12Q-10 -13 30 6L33 13Q2 2 -32 12Z')
        else:
            p('M-30 2Q-13 -11 28 5L35 13 7 17 -12 13Z',LIGHT)
            pupil = 10 if not smile else 4
            dot(pupil,6,11,INK)
            dot(pupil+1,7,7,ink)
            dot(pupil+2,4,5,INK)
            dot(pupil+4,3,2.8,LIGHT)
            p('M-37 -9L-18 -7Q4 -12 30 5L8 2 -9 0 -19 5Z' if 'liner' in tags else
              'M-32 3Q-10 -18 29 6Q-7 -3 -32 3Z')
        p('M-24 22L-12 18 8 21 -4 25Z',ink)
        end()
    if name in ('hero','fajer','reem','sara','fahad'):
        for x, y in [(184,208),(191,203),(197,209),(209,205),(188,214),(295,199),(299,204)]:
            dot(x,y,1.9,ink)
    if name in ('hero','nasser','nawaf'):
        p('M103 194L116 190 119 206 110 211Z',trim)
        dot(110,201,2,LIGHT)
    if 'grey' in tags:
        p('M187 210L212 209 195 206Z M194 221L215 214 203 215Z M271 209L293 228 290 219Z',shade)
        p('M176 235L201 222 182 235 184 249Z M165 222L184 212 172 221Z',ink)
        p('M220 258L248 273 231 276Z',shade)
    if expression in ['grin','laugh']:
        h = 9 if expression == 'laugh' else 0
        p(f'M194 231Q224 241 276 232Q244 {293+h} 194 231Z',ink,4)
        p('M201 234Q222 241 271 234L261 245 219 250Z',LIGHT)
        p('M226 258L245 253 250 257 233 262Z','f06d5c')
    else:
        v = 231 if smile else 248
        p(f'M196 {v}L231 239 259 237 276 244 249 254 222 252Z',ink)
        p(f'M194 {v}L243 244 272 242 265 247 233 250Z')
        p('M224 253L250 251 234 257Z','f18566')
    if 'beard' in tags or 'chops' in tags:
        p('M126 189L158 211 184 251 213 245 220 263 258 267 303 212 294 268 266 313 239 327 186 300 130 249Z',hair,5)
        p('M139 220L171 258 185 286 158 266Z M199 277L229 302 246 293 275 288 239 316Z',pale)
        for i in range(6):
            p(f'M{161+13*i} {242+8*i}l10 3 9 15Z',pale)
    if any(k in tags for k in ('stache','pencil','beard')):
        h = 9 if 'pencil' in tags else 0
        p(f'M182 {261-h}L194 {231+h}Q212 214 249 223Q286 215 293 250L262 231 240 235 219 232Z',hair,3)
        p('M201 234L221 224 237 226Z M269 224L276 227 282 236Z',pale)
    if 'grey' in tags:
        p('M151 193L170 191 162 195Z M158 206L173 197 168 205Z M210 114L266 120 218 120Z',ink)
    if 'hoops' in tags:
        svg.append('<circle cx="109" cy="234" r="15" stroke="#ffcb54" stroke-width="5" fill="none"/>')
        dot(101,246,4,LIGHT)
    # Hair and headgear.
    if 'scarf' in tags or 'darkhood' in tags:
        sc = mid if 'scarf' in tags else deep
        p('M274 63Q440 60 339 276L384 385 245 318 290 267 308 169 289 99 239 81Z',sc,7)
        p('M320 142Q155 21 155 217Q142 256 238 325L211 368 67 304 66 187Q28 13 218 18Q299 4 320 142Z',sc,8)
        p('M294 90Q167 16 119 139L107 203 91 98 146 49 241 32Z',gloss)
        p('M274 93Q174 60 151 178L125 208 147 107 187 72Z M98 218L191 300 138 295Z',mid)
        p('M291 96Q114 28 123 215L104 218Q86 14 291 79Z',trim)
        p('M137 242L204 324 100 270Z',gloss)
        p('M300 91Q345 155 312 277L264 314 325 294Q366 148 320 118Z',tint(sc,.72))
        p('M312 116L324 178 309 233 315 177Z',gloss)
        p('M145 203L149 244 213 306 156 270Z',deep)
        group('translate(92 105) rotate(86)')
        cloth(0,0,9,7)
        end()
    else:
        p('M77 172Q51 47 166 36Q295 0 318 128L274 106 169 122 140 190 117 169Z',hair,6)
        p('M88 148L92 98 159 57 199 60 132 81Z',pale)
        p('M121 148Q149 94 185 99L148 133 126 188Z')
        if 'mane' in tags or 'wild' in tags:
            for i in range(10):
                a = 2.9+i*.28
                lock(202+97*cos(a),155+75*sin(a),31+9*sin(i*7))
        if 'pomade' in tags:
            p('M106 149Q68 77 187 37Q248 23 306 11Q385 85 273 118L184 113Z',hair,7)
            p('M158 96Q195 72 241 66L313 22 280 70 302 60 285 91 217 94Z',pale)
            p('M201 64L286 29 241 60Z',bright)
        if 'fringe' in tags or 'bob' in tags:
            p('M101 209Q53 45 204 26Q286 10 321 94L279 84 158 177 202 116 133 182 123 254Z',hair,6)
            p('M117 177Q92 90 201 56L271 51 206 78Z',pale)
            p('M131 120L162 79 239 52 171 88Z',bright)
    if 'wind' in tags:
        p('M261 324L333 271 322 346 243 386 154 367 95 288 37 303 -38 256 12 242 73 230 168 293Z',mid,6)
        p('M15 282L115 260 211 339 140 305 91 284Z M316 294L294 340 223 367 272 331Z',gloss)
        p('M69 256L19 275 -7 267 72 238 161 279Z',trim)
        group('translate(108 300) rotate(30)')
        cloth(0,0,10,8)
        end()
    if 'cap' in tags or 'hardhat' in tags:
        p('M67 149Q39 35 178 20Q289 -1 317 90L151 145 100 178Z',mid,8)
        p('M76 113Q77 52 190 29L136 78 130 121Z',gloss)
        p('M139 121L299 80 379 106 351 123 288 111 164 139 118 158Z',deep,7)
        p('M124 132L295 82 375 106 290 97Z',trim)
        if 'hardhat' in tags:
            p('M68 140L58 102 182 78 252 13 270 29 224 90 193 112Z',gloss,5)
            p('M195 16L207 11 182 74 155 88Z',trim,4)
        else:
            group('translate(195 85) rotate(-15)')
            cloth(4,0,3,11)
            end()
    if 'beanie' in tags:
        p('M68 125L99 44 196 18 279 38 304 101 244 125 87 158Z',mid,7)
        p('M72 124L286 77 308 103 82 167Z',deep,6)
        for i in range(14):
            p(f'M{83+i*14} {123-i*3}l6 -2 -3 23Z',trim)
    if 'band' in tags:
        p('M92 120L304 77 317 116 98 164 51 182 73 154 5 156 48 130Z',mid,5)
        group('translate(123 131) rotate(-11)')
        cloth(0,0,9,9)
        end()
    if 'weld' in tags:
        p('M95 169L51 85 120 9 278 7 342 87 313 137 193 91Z',mid,8)
        p('M150 77L165 29 269 21 311 78Z','29314c',7)
        p('M176 62L182 34 251 32 212 49Z','9ee4e2')
        p('M194 67L241 41 252 42 242 59 258 52 247 68Z','3a7786')
        for x,y in [(131,23),(133,69),(275,19),(325,86)]:
            dot(x,y,6,deep)
            dot(x-1,y-2,3,LIGHT)
        p('M62 91L103 57 103 143Z',trim)
        dot(92,119,17,deep,6)
        dot(92,119,11,trim)
        p('M82 121L97 112 101 116 84 125Z',ink)
    if 'goggles' in tags:
        for x,y in [(194,83),(305,77)]:
            dot(x,y,47,mid,7)
            dot(x,y,36,'302331',4)
            p(f'M{x-30} {y}l11 -22 33 -6 8 8 -29 7Z',trim)
            p(f'M{x-30} {y}l19 7 34 -13 6 19 -26 -4 -27 12Z',deep)
            p(f'M{x-21} {y+10}l27 -1 -14 6Z',gloss)
            dot(x+18,y-15,6,LIGHT)
    if 'radio' in tags:
        p('M62 169Q40 34 176 20L173 35Q64 54 85 167Z',trim,7)
        dot(92,199,46,deep,7)
        dot(92,199,35,mid,6)
        dot(92,199,22,trim,4)
        p('M81 198L108 209 150 267 202 270 194 280 145 276Z')
        dot(199,274,12,mid,5)
    if 'visor' in tags or 'shades' in tags:
        p('M107 158L157 144 229 140 250 151 319 138 331 164 306 201 273 201 250 172 224 206 172 203Z',INK,4)
        lens = trim if 'visor' in tags else deep
        p('M155 156L243 155 220 195 179 192Z M263 156L319 146 302 191 281 188Z',lens)
        if 'visor' in tags:
            p('M183 188L225 169 214 186Z M156 147L198 145 167 148Z M287 182L307 166 300 180Z',mid)
            p('M190 162L183 197 185 170 164 174 186 166Z',LIGHT)
        p('M168 161L224 161 187 171 180 186Z M279 156L315 151 284 165Z',LIGHT)
    if 'aviator' in tags or 'round' in tags:
        if 'aviator' in tags:
            group('translate(28 -66) rotate(-5 200 180)')
        else:
            group('translate(0 0)')
        p('M99 158L233 149 297 149 294 161 110 170Z')
        for x,r in [(194,41),(295,34)]:
            fill = 'none' if 'round' in tags else '#213553'
            svg.append(f'<circle cx="{x}" cy="176" r="{r}" stroke="#{INK}" stroke-width="7" fill="{fill}"/>')
            p(f'M{x-r+4} 172l10 -19 28 -8 -18 13Z',LIGHT)
            dot(x-15,157,4,trim)
        end()
    if name == 'hero':
        # Chromed clips catch the sun along Ghalia's ponytail.
        for x,y in [(57,131),(49,141),(42,151)]:
            p(f'M{x} {y}l17 19 -6 4 -12 -18Z',trim,2)
    elif name == 'raider':
        p('M114 162L129 196 122 210 114 195Z',trim)
        dot(109,211,4,LIGHT)
    elif name == 'toxic':
        p('M102 159L158 103 132 136Z',trim)
        for x in [92,98,104]:
            p(f'M{x} 128l15 -15 -11 17Z',gloss)
    elif name == 'police':
        for i in range(6):
            p(f'M{212 + i*8} {278 + (i%3)*4}l1 7 3 -4Z',pale)
        p('M113 215L141 174 138 194Z',pale)
    end()
    end()
    return '\n'.join(svg) + '</svg>'


if __name__ == '__main__':
    with tempfile.TemporaryDirectory() as scratch:
        for n, driver in enumerate(VETERANS + GUESTS):
            directory = ROOT / 'assets' / ('field_cast' if n < 6 else 'challengers')
            directory.mkdir(exist_ok=True)
            svg = Path(scratch) / (driver[0] + '.svg')
            svg.write_text(portrait(*driver), encoding='utf8')
            subprocess.run(['inkscape', str(svg), '-o', str(directory / (driver[0] + '.png'))], check=True)
