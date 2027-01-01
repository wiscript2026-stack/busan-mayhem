"""Check both skinned hands against each portrait, including between keys."""
import json

import numpy as np

from check_coat import fractional, sample_world
from check_collar import contact, patches
from roster import KITS, Outfit, SIDES, WORK, skeleton


def check(name, actions, substeps=4):
    kit = KITS[name]
    rig = skeleton(**kit.proportions)
    bind = np.array([centre for _,centre in rig.values()])
    mesh = Outfit(rig)
    kit.portrait(mesh)
    slots = ("GaeunHair","ResidentSurface","RestoredSkin") if name=="Gaeun" else (name+"Portrait",)
    head = patches([part for slot in slots for part in mesh.parts[slot]],bind)
    hands = {}
    for suffix,side in SIDES:
        mesh = Outfit(rig)
        kit.hands(mesh,suffix,side)
        hands[suffix] = patches(mesh.parts["PhotographerHand"],bind)

    failures = 0
    for action in ("ShieldRun","TakeCover"):
        pos,rot = sample_world(rig,fractional(actions[action],substeps))
        inv = rot["head"].inv()
        # Head space keeps the lateral broad phase tight even when looking aside.
        def local(k):
            origin = inv.apply(pos[k]-pos["head"])
            return np.concatenate(((inv*rot[k]).as_matrix(),origin[:,:,None]),axis=2)
        poses = np.stack([local(k) for k in rig],axis=1)[:-1]
        bad = []
        for i,pose in enumerate(poses):
            portrait = head(pose)
            for suffix,side in SIDES:
                fingers = hands[suffix](pose)
                x,y = portrait[:,:,1]*side,fingers[:,:,1]*side
                keep = (x>=y.min()).any(1)
                if keep.any() and len(contact(portrait[keep],fingers[(y<=x.max()).any(1)])):
                    bad.append((i/substeps,suffix))
        print(name,action,len(poses),"poses",len(bad),"hand contacts",bad[:6],flush=True)
        failures += len(bad)
    return failures


if __name__=="__main__":
    errors = 0
    for name in KITS:
        actions = json.loads((WORK/(name+"Activities.json")).read_text(encoding="utf-8"))
        errors += check(name,actions)
    if errors:
        raise SystemExit("Hands intersect portrait")
