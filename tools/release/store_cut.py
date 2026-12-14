"""Conform Godot 4.6.3 Movie Maker field takes to 16 bars of Lights of the Boom."""
import argparse
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[2]
FPS = 30
# Movie filename, first frame, beats to keep, effects gain. Zero-based 30 fps.
EDIT = (
    ("bounty", 16, 5, 0.78),
    ("souq", 29, 2, 0.96),
    ("wing", 24, 5, 0.90),
    ("ramp", 20, 4, 1.02),
    ("jump", 32, 6, 0.92),
    ("frontier", 41, 4, 0.93),
    ("ridge", 12, 6, 0.97),
    ("kickoff", 19, 6, 0.88),
    ("policeenemy", 33, 3, 1.34),
    ("toxicsplit", 28, 5, 0.86),
    ("runway", 5, 4, 0.99),
    ("runwaytrack", 34, 4, 1.14),
    ("hero", 30, 6, 1.04),
)


def make(takes, artwork, output):
    args = ["ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-n", "-filter_complex_threads", "2"]
    video = "scale=1280:720:flags=lanczos:out_color_matrix=bt709:out_range=tv,format=yuv420p,setsar=1"
    audio = "aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo"
    graph, pairs = [], []
    beat = frame = 0
    for i, (name, first, beats, gain) in enumerate(EDIT):
        # Round absolute beat times rather than accumulating fractional frames.
        beat += beats
        end = round(beat * 60 * FPS / 128)
        frames = end - frame
        take = takes / (name + ".avi")
        length = int(subprocess.check_output([
            "ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries",
            "stream=nb_frames", "-of", "csv=p=0", take]))
        if length < first + frames:
            raise ValueError(f"{name} ends before frame {first + frames}")
        args += ["-threads", "1", "-i", take]
        graph += [
            f"[{i}:v]trim=start_frame={first}:end_frame={first + frames},setpts=PTS-STARTPTS,{video}[v{i}]",
            f"[{i}:a]{audio},atrim=start_sample={1600 * first}:end_sample={1600 * (first + frames)},"
            f"asetpts=PTS-STARTPTS,afade=in:d=0.009,afade=out:st={frames/FPS-.019}:d=0.018,volume={gain}[a{i}]"
        ]
        pairs.append(f"[v{i}][a{i}]")
        frame = end
    assert beat == 60 and frame < 30 * FPS
    n = len(EDIT)
    args += ["-framerate", "30", "-loop", "1", "-i", artwork / "proofs/trailer_end.png"]
    for stem in ("lights", "pulse"):
        args += ["-i", ROOT / f"assets/audio/boom_{stem}.ogg"]
    graph += [
        "".join(pairs) + f"concat=n={n}:v=1:a=1[action][fx]",
        f"[{n}:v]trim=end_frame={900-frame},{video},fade=out:st=1.66:d=0.2[title]",
        "[action][title]concat=n=2:v=1:a=0[out]",
        f"[{n+1}:a]{audio},atrim=start=30:end=60,asetpts=PTS-STARTPTS,volume=0.59[lights]",
        f"[{n+2}:a]{audio},atrim=start=30:end=60,asetpts=PTS-STARTPTS,volume=0.44[pulse]",
        "[fx][lights][pulse]amix=inputs=3:normalize=0,alimiter=limit=0.84:level=0:latency=1,"
        "afade=out:st=29.6:d=0.38[mix]"
    ]
    args += ["-filter_complex", ";".join(graph), "-map", "[out]", "-map", "[mix]", "-t", "30", "-r", "30",
             "-c:v", "libx264", "-threads", "3", "-preset", "fast", "-crf", "16", "-maxrate", "22M",
             "-bufsize", "30M", "-profile:v", "high", "-g", "60", "-colorspace", "bt709",
             "-color_primaries", "bt709", "-color_trc", "bt709", "-c:a", "aac", "-b:a", "256k",
             "-ar", "48000", "-ac", "2", "-movflags", "+faststart", output]
    subprocess.run(args, check=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("takes", type=Path)
    parser.add_argument("artwork", type=Path)
    parser.add_argument("output", type=Path)
    options = parser.parse_args()
    make(options.takes, options.artwork, options.output)
