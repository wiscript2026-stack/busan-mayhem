"""Bake extra street actions independently of the six photographer study clips."""
import argparse
import json
import math

import numpy as np
from scipy.spatial.transform import Rotation

from bottle import GRIP_RADIUS, SPOUT, build_bottle
from check_coat import skin_data
from check_motions import sample_world
from motion_clips import FPS, TAU, WORK, bake, beat, fingers, legs, rotate, shield_arms, smooth, torso, travel
from motion_rig import SIDES, skeleton
from roster import KITS, Outfit


# Contact points on the three portraits in head space. The two runners share
# joint centres, but their lips sit at different depths relative to the cranium.
LIPS = {"Gaeun":[10.7,1.3,2.98],"Minjun":[12.48,1.72,3.42],"Runner":[14.28,1.38,1.92]}
# Wrist lateral offset (cm) and inward roll (degrees) around the hat or hair.
SHIELD = {
    "Gaeun":dict(l=(12.75,12),r=(13.55,14)),
    "Minjun":dict(l=(11.25,8),r=(14.5,10)),
    "Runner":dict(l=(12.9,1),r=(16.95,4)),
}


def drink(pose,t,lips):
    breathe = math.sin(TAU*t/3)
    lift = smooth(.45,2.02,t)*(1-smooth(3.96,5.52,t))
    tilt = smooth(1.75,2.66,t)*(1-smooth(3.49,4.32,t))
    sip = beat(t,2.45,2.72,3.03)+beat(t,3.09,3.29,3.57)
    weight = 1.5*math.sin(TAU*t/6)
    chest = rotate(-weight,3-5*tilt+.55*breathe,-3*lift)
    look = rotate(0,10-9*lift-15*tilt-.84*sip,10*(1-lift)-2*lift)
    torso(pose,[0,weight,(-2+.35*breathe)*pose.leg],rotate(y=1,z=weight),
          chest,look,.24*lift+.32*sip)
    for suffix,side in SIDES:
        ankle = pose.bones["foot_"+suffix][1]
        legs(pose,suffix,ankle+[side*6*pose.leg,side*2*pose.hip,0],0,0.)
        pose.place("clavicle_"+suffix,chest@rotate(x=4*lift if side>0 else 0.))
    # Relaxed left hand, counterbalancing a slight weight shift onto the back foot.
    lower = pose.limb(["upperarm_l","lowerarm_l","hand_l"],
                      pose.point("upperarm_l")+pose.arm*np.array([9-6*lift,-7,-49+breathe]),
                      np.array([-1.,-.27,-.4]))
    pose.place("hand_l",lower@rotate(y=9))
    fingers(pose,"l",-1,.27)

    # Lift in an arc, then pivot around the spout for two swallows. Use the
    # existing prop bone. The grip is rigid all the way through the gesture.
    frame = rotate(y=-9-62*lift-32*tilt-1.4*sip,z=15*lift-6)
    hand = frame@rotate(y=-90)
    lip = pose.point("head")+look@lips
    rest = pose.point("upperarm_r")+np.array([30,-1.5,-20+.82*breathe])*pose.arm
    centre = (1-lift)*rest+lift*(lip-frame[:,2]*SPOUT)
    centre[0] += 9.*math.sin(math.pi*lift)
    centre[1] += 4.*math.sin(math.pi*lift)
    grip = np.array([0.,-4.32,-7.56])
    pose.limb(["upperarm_r","lowerarm_r","hand_r"],centre-hand@grip,
              np.array([-.8+1.16*lift,.74,-1.]))
    pose.place("hand_r",hand)
    fingers(pose,"r",1,0.,.32,flask=True)
    rest_offset = pose.bones["phone"][1]-pose.bones["hand_r"][1]
    pose.place("phone",frame,grip-rest_offset)


def take_cover(pose,t,fit):
    # At a blocked end of a short route, plant both feet and keep breathing
    # rather than freezing a sprint between two footfalls.
    breathe = math.sin(TAU*t/1.6)
    glance = beat(t,.61,1.54,2.72)
    chest = rotate(2*breathe,27+2*breathe-4*glance,4*glance)
    look = rotate(2,29+3*breathe-16*glance,14*glance)
    torso(pose,[-7*pose.leg,1.,(-13+1.1*breathe)*pose.leg],rotate(y=4),chest,look,
          .48+.19*breathe)
    for suffix,side in SIDES:
        ankle = pose.bones["foot_"+suffix][1]
        legs(pose,suffix,ankle+[side*7*pose.leg,side*4*pose.hip,0],0,0.)
        pose.place("clavicle_"+suffix,chest@rotate(x=side*13))
        _,_,hand = shield_arms(pose,suffix,side,look,breathe,fit)
        pose.place("hand_"+suffix,hand)
        fingers(pose,suffix,side,.06,1.3,shield=1.)
    pose.place("phone")


