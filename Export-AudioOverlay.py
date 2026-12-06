"""Export the current MK1 assignment ledger and an editable, unscaled label proof."""
import argparse
import base64
import csv
import json
import os
from pathlib import Path
from xml.etree.ElementTree import Element, SubElement, ElementTree

parser = argparse.ArgumentParser(description=__doc__)
folder = Path(os.environ["LOCALAPPDATA"]) / "GoodCube/ApcMidiDeck"
parser.add_argument("--profile", type=Path, default=folder / "profile.json")
parser.add_argument("--photo", type=Path, default=Path.home() / "Downloads/APCKey25_media_images/APCKey25_ortho_10x8_media.jpg",
                    help="Akai MK1 3000 x 2400 orthographic JPEG")
parser.add_argument("--output", type=Path, default=folder / "Audio overlay")
args = parser.parse_args()
photo = args.photo.read_bytes()
controls = json.loads(args.profile.read_text("utf-8-sig"))["Controls"]
lookup = {c["ControlId"]: c for c in controls}
out = args.output
# Native pixel coordinates in Akai's 3000 x 2400 orthographic MK1 media photo.
svg = Element("svg", xmlns="http://www.w3.org/2000/svg", viewBox="0 0 3000 2400",
              width="1500", height="1200")
SubElement(svg, "title").text = "APC Key 25 MK1 audio assignments"
ref = SubElement(svg, "g", id="reference-photo")
SubElement(ref, "image", width="3000", height="2400",
           href="data:image/jpeg;base64," + base64.b64encode(photo).decode("ascii"))
labels = SubElement(svg, "g", id="editable-labels",
                    attrib={"font-family":"Segoe UI, Arial, sans-serif", "text-anchor":"middle"})
short = {"PlayPause":"PLAY / PAUSE", "PrevTrack":"PREVIOUS", "NextTrack":"NEXT",
         "VolumeUp":"VOL +2 dB", "VolumeDown":"VOL -2 dB", "Stop":"MEDIA STOP",
         "Win+H":"DICTATE", "@DefaultCapture":"MUTE COMMS MIC", "sound-cpl":"SOUND PANEL",
         "app-mixer":"APP MIXER", "bt-settings":"BLUETOOTH", "sound-settings":"SOUND SETTINGS"}

def label(key, x, y, width, tint="#283643"):
    entry = lookup[key]
    if key.startswith("Pad_") and entry["ActionType"] == "None":
        return
    value = entry.get("Label") or entry.get("Target") or key
    if key.startswith(("Scene_", "Track_", "Trans_")):
        value = short.get(entry["Target"], value)
    if entry["ActionType"] == "None":
        value = "UNASSIGNED"
    g = SubElement(labels, "g", id=key, transform=f"translate({x} {y})")
    SubElement(g,"title").text = f"{key}: {value}"
    SubElement(g,"rect",x=str(-width/2),y="-14",width=str(width),height="28",rx="4",fill=tint)
    size = min(20, int((width-8)/(0.68*len(value))))
    SubElement(g,"text",y="6",fill="#fff",
               attrib={"font-size":str(size),"font-weight":"650"}).text=value

columns = (326,503,679,855,1031,1208,1384,1561)
for row,y in enumerate((575,694,812,930,1048)):
    for col,x in enumerate(columns):
        tint = "#12546a" if row==0 else "#79501c" if row==1 and col<3 else "#283643"
        label(f"Pad_{32-row*8+col}",x,y,166,tint)
    label(f"Scene_{82+row}",1737,y,142)
for i,x in enumerate(columns):
    label(f"Track_{64+i}",x,1174,166)
label("Scene_81",1737,1174,145)
for i in range(8):
    label(f"Knob_{48+i}",(1937,2183,2430,2676)[i%4],(437,703)[i//4],210)
label("Trans_91",2494,926,160)
label("Trans_93",2674,926,148)
label("Trans_98",1937,1174,150)
for i,note in enumerate((0,2,4,5,7,9,11,12,14,16,17,19,21,23,24)):
    key=f"Key_{48+note}"
    if lookup[key]["ActionType"] != "None":
        label(key,315+170*i,1291,160)
out.mkdir(parents=True, exist_ok=True)
with (out / "Assignments.csv").open("w", newline="", encoding="utf-8-sig") as f:
    writer = csv.DictWriter(f, fieldnames=["ControlId", "Label", "ActionType", "Target", "SecondaryTarget"])
    writer.writeheader()
    for c in controls:
        writer.writerow({k: c.get(k, "") for k in writer.fieldnames})
ElementTree(svg).write(out/"Audio overlay.svg",encoding="utf-8",xml_declaration=True)
print(out/"Audio overlay.svg")
