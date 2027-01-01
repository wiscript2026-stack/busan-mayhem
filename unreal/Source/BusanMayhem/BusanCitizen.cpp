#include "BusanCitizen.h"
#include "Animation/AnimSequence.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/SkeletalMesh.h"
#include "Engine/StaticMesh.h"

bool FBusanCitizen::Load(AActor& Owner,CitizenMotion::EProfile Index)
{
    using namespace CitizenMotion;
    const TCHAR* Profile=Profiles[Index].Mesh;
    const FString RigPath=FString::Printf(TEXT("/Game/Citizens/SK_%s/SkeletalMeshes/SK_%s.SK_%s"),Profile,Profile,Profile);
    auto* Rig=LoadObject<USkeletalMesh>(nullptr,*RigPath);
    auto* Device=LoadObject<UStaticMesh>(nullptr,TEXT("/Game/CitizenSample/Motion/SM_Phone/StaticMeshes/SM_Phone.SM_Phone"));
    auto* Bottle=LoadObject<UStaticMesh>(nullptr,TEXT("/Game/Citizens/SM_Flask/StaticMeshes/SM_Flask.SM_Flask"));
    if (!Rig || !Device || !Bottle || Rig->GetRefSkeleton().FindBoneIndex(TEXT("phone"))==INDEX_NONE) return false;
    for (int32 Action=0; Action<Count; ++Action)
    {
        // Lip and temple contact depend on the portrait, even on a shared rig.
        const TCHAR* Set=Action<StudyCount ? Profiles[Index].MotionSet : Profile;
        const FString Name=FString::Printf(TEXT("A_%s_%s"),Set,Clips[Action].Asset);
        const FString Path=TEXT("/Game/Citizens/")+Name+TEXT(".")+Name;
        auto* Anim=LoadObject<UAnimSequence>(nullptr,*Path);
        if (!Anim || Anim->GetSkeleton()!=Rig->GetSkeleton() || Anim->GetPlayLength()<=0) return false;
        Actions.Add(Anim);
    }
    // Both in-place templates are generated from the bind pose. Their travel
    // scales with thigh-to-ankle distance relative to the 78 cm reference.
    const auto& Bones=Rig->GetRefSkeleton();
    const auto& Bind=Bones.GetRefBonePose();
    const int32 Calf=Bones.FindBoneIndex(TEXT("calf_r")),Foot=Bones.FindBoneIndex(TEXT("foot_r"));
    if (Calf==INDEX_NONE || Foot==INDEX_NONE) return false;
    LegRatio=(Bind[Calf].GetTranslation().Size()+Bind[Foot].GetTranslation().Size())/78.;
    if (LegRatio<=0.) return false;
    Body=NewObject<USkeletalMeshComponent>(&Owner);
    Body->SetSkeletalMesh(Rig);
    Body->SetAnimationMode(EAnimationMode::AnimationSingleNode);
    Body->SetCollisionEnabled(ECollisionEnabled::NoCollision);
    Body->SetCanEverAffectNavigation(false);
    Body->SetLightingChannels(true,true,false);
    Body->SetVisibility(false);
    Body->SetBoundsScale(1.4f);
    Body->RegisterComponent();
    Body->AddTickPrerequisiteActor(&Owner);
    Body->SetComponentTickEnabled(false);
    auto AttachProp=[&](UStaticMesh* Mesh)
    {
        auto* Prop=NewObject<UStaticMeshComponent>(&Owner);
        Prop->SetStaticMesh(Mesh);
        Prop->SetCollisionEnabled(ECollisionEnabled::NoCollision);
        Prop->SetCanEverAffectNavigation(false);
        Prop->SetLightingChannels(true,true,false);
        Prop->SetupAttachment(Body,TEXT("phone"));
        Prop->SetVisibility(false);
        Prop->RegisterComponent();
        return Prop;
    };
    Phone=AttachProp(Device);
    Flask=AttachProp(Bottle);
    // Use the device glass for ambient phones, never a second scene capture.
    const int32 Screen=Phone->GetMaterialIndex(TEXT("Display"));
    if (Screen!=INDEX_NONE) Phone->SetMaterial(Screen,Device->GetMaterial(2));
    UE_LOG(LogTemp,Display,TEXT("BUSAN_CITIZEN %s ready clips=%d lods=%d stride=%.3f"),Profile,Actions.Num(),Rig->GetLODNum(),LegRatio);
    return true;
}

void FBusanCitizen::Hide()
{
    if (!Visible) return;
    Body->SetVisibility(false);
    Body->SetComponentTickEnabled(false);
    Phone->SetVisibility(false);
    Flask->SetVisibility(false);
    Current=INDEX_NONE;
    Visible=false;
}

void FBusanCitizen::Pose(FVector At,FRotator Facing,int32 Action,double Seconds)
{
    if (!Body) return;
    Body->SetWorldLocationAndRotation(At,Facing);
    if (!Visible)
    {
        Body->SetVisibility(true);
        Body->SetComponentTickEnabled(true);
        Visible=true;
    }
    if (Current!=Action)
    {
        Current=Action;
        Body->SetAnimation(Actions[Action]);
        Phone->SetVisibility(Action==CitizenMotion::Photo || Action==CitizenMotion::Video);
        Flask->SetVisibility(Action==CitizenMotion::Drink);
    }
    Body->SetPosition(FMath::Fmod(Seconds,double(Actions[Action]->GetPlayLength())),false);
}

void FBusanCitizen::Move(FVector At,FRotator Facing,int32 Action,double Speed,float Dt)
{
    const double Travel=CitizenMotion::Clips[Action].Speed*LegRatio;
    const double Delta=Dt*(Travel>0 ? Speed/Travel : 1.);
    if (Action==CitizenMotion::Flee && Current!=CitizenMotion::Flee)
    {
        // Shield the head for the first four strides, then keep the same
        // foot phase through the transition to the existing sprint.
        const double Duration=Actions[CitizenMotion::ShieldRun]->GetPlayLength();
        Elapsed=Current==CitizenMotion::ShieldRun ? Elapsed+Delta : 0.;
        if (Elapsed<Duration) Action=CitizenMotion::ShieldRun;
        else Elapsed-=Duration;
    }
    else Elapsed=Current!=Action ? 0. : Elapsed+Delta;
    Pose(At,Facing,Action,Elapsed);
}
