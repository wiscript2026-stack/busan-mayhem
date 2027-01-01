"""Author reusable Citizen cycles. UE component coordinates in cm, local output at 30 Hz.

The template asks for joint centres, not vertex IDs or actor-specific mesh regions.
Locomotion is in place. The preview advances the actor at each clip's stride speed.
"""
import json
import math

import numpy as np
from scipy.interpolate import CubicHermiteSpline
from scipy.spatial.transform import Rotation

from grasp import unit
from motion_rig import DIGITS, HAND, SIDES, hand_basis, skeleton
from prepare import WORK, smooth

FPS = 30
IDENTITY = np.eye(3)
TAU = 2*math.pi
with np.load(HAND) as hand:
    DIGIT_VECTORS = np.diff(hand["joints"],axis=1) / 10.


def rotate(x=0.,y=0.,z=0.):
    return Rotation.from_euler("xyz",[x,y,z],degrees=True).as_matrix()


def align(a,b):
    a, b = unit(a),unit(b)
    axis = np.cross(a,b)
    angle = np.arctan2(np.linalg.norm(axis),a@b)
    return Rotation.from_rotvec(angle*unit(axis)).as_matrix()


def beat(t,start,peak,end):
    return smooth(start,peak,t)*(1-smooth(peak,end,t))


class Pose:
    def __init__(self, bones):
        self.bones = bones
        self.leg = self.chain_length("thigh","calf","foot") / 78.
        self.arm = self.chain_length("upperarm","lowerarm","hand") / 53.
        self.hip = abs(bones["thigh_r"][1][1]) / 8.
        self.world = {}
        self.keys = {}
        self.place("root")

    def chain_length(self,*names):
        points = np.array([self.bones[n+"_r"][1] for n in names])
        return np.linalg.norm(np.diff(points,axis=0),axis=1).sum()

    def point(self,name):
        parent,centre = self.bones[name]
        if not parent:
            return centre
        origin,rotation = self.world[parent]
        return origin + rotation @ (centre-self.bones[parent][1])

    def place(self,name,rotation=None,offset=None):
        parent,centre = self.bones[name]
        local = centre-self.bones[parent][1] if parent else centre.copy()
        parent_rotation = self.world[parent][1] if parent else IDENTITY
        if rotation is None:
            rotation = parent_rotation
        if offset is not None:
            local = local + offset
        origin = self.world[parent][0] + parent_rotation@local if parent else local
        self.world[name] = (origin,rotation)
        self.keys[name] = np.r_[local, Rotation.from_matrix(parent_rotation.T@rotation).as_quat()]

    def limb(self,chain,target,pole):
        first,second,end = chain
        start = self.point(first)
        a,b,c = (self.bones[name][1] for name in chain)
        length,reach = np.linalg.norm(b-a),np.linalg.norm(c-b)
        direction = unit(target-start)
        distance = np.clip(np.linalg.norm(target-start),abs(length-reach)+.02,length+reach-.015)
        across = (distance*distance+length*length-reach*reach)/(2*distance)
        bend = unit(pole-direction*(direction@pole))
        elbow = direction*across+bend*math.sqrt(max(0.,length*length-across*across))
        upper = align(b-a,elbow)
        lower = align(upper@(c-b),direction*distance-elbow)@upper
        self.place(first,upper)
        self.place(second,lower)
        return lower


