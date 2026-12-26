#include "BusanPilotRig.h"
#include "BusanMap.h"
#include "Components/StaticMeshComponent.h"
#include "GameFramework/Actor.h"

namespace
{
    using BusanMap::FromMap;
    FQuat Joint(float Pitch,float Twist=0,float Bank=0)
    {
        return FRotator(FMath::RadiansToDegrees(Pitch),-FMath::RadiansToDegrees(Twist),-FMath::RadiansToDegrees(Bank)).Quaternion();
    }

    // Solve in the pilot's fall frame, with distances in centimetres.
    FQuat PoseLimb(UStaticMeshComponent& Upper,UStaticMeshComponent& Lower,const FTransform& Root,
        FVector Tip,FVector Pole,double Length,double Floor)
    {
        const FVector Start=Root.TransformPosition(Upper.GetRelativeLocation());
        const double A=Lower.GetRelativeLocation().Size();
        const FVector Reach=Tip-Start;
        const FVector Axis=Reach.GetSafeNormal(UE_SMALL_NUMBER,FVector::DownVector);
        const double Span=FMath::Clamp(Reach.Size(),15.5,A+Length-.01);
        const double Along=(A*A-Length*Length+Span*Span)/(2*Span);
        const double Radius=FMath::Sqrt(FMath::Max(.01,A*A-Along*Along));
        FVector Mid=Start+Axis*Along;
        FVector Bend=FVector::VectorPlaneProject(Pole,Axis).GetSafeNormal();
        if (Bend.IsNearlyZero()) Bend=FVector::VectorPlaneProject(FVector::RightVector,Axis).GetSafeNormal(UE_SMALL_NUMBER,FVector::UpVector);
        if (Mid.Z+Bend.Z*Radius<Floor)
        {
            const FVector Up=FVector::VectorPlaneProject(FVector::UpVector,Axis);
            if (!Up.IsNearlyZero())
            {
                const double Slope=FMath::Clamp((Floor-Mid.Z)/(Radius*Up.Size()),-1.,1.);
                const FVector U=Up.GetSafeNormal();
                FVector Cross=FVector::CrossProduct(Axis,U);
                if (FVector::DotProduct(Cross,Bend)<0) Cross=-Cross;
                Bend=U*Slope+Cross*FMath::Sqrt(1.-Slope*Slope);
            }
        }
        Mid+=Bend*Radius;
        const FQuat Base=Root.GetRotation();
        const FQuat Top=FQuat::FindBetweenNormals(Base.GetUpVector(),(Start-Mid).GetSafeNormal())*Base;
        const FQuat Bottom=FQuat::FindBetweenNormals(Top.GetUpVector(),(Mid-Start-Axis*Span).GetSafeNormal())*Top;
        Upper.SetRelativeRotation(Base.Inverse()*Top);
        Lower.SetRelativeRotation(Top.Inverse()*Bottom);
        return Bottom;
    }
}

void UBusanPilotRig::CaptureFall(FVector Push,float Power,bool Slam)
{
    const FQuat Heading=GetOwner()->GetActorQuat();
    FVector Dir=Push.GetSafeNormal2D();
    if (Dir.IsNearlyZero()) Dir=Heading.GetForwardVector();
    const FVector Local=Heading.UnrotateVector(Dir);
    FaceDown=Local.X>.05; FallSide=Local.Y>=0 ? 1 : -1; FallStrength=Power; HardLanding=Slam;
    FallYaw=(FaceDown ? Dir : -Dir).Rotation().Yaw;
    LastYaw=Heading.Rotator().Yaw; Turn=FMath::FindDeltaAngleDegrees(FallYaw,LastYaw);
    const FTransform Frame(FRotator(0,FallYaw,0),GetComponentLocation());
    InitialChest=Parts[Chest]->GetComponentTransform().GetRelativeTransform(Frame);
    InitialHead=Parts[Head]->GetRelativeRotation().Quaternion();
    for (int I=0; I<2; ++I)
    {
        auto& Limb=FallLimbs[I];
        Limb.Hand=Frame.InverseTransformPosition(Parts[Forearm+I]->GetComponentTransform().TransformPosition(FVector(0,0,-35.6)));
        Limb.Foot=Frame.InverseTransformPosition(Parts[Boot+I]->GetComponentLocation());
        Limb.Elbow=Frame.InverseTransformPosition(Parts[Forearm+I]->GetComponentLocation());
        Limb.Knee=Frame.InverseTransformPosition(Parts[Shin+I]->GetComponentLocation());
        Limb.Boot=Frame.GetRotation().Inverse()*Parts[Boot+I]->GetComponentQuat();
    }
}

