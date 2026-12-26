"""Lay out unretouched UE captures and encode one revolution of the real camera."""
from pathlib import Path
from shutil import copyfile
import argparse
import subprocess
from PIL import Image, ImageDraw, ImageFont


ROOT = Path(__file__).resolve().parents[2]
FRAMES = ROOT / "Saved/CitizenSample/Frames"
OUT = ROOT / "CitizenSample/Preview"
OUT.mkdir(exist_ok=True)


def shot(name, directory=FRAMES):
    image = Image.open(directory / (name + ".png")).convert("RGB")
    if image.size != (1920, 1080):
        raise ValueError(f"Unexpected viewport for {name}: {image.size}")
    return image


def font(size):
    return ImageFont.truetype(str(ROOT / "SourceArt/BusanUI650.ttf"), size)


def comparison():
    views = [shot("03-original-portrait"), shot("04-photographer-portrait")]
    board = Image.new("RGB", (1680, 972), "#151b20")
    draw = ImageDraw.Draw(board)
    for i, (image, label) in enumerate(zip(views, ("기존 시민 모델", "사진작가 가은 · 실사형 샘플"))):
        left = 24 + i * 824
        draw.text((left+1, 16), label, fill="#eff1ee", font=font(26))
        # The same crop from both 1080p camera frames. No grading or retouching.
        portrait = image.crop((460, 0, 1460, 1080)).resize((808, 873), Image.Resampling.LANCZOS)
        board.paste(portrait, (left, 60))
    draw.text((25, 938), "광안리 해변  ·  UE 5.9 게임 화면", fill="#b9c2c5", font=font(17))
    draw.text((1656, 938), "3D scan © Digital Reality Lab  ·  CC BY 4.0", fill="#b9c2c5",
              font=font(17), anchor="ra")
    board.save(OUT / "Comparison.jpg", quality=94, subsampling=0)


def model_study():
    board = Image.new("RGB", (1680, 948), "#151b20")
    draw = ImageDraw.Draw(board)
    panels = ((24, 358, "01-original-full", "기존 시민"),
              (394, 358, "02-photographer-full", "새 모델 · 전신"),
              (764, 892, "04-photographer-portrait", "사진작가 가은 · 얼굴과 의상"))
    for x, width, name, label in panels:
        image = shot(name)
        crop_width = round(width * 1080 / 844)
        left = (image.width - crop_width) // 2
        panel = image.crop((left, 0, left + crop_width, 1080)).resize((width, 844), Image.Resampling.LANCZOS)
        board.paste(panel, (x, 60))
        draw.text((x, 16), label, fill="#eff1ee", font=font(26))
    draw.text((24, 914), "광안리 해변  ·  UE 5.9 게임 화면", fill="#b9c2c5", font=font(17))
    draw.text((1656, 914), "3D scan © Digital Reality Lab  ·  CC BY 4.0", fill="#b9c2c5", font=font(17), anchor="ra")
    board.save(OUT / "ModelStudy.jpg", quality=95, subsampling=0)


def hair_comparison(reference):
    board = Image.new("RGB", (1572, 1134), "#151b20")
    draw = ImageDraw.Draw(board)
    for x, directory, label in ((20, reference, "수정 전"), (792, FRAMES, "수정 후")):
        draw.text((x, 10), label, fill="#eff1ee", font=font(26))
        for name, box, y, height in (
                ("09-hair-back", (460,380,1450,1068), 56, 528),
                ("10-hair-temple", (675,348,1545,933), 596, 511)):
            crop = shot(name, directory).crop(box)
            board.paste(crop.resize((760,height),Image.Resampling.LANCZOS), (x,y))
    draw.text((20,1109), "광안리 해변  ·  UE 5.9  ·  RTX 3050", fill="#b9c2c5", font=font(15))
    draw.text((1552,1109), "3D scan © Digital Reality Lab  ·  CC BY 4.0", fill="#b9c2c5",
              font=font(15), anchor="ra")
    board.save(OUT / "HairComparison.jpg", quality=95, subsampling=0)


def tailoring_comparison(reference):
    crops = (
        ("1  손과 손가락", "15-hand-side", (752,335,1018,631)),
        ("2  귀와 목", "13-coat-review", (935,326,1201,622)),
        ("3  머리카락과 어깨", "13-coat-review", (1008,615,1323,966)),
        ("4  접힌 소매", "13-coat-review", (300,669,595,998)),
        ("5  코트 옷깃", "13-coat-review", (744,780,1010,1076)))
    board = Image.new("RGB",(1492,735),"#182025")
    pen = ImageDraw.Draw(board)
    for i,(label,name,box) in enumerate(crops):
        x = 83+i*281
        pen.text((x,12),label,font=font(20),fill="#eef0e9")
        for directory,top in ((reference,51),(FRAMES,369)):
            panel = shot(name,directory).crop(box).resize((274,305),Image.Resampling.LANCZOS)
            board.paste(panel,(x,top))
    for label,top in (("수정 전",60),("수정 후",378)):
        pen.text((9,top),label,font=font(19),fill="#d7dbd5")
    pen.text((82,694),"광안리 사진작가  ·  UE 5.9  ·  RTX 3050  ·  1920×1080 게임 화면에서 발췌",
             font=font(18),fill="#c4cecd")
    pen.text((1471,696),"3D scan © Digital Reality Lab  ·  CC BY 4.0",font=font(15),fill="#c4cecd",anchor="ra")
    board.save(OUT/"TailoringComparison.jpg",quality=95,subsampling=0)