def fingers(pose,suffix,side,curl,spread=1.,phone=False,tap=0.,flask=False,shield=0.):
    basis = hand_basis(side)
    palm = pose.world["hand_"+suffix][1]
    for digit,(name,chain) in enumerate(zip(DIGITS,DIGIT_VECTORS)):
        current = IDENTITY
        for part,bone in enumerate(chain):
            if digit==0:
                if flask:
                    # Oppose the fingertips around the back of the cylinder.
                    aim = ((.4,-1.,-.024),(.05,-.895,.447),(-.045,-.492,.871))[part]
                elif phone:
                    # Thumb circles the screen edge. The last joint presses the shutter.
                    aim = ((.41,-.71,.53),(-.55,-.47,.60),(-.78,-.15,.41+.38*tap))[part]
                else:
                    aim = ((.59,-.54,.60),(.19,-.61,.79),(.08,-.50,.86))[part]
                    aim = np.array(aim)+[-.30*curl,-.18*curl,0.]
                    if shield:
                        # Lay the thumb flat along the temple as the hand opens.
                        flat = ((.76,0.,.64),(.49,0.,.87),(.22,0.,.97))[part]
                        aim = (1-shield)*aim+shield*np.array(flat)
            else:
                fan = (.09,.012,-.045,-.15)[digit-1]*spread
                angle = (11,22,30)[part] + curl*(41,89,116)[part]*(.81+.08*digit)
                if phone:
                    angle = ((65,87,91),(68,92,94),(60,88,91),(34,71,91))[digit-1][part]
                    fan *= .28
                elif flask:
                    angle = ((41.45,69.18,99.),(47,82.58,112.9),(40.29,72.84,96.),(29,57,68.16))[digit-1][part]
                theta = math.radians(angle)
                aim = [fan,-math.sin(theta),math.cos(theta)]
            current = align(current@bone,aim)@current
            pose.place(f"{name}_0{part+1}_{suffix}",palm@basis@current@basis.T)


def foot_path(keys,speed):
    # Derivative in the contact interval cancels the forward motion of the actor.
    # Repeated endpoints give the same tangent on both sides of the loop.
    key = np.asarray(keys,dtype=float)
    delta = np.diff(key[:,1:],axis=0) / np.diff(key[:,:1],axis=0)
    slopes = .5*(np.roll(delta,1,axis=0)+delta)
    slopes = np.where(delta*np.roll(delta,1,axis=0)<=0,0.,slopes)
    slopes = np.vstack((slopes,slopes[0]))
    slopes[:3,0] = -speed
    slopes[-1,0] = -speed
    return CubicHermiteSpline(key[:,0],key[:,1:],slopes)


# Phase, ankle travel, height of ankle, sole pitch. One full stride per cycle.
WALK = foot_path([(0,31,9.5,-12),(.10,18.2,8,0),(.385,-18.28,8,0),
                  (.51,-32,14.5,25),(.61,-34.5,19.2,45),(.70,-21,19.6,37),
                  (.81,5,14,7),(.92,28,12.4,-12),(.955,33,10.9,-15),(1,31,9.5,-12)],128)
# Moderate run and hurried sprint. Keep the heel underneath the hip on
# recovery, then pull the ankle back before contact to avoid a straight leg.
RUN = foot_path([(0,18.5,9.1,-9),(.055,7.94,8,0),(.18,-16.06,8,0),
                 (.235,-26.6,11.95,16),(.292,-36.8,17.6,42),(.38,-45,26.2,54),
                 (.49,-41,34.2,58),(.58,-31.8,35,51),(.675,-12,28.5,33),
                 (.76,10.5,20.2,12),(.845,23,16.1,-4),(.914,24.4,13.7,-10),(1,18.5,9.1,-9)],192)
FLEE = foot_path([(0,22,8.25,-2),(.05,10,8,0),(.15,-14,8,0),
                  (.205,-27,11.4,14),(.266,-40.5,18.9,47),(.365,-50.5,31,63),
                  (.46,-46,39,71),(.555,-33,41.5,61),(.645,-10,34.3,41),
                  (.743,17.5,24.6,16),(.835,29,18.1,-1),(.899,30.3,15.3,-6),(1,22,8.25,-2)],240)


def torso(pose,offset,hips,chest,look,mouth=0.,bounce=0.):
    pose.place("pelvis",hips,np.asarray(offset))
    pose.place("spine_01",chest)
    pose.place("spine_02",chest)
    half = Rotation.from_matrix(chest.T@look).as_rotvec()*.48
    pose.place("neck_01",chest@Rotation.from_rotvec(half).as_matrix())
    pose.place("head",look)
    pose.place("jaw",look@rotate(y=mouth*6.2))
    pose.place("camera",chest@rotate(y=-bounce*.8),[bounce*.24,0,bounce*.14])


