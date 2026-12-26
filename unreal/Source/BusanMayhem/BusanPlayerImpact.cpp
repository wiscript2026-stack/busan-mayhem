#include "BusanPlayer.h"
#include "BusanCity.h"
#include "BusanPilotRig.h"
#include "Components/PrimitiveComponent.h"
#include "Engine/World.h"

void UBusanMovement::OnMovementUpdated(float Dt,const FVector& OldLocation,const FVector& OldVelocity)
{
    Super::OnMovementUpdated(Dt,OldLocation,OldVelocity);
    if (auto* P=Cast<ABusanPlayer>(CharacterOwner))
    {
        if (P->MotionFrame!=GFrameCounter) P->MotionStart=OldLocation;
        P->MotionFrame=GFrameCounter;
    }
}

FVector ABusanPlayer::BodyCenter() const
{
    return Recovering() ? Rig->TorsoCenter() : GetActorLocation()+FVector(0,0,3.7);
}

namespace
{
    constexpr double RecoilRadius[]={1650,300,5700,4500};
    constexpr int32 RecoilPeak[]={42,8,85,5};
}

int32 ABusanPlayer::RecoilDamage(int32 Skill,const FVector& Point) const
{
    if (Skill<0 || Skill>=UE_ARRAY_COUNT(RecoilRadius)) return 0;
    return FMath::RoundToInt(RecoilPeak[Skill]*(1.-FMath::SmoothStep(0.,RecoilRadius[Skill],FVector::Dist(BodyCenter(),Point))));
}

void ABusanPlayer::ApplyRecoil(int32 Skill,const FVector& Point)
{
    const int32 Amount=RecoilDamage(Skill,Point);
    if (!Amount || Health<=0) return;
    const FVector Center=BodyCenter();
    if (Skill!=3)
    {
        FHitResult H;
        FCollisionQueryParams Q(SCENE_QUERY_STAT(BusanRecoil),true,this);
        if (GetWorld()->LineTraceSingleByChannel(H,Center,Point,ECC_Visibility,Q) &&
            FVector::DistSquared(H.ImpactPoint,Point)>144.) return;
    }
    const TCHAR* Causes[]={TEXT("자신의 파괴탄"),TEXT("자신의 열선"),TEXT("자신의 운석"),TEXT("충격파 반동")};
    Hurt(Amount,Causes[Skill],Center-Point);
}

FString ABusanPlayer::DangerText(const FHitResult* Aim) const
{
    for (const auto& Shot:Shots)
        if (Shot.Power==2 && FVector::Dist(BodyCenter(),Shot.End)<RecoilRadius[2])
            return FString::Printf(TEXT("운석 착탄 %.1f초 전  ·  피하세요"),FMath::Max(0.f,Shot.Duration-Shot.Age));
    if (!Flying() && !Swimming && !Recovering() && GetVelocity().Z< -1700)
        return TEXT("추락 위험  ·  F로 비행");
    if (Aim && Power<4 && Cooldown[Power]<=0 && HurtUntil<=GetWorld()->GetTimeSeconds() && RecoilDamage(Power,Aim->ImpactPoint)>0)
    {
        const TCHAR* Names[]={TEXT("파괴탄"),TEXT("열선"),TEXT("운석"),TEXT("충격파")};
        return FString::Printf(TEXT("%s 근접 위험  ·  %.1f m"),Names[Power],FVector::Dist(BodyCenter(),Aim->ImpactPoint)/100.);
    }
    return {};
}

void UBusanMovement::CalcVelocity(float Dt,float Friction,bool Fluid,float Braking)
{
    const auto* Pilot=Cast<ABusanPlayer>(CharacterOwner);
    if (!Pilot || HasAnimRootMotion() || (MovementMode!=MOVE_Flying && MovementMode!=MOVE_Walking && MovementMode!=MOVE_Falling))
    {
        Super::CalcVelocity(Dt,Friction,Fluid,Braking);
        return;
    }
    if (Pilot->Recovering())
    {
        const double Drag=IsMovingOnGround() ? (Pilot->Swimming ? 9. : 6.8) : .86;
        const double Retain=FMath::Exp(-Dt*Drag);
        Velocity.X*=Retain; Velocity.Y*=Retain;
        return;
    }
    const bool Air=MovementMode==MOVE_Flying;
    FVector Wish=(Acceleration/GetMaxAcceleration()).GetClampedToMaxSize(1);
    Wish.Z*=.86;
    FVector Target=Wish*(Air ? MaxFlySpeed : MaxWalkSpeed);
    if (!Air) Target.Z=Velocity.Z;
    Velocity=FMath::Lerp(Velocity,Target,1.-FMath::Exp(-Dt*(Air ? 9. : 17.)));
}