void UBusanPilotRig::DrawFall(float AgeSeconds,float Air,float Ground,float Rise,FVector Normal,bool Wet)
{
    const float Enter=FMath::SmoothStep(0.f,HardLanding ? .135f : .21f,AgeSeconds);
    const float Land=HardLanding ? FMath::SmoothStep(.105f,.37f,Ground) : FMath::SmoothStep(0.f,.32f,Ground);
    const float Contact=FMath::Max(0.f,Ground-(HardLanding ? .31f : .255f));
    const float Rebound=FMath::Sin(FMath::Min(Contact/.41f,1.f)*2*PI)*FMath::Exp(-6*Contact)*(.32f+.68f*FallStrength);
    const float Brace=FMath::SmoothStep(0.f,.33f,Rise), Gather=FMath::SmoothStep(.26f,.67f,Rise), Stand=FMath::SmoothStep(.61f,1.f,Rise);
    const float F=FaceDown ? -1.f : 1.f, Drift=FMath::SmoothStep(.42f,1.24f,Air);
    const float Flop=.63f+.55f*FallStrength+.13f*FMath::Sin(FMath::Min(Air*5,PI))+.108f*Drift*FMath::Sin(Air*4.6f);
    const float Yaw=GetOwner()->GetActorRotation().Yaw;
    Turn=Rise<=.46f ? FMath::FindDeltaAngleDegrees(FallYaw,Yaw) : Turn+FMath::FindDeltaAngleDegrees(LastYaw,Yaw);
    LastYaw=Yaw;
    const FQuat Tilt=FQuat::Slerp(FQuat::FindBetweenNormals(FVector::UpVector,Normal),FQuat::Identity,FMath::SmoothStep(.75f,1.f,Rise));
    SetWorldRotation(Tilt*FRotator(0,FallYaw+Turn*FMath::SmoothStep(.46f,1.f,Rise),0).Quaternion());
    const float Low=FMath::Clamp(float((89.-InitialChest.GetLocation().Z)/62.),0.f,1.f);
    FVector Hip=FromMap(0,FMath::Lerp(.93f,.39f,Low),0);
    float Pitch=F*FMath::Lerp(Flop,1.31f,Low);
    float Twist=FallSide*.21f+.12f*Drift*FMath::Sin(Air*3.05f), Bank=FallSide*(.23f+.29f*FallStrength)*F;
    if (HardLanding) { Hip=FromMap(FallSide*.03,.507,-F*.10); Pitch=F*(.71f+FallStrength*.19f); Bank*=.34f; }
    float NeckX=-Pitch*.27f, NeckY=FallSide*.19f, NeckZ=0;
    float Height=FMath::Lerp(FaceDown ? .19f : .244f,.275f,Brace);
    Height=FMath::Lerp(FMath::Lerp(Height,.515f,Gather),.958f,Stand);
    Hip=FMath::Lerp(Hip,FromMap(FallSide*.054*(Brace-Stand),Height+FMath::Max(0.f,Rebound)*.088,-.092*(Gather-Stand)),Land);
    float Resting=FMath::Lerp(F*(1.5f-.06f*FallStrength),FaceDown ? -1.03f : .52f,Brace);
    Resting=FMath::Lerp(Resting,-.53f,Gather);
    Pitch=FMath::Lerp(Pitch,Resting*(1-Stand)-F*Rebound*.14f,Land);
    Twist=FMath::Lerp(Twist,FallSide*(.082f+.14f*Brace)*(1-Stand),Land);
    Bank=FMath::Lerp(Bank,FallSide*(.04f+.11f*(Brace-Gather))*(1-Stand),Land);
    const float Chin=FMath::Lerp(FMath::Lerp(FaceDown ? .18f : -.19f,FaceDown ? .33f : -.4f,Brace),.28f,Gather);
    NeckX=FMath::Lerp(NeckX,Chin*(1-Stand),Land);
    NeckY=FMath::Lerp(NeckY,FallSide*.67f*(1-Brace)*(1-Stand),Land);
    NeckZ=FMath::Lerp(NeckZ,-.08f*FallSide*(1-Stand),Land);
    if (Wet) { Hip.Z=FMath::Lerp(17.f,27.6f,Rise); Pitch=.87f*(1-Rise); Bank=FallSide*.23f*(1-Rise); NeckX=-.5f*(1-Rise); }
    const FQuat ChestQ=Joint(Pitch,Twist,Bank);
    const FTransform Root(FQuat::Slerp(InitialChest.GetRotation(),ChestQ,Enter),FMath::Lerp(InitialChest.GetLocation(),Hip,Enter));
    Parts[Chest]->SetRelativeTransform(Root);
    Parts[Head]->SetRelativeRotation(FQuat::Slerp(InitialHead,Joint(NeckX,NeckY,NeckZ),Enter));
    for (int I=0; I<2; ++I)
    {
        const auto& Old=FallLimbs[I];
        const float S=2.f*I-1, Curl=FMath::Sin(FMath::Min(Air*6.4f,PI)+S*.46f)+.51f*Drift*FMath::Sin(Air*6.1f+S);
        const bool Leading=S==FallSide;
        FVector Ankle=Hip+ChestQ.RotateVector(FromMap(S*.206,-.61-.094*Curl,.12+S*.18));
        FVector Wrist=Hip+ChestQ.RotateVector(FromMap(S*(.56+.12*Curl),.23+S*.19,-.29+.16*Curl));
        FQuat BootQ=ChestQ*Joint(-.52f+.18f*Curl);
        FVector KneePole=ChestQ.RotateVector(FromMap(S*.19,0,-1)), ElbowPole=ChestQ.RotateVector(FromMap(S*.64,-.38,.67));
        if (HardLanding)
        {
            Ankle=FromMap(S*.16,.123,Leading ? -.19 : .117); Wrist=FromMap(S*.38,.229,F*.693);
            KneePole=FromMap(S*.26,0,-1); BootQ=FQuat::Identity;
        }
        double SoleZ=-F*(.734+S*.051);
        if (!FaceDown) SoleZ=FMath::Lerp(SoleZ,-.48,Brace);
        FVector Sole=FromMap(S*.21,.147,SoleZ);
        FVector Palm=FaceDown ? FromMap(S*.403,.079,-.71+.16*S) : FromMap(S*.54,.082,.15+S*.135);
        Palm=FMath::Lerp(Palm,FromMap(S*.316,.081,FaceDown ? -.51 : .26),FMath::SmoothStep(0.f,.23f,Rise));
        const float Step=Leading ? FMath::SmoothStep(.28f,.57f,Rise) : FMath::SmoothStep(.36f,.68f,Rise);
        Sole=FMath::Lerp(Sole,FromMap(S*.17,Leading ? .123 : .182,Leading ? -.38 : .382),Step);
        Sole=FMath::Lerp(Sole,FromMap(S*.125,.122,0),Stand);
        Sole.Z+=Leading ? FMath::Sin(Step*PI)*5.5 : FMath::Sin(Stand*PI)*11.7;
        const float FootAngle=FMath::Lerp(FaceDown ? -1.13f : .93f,Leading ? 0.f : -1.f,Step)*(1-Stand);
        Palm=FMath::Lerp(Palm,FromMap(S*.37,.413,Leading ? -.53 : -.19),FMath::SmoothStep(Leading ? .24f : .38f,.7f,Rise));
        Palm=FMath::Lerp(Palm,FromMap(S*.336,.702,-.029),Stand);
        const FVector RestKnee=FaceDown ? FromMap(.69*S,-.28,.05) : FromMap(.27*S,1,-.15);
        const FVector RestElbow=FaceDown ? FromMap(S*.87,.06,.73) : FromMap(S*.93,-.12,-.47);
        KneePole=FMath::Lerp(KneePole,FMath::Lerp(RestKnee,FromMap(S*.15,0,-1),FMath::SmoothStep(.17f,.56f,Rise)),Land);
        ElbowPole=FMath::Lerp(ElbowPole,FMath::Lerp(RestElbow,FromMap(S*.2,0,1),Gather),Land);
        if (Wet) { Sole=Hip+FromMap(S*.15,-.65,.38); Palm=Hip+FromMap(S*.72,.28,-.19); }
        Ankle=FMath::Lerp(Old.Foot,FMath::Lerp(Ankle,Sole,Land),Enter);
        Wrist=FMath::Lerp(Old.Hand,FMath::Lerp(Wrist,Palm,Land),Enter);
        BootQ=FQuat::Slerp(Old.Boot,FQuat::Slerp(BootQ,Joint(FootAngle),Land),Enter);
        if (!Wet)
        {
            const double Toe=-BootQ.GetForwardVector().Z;
            const double Depth=12.1*BootQ.GetUpVector().Z+5.4*Toe+FVector2D(8.3*BootQ.GetRightVector().Z,16.1*Toe).Size();
            Ankle.Z=FMath::Max(Ankle.Z,Depth); Wrist.Z=FMath::Max(Wrist.Z,7.8);
        }
        const FVector OldLeg=Old.Knee-(Root.TransformPosition(Parts[Thigh+I]->GetRelativeLocation())+Ankle)*.5;
        const FVector OldArm=Old.Elbow-(Root.TransformPosition(Parts[Shoulder+I]->GetRelativeLocation())+Wrist)*.5;
        const FQuat ShinQ=PoseLimb(*Parts[Thigh+I],*Parts[Shin+I],Root,Ankle,FMath::Lerp(OldLeg,KneePole,Enter),41.4,Wet ? -100. : 11.*Land);
        Parts[Boot+I]->SetRelativeRotation(ShinQ.Inverse()*BootQ);
        PoseLimb(*Parts[Shoulder+I],*Parts[Forearm+I],Root,Wrist,FMath::Lerp(OldArm,ElbowPole,Enter),35.6,Wet ? -100. : 9.3*Land);
        Parts[Jet+I]->SetVisibility(false);
    }
}

float UBusanPilotRig::FallEyeHeight(float Rise) const
{
    const FVector Skull=Parts[Head]->GetComponentTransform().TransformPosition(FVector(0,0,14));
    return FMath::Lerp(FMath::Clamp(float(Skull.Z-GetComponentLocation().Z),34.f,178.f),178.f,FMath::SmoothStep(.82f,1.f,Rise));
}

float UBusanPilotRig::FallRoll(float AgeSeconds,float Rise) const
{
    return FMath::RadiansToDegrees(-FallSide*(.105f+.12f*FallStrength)*FMath::SmoothStep(0.f,.18f,AgeSeconds)*(1-FMath::SmoothStep(.1f,.86f,Rise)));
}