def legs(pose,suffix,target,pitch,lag):
    names = [joint+"_"+suffix for joint in ("thigh","calf","foot")]
    pose.limb(names,target,np.array([1.,0,0]))
    pose.place(names[2],rotate(y=pitch))
    pose.place("ball_"+suffix,rotate(y=pitch-max(0,min(24,pitch*.6))))
    knee = pose.point(names[1])-pose.point(names[0])
    flex = math.degrees(math.atan2(knee[0],-knee[2]))
    # The hem has to pass above the folded calf, even once the knee has
    # started to travel forward again. Use the ankle relative to that knee.
    shin = pose.point(names[2])-pose.point(names[1])
    sweep = math.degrees(math.atan2(-shin[0],-shin[2]))
    recovery = smooth(22,83,sweep)*smooth(8,33,target[2])
    front = max(-1.,flex*.52-2.)+lag*.36
    # Translate the front folds as they turn so the waist of the coat
    # doesn't collapse inwards at the midpoint between the two thighs.
    clearance = max(0.,flex-10)*.276
    rear = max(0.,-flex*.54)+lag*.44+recovery*17
    pose.place("coat_front_"+suffix,rotate(y=-front),[clearance,0.,0.])
    pose.place("coat_back_"+suffix,rotate(y=rear),[0.,0.,recovery*4.4])


def shield_arms(pose,suffix,side,look,swing,fit,sweep=0.):
    width,roll = fit[suffix]
    target = pose.point("head")+look@[6.45,side*(width+sweep),9.3+side*1.2+.4*swing]
    chain = [n+"_"+suffix for n in ("upperarm","lowerarm","hand")]
    forearm = pose.limb(chain,target,np.array([1.,side*.53,-.3]))
    return pose.world[chain[0]][1],forearm,look@rotate(x=-side*roll,y=147)


def travel(pose,cycle,kind,fit=None):
    phase = cycle%1
    alpha = TAU*phase
    shift = math.sin(alpha)
    run = kind!="Walk"
    flee = kind in ("Flee","ShieldRun")
    look_back = beat(cycle,.51,1.19,1.94) if kind=="Flee" else 0.
    brace = beat(cycle,.58,1.31,2.1) if kind=="Flee" else 0.
    shield = smooth(0,.64,cycle)*(1-smooth(3.12,4.,cycle)) if kind=="ShieldRun" else 0.
    bob = math.cos(2*(alpha-(.74 if flee else .86 if run else 1.54)))
    height = (83.-3.1*bob if flee else 84.2-3*bob if run else 83.2+1.46*bob)
    lean = (14 if flee else 7 if run else 4) + bob*(1.25 if run else .7)
    twist = (10 if flee else 7.5 if run else 6)*math.cos(alpha+(.48 if run else -.18))
    hips = rotate(-2*shift,0,-twist*.65)
    chest = rotate(shift*(2.7 if run else 2),lean-3.*brace+shield*10,twist*(1-.52*shield)+brace*29)
    look = rotate(shift*1.4,lean*.24-4*look_back+shield*(17+2*bob),twist*.18+look_back*96)
    torso(pose,[0,(1.1 if run else 2.3)*shift*pose.hip,(height-87)*pose.leg],hips,chest,look,
          .4+.16*shift if flee else 0.,(1.9 if run else .6)*(1+math.sin(2*alpha)))
    path = FLEE if flee else RUN if run else WALK
    for suffix,side in SIDES:
        progress = (phase+(.5 if side<0 else 0))%1
        x,z,pitch = path(progress)
        lift = min(1.,max(0.,(z-8)/15))
        target = [x*pose.leg,side*((6.3 if run else 7.4)*pose.hip+1.6*lift),
                  pose.bones["foot_"+suffix][1][2]+(z-8)*pose.leg]
        legs(pose,suffix,np.array(target),pitch,lift*(4 if run else 1.7))
        pose.place("clavicle_"+suffix,chest@rotate(x=side*(5*look_back+2*lift+12*shield)))
        # Arms lead the opposite foot, elbows recover high in the sprint.
        swing = -side*math.cos(alpha+(.43 if run else -.28))
        upper = (5+37*swing+4*brace*side if flee else -1+26*swing if run else -6+20*swing)
        bend = (96+7*swing+3*brace if flee else 93+6*swing if run else 16+7*swing)
        arm = chest@rotate(x=side*(8+4*brace if run else 6),y=-upper)
        lower = arm@rotate(z=-side*(11+6*swing if run else 4))@rotate(y=-bend)
        hand = lower@rotate(y=3+4*swing)
        if shield:
            # A straight rotation blend cuts the fingertips through the hair.
            # Bow the wrist path outward in head space, returning to the fitted
            # width at full cover and to the original stride at either end.
            sweep = 46*shield**3*(1-shield)
            raised = shield_arms(pose,suffix,side,look,swing,fit,sweep)
            def blend(a,b,forearm=False):
                delta = Rotation.from_matrix(a.T@b).as_rotvec()
                # The left forearm passes 180 degrees relative to the stride.
                # Keep flexing in the same direction across that branch cut.
                if forearm and side<0 and delta[1]>0:
                    delta *= 1-TAU/np.linalg.norm(delta)
                return a@Rotation.from_rotvec(shield*delta).as_matrix()
            arm = blend(arm,raised[0])
            lower = blend(lower,raised[1],forearm=True)
            hand = blend(hand,raised[2])
        pose.place("upperarm_"+suffix,arm)
        pose.place("lowerarm_"+suffix,lower)
        pose.place("hand_"+suffix,hand)
        curl = .32+.06*swing if flee else .64 if run else .28
        fingers(pose,suffix,side,(1-shield)*curl+.06*shield,1+.3*shield,shield=shield)
    pose.place("phone")


