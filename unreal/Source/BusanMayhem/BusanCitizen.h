#pragma once

#include "CoreMinimal.h"
#include "BusanCitizen.generated.h"

class UAnimSequence;
class USkeletalMeshComponent;
class UStaticMeshComponent;

namespace CitizenMotion
{
    // The first two appearances are the default Busan residents. "Runner" is
    // the original visitor's asset key and is deliberately kept stable.
    enum EProfile { Gaeun, Minjun, Visitor, ProfileCount };
    struct FAppearance
    {
        const TCHAR* Mesh;
        const TCHAR* MotionSet;
        const TCHAR* Label;
    };
    inline constexpr FAppearance Profiles[ProfileCount]={
        {TEXT("Gaeun"), TEXT("Gaeun"), TEXT("가은")},
        {TEXT("Minjun"),TEXT("Runner"),TEXT("민준")},
        {TEXT("Runner"),TEXT("Runner"),TEXT("외국인 방문객")}
    };
    enum EAction { Walk, Run, Flee, Talk, Photo, Video, Drink, ShieldRun, TakeCover, Count };
    // The original high-resolution photographer study has the first six clips.
    inline constexpr int32 StudyCount=Video+1;
    struct FClip
    {
        const TCHAR* Asset;
        const TCHAR* Label;
        double Speed;
        double PreviewSeconds;
        double Angle;
    };
    // Speed is the backwards velocity of the planted sole in each in-place clip, in cm/s.
    inline constexpr FClip Clips[Count] = {
        {TEXT("Walk"),TEXT("걷기"),120.,6.4,49.},
        {TEXT("Run"),TEXT("달리기"),288.,4.,66.},
        {TEXT("Flee"),TEXT("도망"),400.,4.8,62.},
        {TEXT("Talk"),TEXT("대화"),0.,6.,16.},
        {TEXT("Photo"),TEXT("사진"),0.,6.,-35.},
        {TEXT("Video"),TEXT("동영상"),0.,6.,43.},
        {TEXT("Drink"),TEXT("물 마시기"),0.,6.,-36.},
        {TEXT("ShieldRun"),TEXT("대피"),400.,2.4,31.},
        {TEXT("TakeCover"),TEXT("몸 숙이기"),0.,3.2,26.}
    };
}

// One appearance, many actions. Simulation (routes, jobs, panic and damage)
// belongs exclusively to the existing street walker. The viewer uses the same rig.
USTRUCT()
struct FBusanCitizen
{
    GENERATED_BODY()
    UPROPERTY() TObjectPtr<USkeletalMeshComponent> Body;
    UPROPERTY() TObjectPtr<UStaticMeshComponent> Phone;
    UPROPERTY() TObjectPtr<UStaticMeshComponent> Flask;
    UPROPERTY() TArray<TObjectPtr<UAnimSequence>> Actions;
    int32 Current=INDEX_NONE;
    double LegRatio=1.;
    double Elapsed=0.;
    bool Visible=false;
    bool Load(AActor& Owner,CitizenMotion::EProfile Index);
    void Hide();
    void Pose(FVector At,FRotator Facing,int32 Action,double Seconds);
    void Move(FVector At,FRotator Facing,int32 Action,double Speed,float Dt);
};