def check_grip(rig,kit,pos,rot):
    # The palm and digits are rigid relative to the flask. Include several
    # poses because the wrist also has forearm skin weights.
    mesh = Outfit(rig)
    kit.hands(mesh,"r",1)
    bind = np.array([centre for _,centre in rig.values()])
    skin = skin_data([chunk for parts in mesh.parts.values() for chunk in parts],bind)
    for i in (0,45,84,131):
        inv = rot["phone"][i].inv()
        transforms = np.stack([np.column_stack(((inv*rot[k][i]).as_matrix(),
                               inv.apply(pos[k][i]-pos["phone"][i]))) for k in rig])
        hand = skin(transforms).reshape(-1,3)
        grip = hand[np.abs(hand[:,2])<3.8]
        gap = np.linalg.norm(grip[:,:2],axis=1)-GRIP_RADIUS
        # Allow up to 2 mm of compression in the soft part of the palm.
        assert -.2<gap.min()<.05, (i,"grip clearance",gap.min())


def verify(rig,kit,actions,lips):
    pos,rot = sample_world(rig,actions["Drink"])
    rim = pos["phone"]+rot["phone"].apply([0.,0.,SPOUT])
    mouth = pos["head"]+rot["head"].apply(lips)
    held = slice(62,119)
    np.testing.assert_allclose(rim[held],mouth[held],atol=.01)
    check_grip(rig,kit,pos,rot)
    for suffix,_ in SIDES:
        assert np.ptp(pos["foot_"+suffix],axis=0).max()<.01
    assert np.ptp(pos["hand_r"][:,2])>30
    pos,rot = sample_world(rig,actions["TakeCover"])
    for suffix,side in SIDES:
        assert np.ptp(pos["foot_"+suffix],axis=0).max()<.01
        wrist = rot["head"].inv().apply(pos["hand_"+suffix]-pos["head"])
        assert np.all(wrist[:,1]*side>10) and np.all(wrist[:,2]>7)
    pos,rot = sample_world(rig,actions["ShieldRun"])
    for suffix,side in SIDES:
        # A switch between opposite rotation arcs can hide between valid poses.
        for part in ("upperarm","lowerarm","hand"):
            joint = part+"_"+suffix
            keys = np.asarray(actions["ShieldRun"]["tracks"][joint])
            local = Rotation.from_quat(keys[:,3:])
            angles = np.rad2deg((local[1:]*local[:-1].inv()).magnitude())
            assert angles.max()<45, (joint,"abrupt shield rotation",angles.argmax(),angles.max())
        wrist = rot["head"].inv().apply(pos["hand_"+suffix]-pos["head"])
        assert np.all(wrist[13:55,1]*side>10) and np.all(wrist[13:55,2]>7)
        foot = pos["foot_"+suffix].copy()
        step = np.arange(len(foot))
        phase = (step/18+(.5 if side<0 else 0))%1
        scale = (rig["thigh_r"][1][2]-rig["foot_r"][1][2])/78.
        foot[:,0] += step*400*scale/FPS
        flat = (phase>=.05)&(phase<=.15)
        np.testing.assert_allclose(foot[flat,2],8,atol=.01)
        assert np.linalg.norm(np.diff(foot,axis=0)[flat[1:]&flat[:-1]],axis=1).max()<.01


def build(check_cloth=False):
    WORK.mkdir(parents=True,exist_ok=True)
    build_bottle()
    for name,lips in LIPS.items():
        rig = skeleton(**KITS[name].proportions)
        fit = SHIELD[name]
        actions = {
            "Drink":bake(rig,6*FPS,lambda p,i: drink(p,i/FPS,lips)),
            "ShieldRun":bake(rig,72,lambda p,i: travel(p,i/18,"ShieldRun",fit),moving=True),
            "TakeCover":bake(rig,96,lambda p,i: take_cover(p,i/FPS,fit)),
        }
        verify(rig,KITS[name],actions,lips)
        if check_cloth and name=="Gaeun":
            import check_coat, check_collar
            if check_collar.check(actions) or check_coat.check(actions,compact=True):
                raise ValueError("Hair or coat collision")
        (WORK/(name+"Activities.json")).write_text(json.dumps(actions,separators=(",",":")),encoding="utf-8")
        print(name,len(rig),"joints",list(actions),"verified")


if __name__=="__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--cloth",action="store_true",help="Also test Gaeun against her source clothing")
    build(parser.parse_args().cloth)