def light_and_grip(reference):
    lights = (("원래 햇빛","16-front-day"),("반대쪽에서 비춘 햇빛","17-front-opposite"),
              ("직사광을 끈 낮","18-front-sky"),("재질의 기본 색","19-front-pigment"))
    board = Image.new("RGB",(1496,1016),"#182025")
    pen = ImageDraw.Draw(board)
    for i,(title,name) in enumerate(lights):
        x=91+i*348
        pen.text((x,17),title,font=font(23),fill="#eff3ef")
        for folder,top in ((reference,59),(FRAMES,514)):
            crop=shot(name,folder).crop((705,178,1215,839)).resize((339,439),Image.Resampling.LANCZOS)
            board.paste(crop,(x,top))
    for label,top in (("수정 전",64),("수정 후",520)):
        pen.text((10,top),label,font=font(20),fill="#d9e0dd")
    pen.text((91,971),"동일 카메라 · 고정 노출 · 1920×1080 UE 5.9 실행 화면",font=font(19),fill="#bec9c6")
    pen.text((1468,974),"3D scan © Digital Reality Lab · CC BY 4.0",font=font(16),fill="#bec9c6",anchor="ra")
    board.save(OUT/"LightingStudy.jpg",quality=95,subsampling=0)

    board=Image.new("RGB",(1184,1192),"#182025")
    pen=ImageDraw.Draw(board)
    for i,(title,name) in enumerate((("손가락과 셔터 리모컨","22-grip-side"),("손목과 안소매","20-grip-day"))):
        x=90+i*544
        pen.text((x,13),title,font=font(23),fill="#eff3ef")
        box=(744,60,1276,594) if i==0 else (641,492,1173,1026)
        for directory,top in ((reference,50),(FRAMES,596)):
            board.paste(shot(name,directory).crop(box),(x,top))
    for label,top in (("수정 전",54),("수정 후",600)):
        pen.text((10,top),label,font=font(19),fill="#d9e0dd")
    pen.text((90,1151),"같은 자세와 카메라에서 촬영한 손 근접 화면",font=font(17),fill="#bec9c6")
    pen.text((1166,1153),"3D scan © Digital Reality Lab · CC BY 4.0",font=font(15),fill="#bec9c6",anchor="ra")
    board.save(OUT/"GripStudy.jpg",quality=95,subsampling=0)


def orbit(encoder):
    files = sorted(FRAMES.glob("orbit-*.png"))
    if len(files) != 120:
        raise ValueError(f"Expected 120 real-time turntable views, found {len(files)}")
    subprocess.run([encoder, "-hide_banner", "-loglevel", "error", "-y", "-framerate", "24",
                    "-i", str(FRAMES / "orbit-%03d.png"), "-frames:v", "120", "-an",
                    "-c:v", "libx264", "-crf", "17", "-pix_fmt", "yuv420p", "-movflags", "+faststart",
                    "-metadata", "comment=Busan Mayhem. Scan by Digital Reality Lab, HSRD-100, CC BY 4.0.",
                    str(OUT / "Orbit.mp4")], check=True)


def finger_comparison(reference):
    # Each row uses the same 1080p crop and magnification on both sides.
    # Leave room for the change in wrist angle and the full arc of the fingertips.
    board = Image.new('RGB',(1360,1294),'#182025')
    pen = ImageDraw.Draw(board)
    for column,(directory,title) in enumerate(((reference,'이전 버전'),(FRAMES,'수정한 손'))):
        x=78+column*643
        pen.text((x,15),title,font=font(27),fill='#eff3ef')
        for y,name,left in ((64,'20-grip-day',693),(661,'22-grip-side',527)):
            panel=shot(name,directory).crop((left,78,left+742,765))
            board.paste(panel.resize((632,585),Image.Resampling.LANCZOS),(x,y))
    for y,title in ((69,'정면'),(666,'측면')):
        pen.text((12,y),title,font=font(21),fill='#d3ddda')
    pen.text((78,1259),'UE 5.9 · RTX 3050 · 1920×1080 게임 화면',font=font(17),fill='#bfcdca')
    pen.text((1340,1262),'인물 스캔 © Digital Reality Lab · CC BY 4.0     손 원형 MakeHuman · CC0',font=font(15),fill='#bfcdca',anchor='ra')
    board.save(OUT/'FingerSeparation.jpg',quality=96,subsampling=0)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--ffmpeg", default="ffmpeg")
    parser.add_argument("--hair-reference", type=Path, help="Directory of matching captures from before the groom.")
    parser.add_argument("--tailoring-reference", type=Path, help="Matching captures of the previous coat, hand and ear.")
    parser.add_argument("--grip-reference",type=Path,help="Fixed-camera lighting and wrist captures before the correction.")
    parser.add_argument("--finger-reference",type=Path,help="Matching views of the preceding hand pose.")
    args = parser.parse_args()
    comparison()
    model_study()
    if args.hair_reference:
        hair_comparison(args.hair_reference)
    if args.tailoring_reference:
        tailoring_comparison(args.tailoring_reference)
    if args.grip_reference:
        light_and_grip(args.grip_reference)
    if args.finger_reference:
        finger_comparison(args.finger_reference)
    for source, final in (("02-photographer-full", "FullBody"), ("04-photographer-portrait", "Portrait"),
                          ("05-camera", "Camera"), ("06-hand", "Hand"), ("07-coast-sunset", "Sunset"),
                          ("09-hair-back", "HairBack"), ("10-hair-temple", "HairSide"),
                          ("11-hair-back-sunset", "HairSunset"), ("13-coat-review","CoatReview"),
                          ("14-coat-review-evening","CoatEvening"),("16-front-day","FrontDay"),
                          ("18-front-sky","FrontSky"),("20-grip-day","Grip"),("22-grip-side","GripSide")):
        copyfile(FRAMES / (source + ".png"), OUT / (final + ".png"))
    orbit(args.ffmpeg)