def standing(pose,seconds,film):
    t = seconds
    breathe = math.sin(TAU*t/3)
    emphasis = beat(t,.2,1.,1.8)+beat(t,2.45,3.1,4.2)+beat(t,4.3,4.9,5.6)
    weight = 1.65*math.sin(TAU*t/6)
    if film:
        raised = smooth(.15,1.32,t)*(1-smooth(4.74,5.92,t))
        tap = beat(t,1.43,1.60,1.84)+beat(t,4.4,4.56,4.74)
        if film=="Video":
            pan = 26*(smooth(1.82,4.28,t)-.5)*raised
        else:
            pan = 2.2*breathe*raised
            tap = beat(t,2.42,2.58,2.85)+beat(t,3.85,4.01,4.3)
        chest = rotate(0,3+.4*breathe,pan*.64)
        look = rotate(0,24-16*raised+.5*breathe,pan)
    else:
        turn = 7*math.sin(TAU*t/6)+3.8*emphasis
        nod = beat(t,1.12,1.4,1.8)+.75*beat(t,4.8,5.04,5.38)
        chest = rotate(-weight,2+2.7*emphasis,turn*.68)
        look = rotate(2.6*breathe,1.6+nod*7.2-2.5*emphasis,turn)
    words = (beat(t,.14,.66,1.32)+beat(t,1.49,1.83,2.37)+beat(t,2.62,3.24,4.1)+beat(t,4.34,4.78,5.44))
    speech = words*(.56+.31*math.sin(26*t)+.13*math.sin(39*t)) if not film else 0.
    torso(pose,[0,weight,(-1.8+.35*breathe)*pose.leg],rotate(y=1,z=weight),chest,look,speech)
    for suffix,side in SIDES:
        ankle = pose.bones["foot_"+suffix][1]
        legs(pose,suffix,ankle+[side*6*pose.leg,side*2*pose.hip,0],0,0.)
        pose.place("clavicle_"+suffix)
        if film:
            # Both wrists solve towards the same phone frame for the entire shot.
            frame = rotate(x=.65*breathe,y=31-29*raised+.55*breathe,z=pan)
            shoulder = pose.bones["upperarm_r"][1][2]
            centre = np.array([0,weight,shoulder+.45*breathe])+rotate(z=pan)@(
                np.array([44+3*raised,0,-18+29*raised])*pose.arm)
            hand = frame@rotate(y=-90)
            grip = pose.bones["phone"][1]-pose.bones["hand_r"][1]
            target = centre-hand@(grip*[1,side,1])
            pole = np.array([-1,side*.72,-1.1])
        else:
            # Explain with the right hand, then answer with a smaller left-hand beat.
            amount = (beat(t,.05,.88,2.23)+beat(t,2.52,3.35,4.54)) if side>0 else (
                beat(t,1.48,2.24,3.94)+beat(t,4.15,4.92,5.92))
            open_hand = beat(t,.45,1.38,2.22) if side>0 else beat(t,1.58,2.41,3.92)
            target = pose.bones["upperarm_"+suffix][1]+pose.arm*np.array([
                14+24*amount,side*(6+5*open_hand-9*amount),
                -48+(38 if side>0 else 30)*amount+1.4*breathe])
            pole = np.array([-.9,side*.65,-1.])
        lower = pose.limb([n+"_"+suffix for n in ("upperarm","lowerarm","hand")],target,pole)
        if not film:
            hand = lower@rotate(y=7*amount,z=side*(4+67*open_hand))
        pose.place("hand_"+suffix,hand)
        if film:
            fingers(pose,suffix,side,0.,phone=True,tap=tap if side>0 else 0.)
        else:
            fingers(pose,suffix,side,.38-.31*amount,1+amount*.42)
    pose.place("phone",frame if film else None)


