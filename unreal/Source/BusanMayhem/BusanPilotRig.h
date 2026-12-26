#pragma once

#include "CoreMinimal.h"
#include "Components/SceneComponent.h"
#include "BusanPilotRig.generated.h"

class UStaticMeshComponent;
class UDecalComponent;

UCLASS()
class UBusanPilotRig : public USceneComponent
{
    GENERATED_BODY()
public:
    void Assemble(USceneComponent* Camera);
    void SetView(bool Third, bool Gloves);
    void Jab() { Lead=1-Lead; Age=0; }
    void Gesture() { Action=1; }
    void ResetAction() { Age=1; Action=0; }
    float Extension() const;
    void Animate(float Dt, float Pitch, FVector LocalVelocity, bool Flying, bool Swimming, bool Grounded);
    void ContactShadows(bool Grounded,bool Down,const FVector& Surface,const FVector& Normal);
    bool Complete() const;
    int32 LeadHand() const { return Lead; }
    FVector HandLocation(int32 Side, bool First) const;
    void CaptureFall(FVector Push,float Power,bool Slam);
    void DrawFall(float AgeSeconds,float Air,float Ground,float Rise,FVector Normal,bool Wet);
    float FallEyeHeight(float Rise) const;
    float FallRoll(float AgeSeconds,float Rise) const;
    FVector TorsoCenter() const;

private:
    enum EJoint { Chest, Head, Shoulder, Forearm=Shoulder+2, Thigh=Forearm+2,
        Shin=Thigh+2, Boot=Shin+2, Glove=Boot+2, Jet=Glove+2, JointCount=Jet+2 };
    UPROPERTY() TArray<TObjectPtr<UStaticMeshComponent>> Parts;
    UPROPERTY() TArray<TObjectPtr<UDecalComponent>> Contacts;
    float Age=1, Clock=0, Action=0, Gait=0, Phase=0, Hover=0, Thrust=0, Lean=0;
    int32 Lead=0;
    bool ThirdView=false;
    struct FFallLimb { FVector Hand,Foot,Elbow,Knee; FQuat Boot; };
    FFallLimb FallLimbs[2];
    FTransform InitialChest;
    FQuat InitialHead;
    float FallYaw=0, Turn=0, LastYaw=0, FallSide=1, FallStrength=0;
    bool FaceDown=false, HardLanding=false;
    friend class ABusanBenchmark;
};