FVector UBusanMovement::NewFallVelocity(const FVector& Initial,const FVector& Gravity,float Dt) const
{
    const auto* Pilot=Cast<ABusanPlayer>(CharacterOwner);
    const bool Thrown=Pilot && Pilot->Recovering();
    FVector V=Initial+Gravity*(Thrown ? 27./32. : 1.)*Dt;
    V.Z=FMath::Max(V.Z,Thrown ? -5500. : -6600.);
    return V;
}

void ABusanPlayer::MoveBlockedBy(const FHitResult& Hit)
{
    Super::MoveBlockedBy(Hit);
    SurfaceContact(Hit);
}

void ABusanPlayer::Landed(const FHitResult& Hit)
{
    SurfaceContact(Hit);
    Super::Landed(Hit);
}

void ABusanPlayer::SurfaceContact(const FHitResult& Hit)
{
    auto* Surface=Hit.GetComponent();
    if (!Started || !CanAct() || !Surface || !Hit.IsValidBlockingHit()) return;
    const FVector Velocity=GetCharacterMovement()->Velocity*.01;
    const FVector N=Hit.ImpactNormal.GetSafeNormal();
    const double Inward=-FVector::DotProduct(Velocity,N);
    const bool Floor=N.Z>.66, Fall=Floor && !Flying();
    int32 Amount=0;
    if (Fall)
    {
        const double Speed=FMath::Min(-Velocity.Z,Inward);
        if (Speed>17) Amount=FMath::CeilToInt(.016*(Speed*Speed-17*17));
    }
    else
    {
        const double Excess=Inward-(Floor ? 45. : 32.);
        if (Excess>0) Amount=FMath::CeilToInt(.28*Excess+.0016*Excess*Excess);
    }
    const bool Water=Surface->ComponentHasTag(TEXT("BusanWater"));
    if (Water) Amount=FMath::RoundToInt(Amount*.28);
    if (Amount<=0) return;
    const double Now=GetWorld()->GetTimeSeconds();
    // A city mesh tile contains many independent Godot buildings.
    const bool Facade=Surface->ComponentHasTag(TEXT("Facade"));
    const int32 Lot=Facade ? City->BuildingAt(Hit) : 0;
    const bool SameSurface=Lot>0 ? Lot==LastLot : LastLot==0 && LastSurface==Surface;
    const bool Repeat=Now==LastContact || (SameSurface && Now-LastContact<.20);
    LastSurface=Surface; LastLot=Lot; LastContact=Now;
    if (Repeat) return;
    FString Cause=Floor ? TEXT("지면 충돌") : TEXT("구조물 충돌");
    if (Facade) Cause=TEXT("건물 충돌");
    if (Surface->ComponentHasTag(TEXT("Bridge"))) Cause=TEXT("교량 충돌");
    if (Fall) Cause=TEXT("추락");
    if (Water) Cause=TEXT("수면 충돌");
    Hurt(Amount,Cause,N,Floor);
}

void ABusanPlayer::CancelAction()
{
    Firing=false; Boosting=false; PunchWait=-1;
    Rig->ResetAction();
    StopJumping();
    ConsumeMovementInputVector();
}

