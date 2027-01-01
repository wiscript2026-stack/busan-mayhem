"""Offline regression checks for Citizen animations, independent of UE and the scan."""
import json

import numpy as np
from scipy.spatial.transform import Rotation

from motion_clips import FPS, WORK, clips
from motion_rig import SIDES, skeleton


def sample_world(rig,clip):
    count = clip["frames"]+1
    assert clip["fps"]==FPS and clip["tracks"].keys()==rig.keys()
    position,rotation = {},{}
    for name,(parent,_) in rig.items():
        keys = np.array(clip["tracks"][name])
        assert keys.shape==(count,7) and np.isfinite(keys).all(), name
        np.testing.assert_array_equal(keys[0],keys[-1],err_msg="Loop "+name)
        np.testing.assert_allclose(np.linalg.norm(keys[:,3:],axis=1),1,atol=1e-6)
        local = Rotation.from_quat(keys[:,3:])
        if parent:
            position[name] = position[parent]+rotation[parent].apply(keys[:,:3])
            rotation[name] = rotation[parent]*local
        else:
            position[name] = keys[:,:3]
            rotation[name] = local
    np.testing.assert_allclose(position["root"],0)
    return position,rotation


def verify(rig,actions):
    # Speed (cm/s), cycle (samples) and both ends of the flat-foot stance.
    gaits = {"Walk":(120,32,.1,.385),"Run":(288,20,.055,.18),"Flee":(400,18,.05,.15)}
    assert set(actions)==set(gaits)|{"Talk","Photo","Video"}
    scale = (rig["thigh_r"][1][2]-rig["foot_r"][1][2])/78.
    error = {}
    for name,clip in actions.items():
        p,r = sample_world(rig,clip)
        if name in gaits:
            speed,cycle,start,end = gaits[name]
            for suffix,side in SIDES:
                foot = p["foot_"+suffix].copy()
                samples = np.arange(len(foot))
                foot[:,0] += samples/FPS*speed*scale
                phase = (samples/cycle+(.5 if side<0 else 0))%1
                planted = (phase>=start)&(phase<=end)
                flat = foot[planted]
                np.testing.assert_allclose(flat[:,2],8,atol=.01)
                steps = np.linalg.norm(np.diff(foot,axis=0),axis=1)[planted[1:]&planted[:-1]]
                assert len(steps)>0 and steps.max()<.01, (name,suffix,steps)
                if name!="Walk":
                    # Regression limits for these two authored speeds. Catch a
                    # locked knee before touchdown or an excessive heel kick.
                    knee = np.rad2deg((r["thigh_"+suffix].inv()*r["calf_"+suffix]).magnitude())
                    low,high = (85,103) if name=="Run" else (100,118)
                    assert knee.min()>8 and low<knee.max()<high, (name,suffix,knee.min(),knee.max())
                    assert abs(np.diff(knee)).max()<27, (name,suffix,"knee spike")
                    elbow = np.rad2deg((r["upperarm_"+suffix].inv()*r["lowerarm_"+suffix]).magnitude())
                    assert elbow.min()>75 and elbow.max()<115, (name,suffix,"arm swing")
            turn = np.rad2deg(r["head"].as_euler("xyz")[:,2])
            assert np.max(abs(turn))>90 if name=="Flee" else np.max(abs(turn))<10
            continue
        for suffix,_ in SIDES:
            foot = p["foot_"+suffix]
            np.testing.assert_allclose(foot-foot[0],0,atol=.01)
        if name=="Talk":
            gap = (r["head"].inv()*r["jaw"]).magnitude()
            assert np.rad2deg(gap.max())>4
            assert min(np.ptp(p["hand_"+s][:,2]) for s,_ in SIDES)>25
            continue
        left = (rig["phone"][1]-rig["hand_r"][1])*[1,-1,1]
        slip = p["hand_l"]+r["hand_l"].apply(left)-p["phone"]
        error[name] = np.linalg.norm(slip,axis=1).max()
        assert error[name]<.01, (name,error[name])
        pan = np.ptp(np.rad2deg(r["phone"].as_euler("xyz")[:,2]))
        assert pan>24 if name=="Video" else pan<5
    print(f'{len(rig)} joints, {len(actions)} loops, maximum grip error {max(error.values()):.6f} cm')


if __name__=="__main__":
    verify(skeleton(),json.loads((WORK/"CitizenClips.json").read_text(encoding="utf-8")))
    for build in (dict(leg=.89,arm=.91,torso=.94,hips=1.05,shoulders=.92),
                  dict(leg=1.14,arm=1.12,torso=1.06,hips=1.12,shoulders=1.18)):
        rig = skeleton(**build)
        verify(rig,dict(clips(rig)))