def settle_cloth(tracks):
    # Filter cyclically in the common body frame. The wool is carried by
    # the rising leg, but falls more slowly once the leg moves away.
    hips = Rotation.from_quat(np.array(tracks["pelvis"])[:,3:])

    def follow(contact):
        free = (.12*np.roll(contact,-1)+.46*contact+
                .29*np.roll(contact,1)+.13*np.roll(contact,2))
        return np.maximum(contact,free)

    for suffix,_ in SIDES:
        for panel,sign,axis in (("front",-1,0),("back",1,2)):
            key = "coat_"+panel+"_"+suffix
            keys = np.array(tracks[key])
            angles = (hips*Rotation.from_quat(keys[:,3:])).as_rotvec()[:,1]
            drape = Rotation.from_euler("y",sign*follow(sign*angles))
            keys[:,3:] = (hips.inv()*drape).as_quat()
            keys[:,axis] = follow(keys[:,axis])
            tracks[key] = list(keys)


def bake(bones,count,animate,moving=False):
    tracks = {key:[] for key in bones}
    for i in range(count):
        pose = Pose(bones)
        animate(pose,i)
        for key,values in tracks.items():
            values.append(pose.keys[key])
    if moving:
        settle_cloth(tracks)
    for key,values in tracks.items():
        keys = np.array(values+[values[0]])
        if not np.isfinite(keys).all():
            raise ValueError(f"Invalid track {key}")
        tracks[key] = keys.round(7).tolist()
    return dict(fps=FPS,frames=count,tracks=tracks)


def clips(bones):
    durations = {"Walk":32,"Run":20,"Flee":72,"Talk":180,"Photo":180,"Video":180}
    for name,count in durations.items():
        if name in ("Walk","Run","Flee"):
            stride = 18 if name=="Flee" else count
            yield name,bake(bones,count,lambda pose,i: travel(pose,i/stride,name),moving=True)
        else:
            yield name,bake(bones,count,lambda pose,i: standing(pose,i/FPS,name if name!="Talk" else None))


if __name__ == "__main__":
    animations = dict(clips(skeleton()))
    (WORK/"CitizenClips.json").write_text(json.dumps(animations,separators=(",",":")),encoding="utf-8")
    print({k: v["frames"] for k,v in animations.items()})