void ABusanPlayer::Hurt(int32 Amount,const FString& Cause,FVector Direction,bool Slam)
{
    if (Amount<=0 || Health<=0 || Page!="game") return;
    Health=FMath::Max(0.f,Health-Amount);
    HurtText=FString::Printf(TEXT("%s  −%d HP"),*Cause,Amount);
    HurtUntil=GetWorld()->GetTimeSeconds()+1.65f;
    CameraKick=FMath::Max(CameraKick,FMath::Clamp(.18f+Amount*.009f,.22f,.82f));
    City->Sound(Health<=0 ? TEXT("defeat") : TEXT("hit"),.4f);
    if (City->Talking)
    {
        City->CloseDialogue();
        if (Health>0) SetMenu();
    }
    if (Health<=0)
    {
        GetCharacterMovement()->DisableMovement(); OpenPage("defeat"); return;
    }
    if (Amount<14) return;
    CancelAction();
    auto* Move=GetCharacterMovement();
    const FVector Force=Direction.GetSafeNormal();
    const FVector Carry=FVector(Move->Velocity.X,Move->Velocity.Y,0);
    FVector Flat=Force.GetSafeNormal2D();
    if (Force.SizeSquared2D()<.018)
        Flat=Carry.SizeSquared()>10000 ? Carry.GetSafeNormal() : GetActorForwardVector()*(Slam ? 1. : -1.);
    Strength=FMath::Clamp((Amount-10)/64.f,.08f,1.f);
    const double Speed=Slam ? 115.+Strength*240. : 510.+Strength*1000.;
    FVector Recoil=(Flat*Speed+FVector::VectorPlaneProject(Carry,Flat).GetClampedToMaxSize(400)).GetClampedToMaxSize(1600);
    Recoil.Z=Slam ? -100. : FMath::Clamp(265.+Strength*520.+Force.Z*200.,140.,900.)*(Recovering() ? .76 : 1.);
    Rig->CaptureFall(Recoil,Strength,Slam);
    Recovery=ERecovery::Thrown;
    RecoveryAge=AirTime=GroundTime=Rise=0;
    RestTime=.64f+.54f*Strength; RiseTime=1.08f+.26f*Strength;
    SupportNormal=FVector::UpVector;
    Swimming=false;
    // CharacterMovement finishes sliding after notifying us. Apply the rebound on its next move.
    Move->SetMovementMode(MOVE_Falling);
    LaunchCharacter(Recoil,true,true);
}

void ABusanPlayer::UpdateRecovery(float Dt)
{
    if (!Recovering()) return;
    RecoveryAge+=Dt;
    auto* Move=GetCharacterMovement();
    if (!Move->IsMovingOnGround() || !Move->CurrentFloor.IsWalkableFloor())
    {
        if (Recovery!=ERecovery::Thrown)
        {
            Rig->CaptureFall(GetVelocity(),Strength,false);
            RecoveryAge=AirTime=GroundTime=Rise=0;
            Recovery=ERecovery::Thrown; SupportNormal=FVector::UpVector;
        }
        AirTime+=Dt;
        return;
    }
    if (Recovery==ERecovery::Thrown)
    {
        Recovery=ERecovery::Down;
        if (Swimming) { RestTime=.38f; RiseTime=.54f; }
    }
    SupportNormal=FMath::Lerp(SupportNormal,Move->CurrentFloor.HitResult.ImpactNormal,1.-FMath::Exp(-19.*Dt)).GetSafeNormal();
    GroundTime+=Dt;
    if (GroundTime<RestTime) return;
    Recovery=ERecovery::Rising;
    Rise=FMath::Clamp((GroundTime-RestTime)/RiseTime,0.f,1.f);
    if (Rise>=1)
    {
        Move->StopMovementImmediately();
        Recovery=ERecovery::Free;
        Rig->SetRelativeRotation(FRotator::ZeroRotator);
    }
}

void ABusanPlayer::ResetRecovery()
{
    MotionFrame=MAX_uint64;
    Recovery=ERecovery::Free; Rise=0;
    LastContact=-1; LastLot=0; LastSurface.Reset(); HurtUntil=0; HurtText.Reset();
    GetCharacterMovement()->ClearAccumulatedForces();
    Rig->SetRelativeRotation(FRotator::ZeroRotator);
}

FString ABusanPlayer::RecoveryText() const
{
    if (Recovery==ERecovery::Thrown) return TEXT("균형을 잃었습니다");
    if (Recovery==ERecovery::Down) return Swimming ? TEXT("물에 빠졌습니다") : TEXT("잠시 후 자동으로 일어납니다");
    return Swimming ? TEXT("수영 준비 중") : TEXT("일어나는 중");
}
