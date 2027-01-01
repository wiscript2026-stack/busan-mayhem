"""Shared Citizen bind pose. +X forward, +Y right, +Z up, identity rest rotations."""
from pathlib import Path

import numpy as np


HAND = Path(__file__).parent / "HandSource/RightHand.npz"
DIGITS = ("thumb", "index", "middle", "ring", "pinky")
SIDES = (("l", -1), ("r", 1))


def hand_basis(side):
    # Thumb axis, dorsal axis, direction from wrist to fingertips.
    return np.diag([1., side, -1.])


def skeleton(*, leg=1., arm=1., torso=1., hips=1., shoulders=1.):
    """World-space joint centres in cm. Keep the head, hands and props life-size.

    The standard UE asset uses all ones. The ratios are for authoring compatible
    rigs with other body proportions, before binding the model to those joints.
    """
    if min(leg,arm,torso,hips,shoulders)<=0:
        raise ValueError("Joint dimensions must be positive")
    bones = {}

    def joint(name, parent, xyz):
        bones[name] = (parent, np.asarray(xyz, dtype=float))

    joint("root", None, [0, 0, 0])
    joint("pelvis", "root", [0, 0, 87])
    joint("spine_01", "pelvis", [0, 0, 98])
    joint("spine_02", "spine_01", [-2, 0, 115])
    joint("neck_01", "spine_02", [-4.5, -1.8, 134])
    joint("head", "neck_01", [-4.5, -1.8, 144])
    joint("jaw", "head", [-3., -1.4, 146.5])
    joint("camera", "spine_02", [16, .4, 103])
    with np.load(HAND) as hand:
        joints = hand["joints"] / 10.
    for suffix, side in SIDES:
        joint("thigh_"+suffix, "pelvis", [0, side*8, 86])
        joint("calf_"+suffix, "thigh_"+suffix, [0, side*8, 47])
        joint("foot_"+suffix, "calf_"+suffix, [0, side*8, 8])
        joint("ball_"+suffix, "foot_"+suffix, [12, side*8, 3])
        joint("coat_front_"+suffix, "pelvis", [0, side*8, 87])
        joint("coat_back_"+suffix, "pelvis", [0, side*8, 87])
        joint("clavicle_"+suffix, "spine_02", [-2, side*4, 127])
        joint("upperarm_"+suffix, "clavicle_"+suffix, [-2, side*19, 128])
        joint("lowerarm_"+suffix, "upperarm_"+suffix, [-2, side*19, 100])
        wrist = np.array([-2, side*19, 75.])
        joint("hand_"+suffix, "lowerarm_"+suffix, wrist)
        for digit, chain in zip(DIGITS, joints):
            parent = "hand_"+suffix
            for i, offset in enumerate(chain[:3]):
                name = f"{digit}_0{i+1}_{suffix}"
                joint(name, parent, wrist + hand_basis(side) @ offset)
                parent = name
    joint("phone", "hand_r", [-2, 8.4, 66.45])
    # Grow from the floor upwards. Adjust the upper and lower limbs independently
    # while preserving the offsets of all finger joints and the device socket.
    lift = 78*(leg-1)
    for name,(_,p) in bones.items():
        role = name.rsplit("_",1)[0]
        if name=="root":
            continue
        if role in ("thigh","calf","foot","ball","coat_front","coat_back"):
            p[1] *= hips
            p[2] += np.clip(p[2]-8,0,78)*(leg-1)
        elif role in ("clavicle","upperarm","lowerarm","hand") or name=="phone" or name.startswith(DIGITS):
            sign = -1 if name.endswith("_l") else 1
            p[1] += sign*(4 if role=="clavicle" else 19)*(shoulders-1)
            p[2] += lift+41*(torso-1)-np.clip(128-p[2],0,53)*(arm-1)
        else:
            p[2] += lift+min(47,p[2]-87)*(torso-1)
    return bones
