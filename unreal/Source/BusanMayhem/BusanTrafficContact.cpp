#include "BusanStreetLife.h"
#include "BusanPlayer.h"
#include "GameFramework/CharacterMovementComponent.h"

namespace
{
    bool EnterHull(const FVector& A,const FVector& B,const FVector& Extent,int32& Axis,double& Sign)
    {
        if (FBox(-Extent,Extent).IsInsideOrOn(A)) return false;
        double First=0,Last=1;
        Axis=INDEX_NONE;
        for (int I=0; I<3; ++I)
        {
            const double D=B[I]-A[I];
            if (FMath::Abs(D)<UE_SMALL_NUMBER)
            {
                if (FMath::Abs(A[I])>Extent[I]) return false;
                continue;
            }
            const double NearFace=-FMath::Sign(D);
            const double Enter=(NearFace*Extent[I]-A[I])/D, Leave=(-NearFace*Extent[I]-A[I])/D;
            if (Enter>=First) { First=Enter; Axis=I; Sign=NearFace; }
            Last=FMath::Min(Last,Leave);
            if (First>Last) return false;
        }
        return Axis!=INDEX_NONE;
    }

    void Separate(ABusanPlayer& P,const FQuat& Frame,const FVector& At,const FVector& Half,const FVector& Face,float Dt)
    {
        const int Axis=Face.X!=0 ? 0 : Face.Y!=0 ? 1 : 2;
        const double Depth=Half[Axis]-At[Axis]*Face[Axis];
        if (Depth<=0 || Depth>Half[Axis]) return;
        for (int I=0; I<3; ++I) if (I!=Axis && FMath::Abs(At[I])>=Half[I]) return;
        FVector Shift=Face*(Depth+2.5);
        if (Axis==0) Shift.Y=(At.Y>=0 ? 1. : -1.)*FMath::Min(Half.Y+8.-FMath::Abs(At.Y),800.*Dt);
        P.AddActorWorldOffset(Frame.RotateVector(Shift),true);
    }
}

void ABusanStreetLife::VehicleContact(ABusanPlayer& P,FVehicle& V,const FVector& Center,const FVector& Size,float Dt)
{
    const FVector End=P.GetActorLocation()+FVector(0,0,3.7);
    const FVector Start=P.MotionFrame==GFrameCounter ? P.MotionStart+FVector(0,0,3.7) : End;
    if (Dt<=UE_SMALL_NUMBER || FVector::DistSquared(V.Position,Center)>FMath::Square(Dt*4200.+9.) ||
        FVector::DistSquared(Start,V.Position)>=FMath::Square(1600.)) return;
    const FVector A=V.Frame.UnrotateVector(Start-V.Position), B=V.Frame.UnrotateVector(End-Center);
    const FVector Half=Size*.5+FVector(48)+V.Frame.UnrotateVector(FVector::UpVector).GetAbs()*47.7;
    if (Clock-V.LastTouch<.60)
    {
        Separate(P,V.Frame,B,Half,V.Face,Dt);
        return;
    }
    int32 Axis; double Sign=0;
    if (!EnterHull(A,B,Half,Axis,Sign)) return;
    const double Speed=(A[Axis]-B[Axis])*Sign/(Dt*100.);
    if (Speed<=9.) return;
    const double Excess=1.75*FMath::Min(Speed-9.,24.)+.28*FMath::Max(0.,Speed-33.);
    const int32 Amount=FMath::Min(82,FMath::CeilToInt(Excess*(Size.X>600 ? 1.28 : 1.)));
    V.LastTouch=Clock;
    V.Face=FVector::ZeroVector; V.Face[Axis]=Sign;
    const FVector Normal=V.Frame.RotateVector(V.Face);
    Separate(P,V.Frame,B,Half,V.Face,Dt);
    const TCHAR* Label[]={TEXT("차량 충돌"),TEXT("버스 충돌"),TEXT("선박 충돌")};
    P.Hurt(Amount,Label[V.Model],Normal);
    if (P.Health<=0 || P.Recovering()) return;
    auto* Move=P.GetCharacterMovement();
    Move->Velocity=FVector::VectorPlaneProject(Move->Velocity,Normal)+Normal*FMath::Clamp(Speed*68.,500.,1800.);
    if (!P.Flying())
    {
        Move->SetMovementMode(MOVE_Falling);
        Move->Velocity.Z=FMath::Max(Move->Velocity.Z,340.);
    }
}
