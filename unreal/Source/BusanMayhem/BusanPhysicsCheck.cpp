#include "BusanBenchmark.h"
#include "BusanCity.h"
#include "BusanPilotRig.h"
#include "BusanPlayer.h"
#include "Camera/CameraComponent.h"
#include "Components/BoxComponent.h"
#include "Components/DecalComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/World.h"
#include "HAL/PlatformMisc.h"
#include "HAL/FileManager.h"
#include "Misc/CommandLine.h"
#include "Misc/Paths.h"
#include "UnrealClient.h"

bool ABusanBenchmark::CheckFallPoses(ABusanPlayer& P)
{
    // Mirror tools/test-player-falls.gd, including the sole outline, initial pose
    // continuity and the sign of the landing direction. All tolerances are cm.
    auto& Rig=*P.Rig;
    const FRotator OldHeading=P.GetActorRotation();
    P.SetActorRotation(FRotator(0,FMath::RadiansToDegrees(.57f),0));
    double LinkError=0, MinSole=0, MinJoint=0, HeadStep=0;
    bool Good=true;
    for (const float Force:{.08f,.48f,1.f}) for (int Direction=0; Direction<8; ++Direction)
    for (int Gait=0; Gait<3; ++Gait) for (int Slope=0; Slope<2; ++Slope)
    {
        Rig.SetRelativeRotation(FRotator::ZeroRotator);
        const FVector Push=FVector::BackwardVector.RotateAngleAxis(Direction*45.,FVector::UpVector);
        const FVector Floor=Slope ? FVector(.09,.12,1).GetSafeNormal() : FVector::UpVector;
        Rig.Animate(.18f,-.2f,FVector(800,100,Gait==2 ? -3600 : 0),Gait==1,false,Gait==0);
        Rig.CaptureFall(Push,Force,Gait==2);
        FVector Previous=Rig.Parts[Rig.Head]->GetComponentLocation();
        const float Air=Gait==2 ? 0.f : .24f+.32f*Force;
        for (int Frame=0; Frame<173; ++Frame)
        {
            const float T=Frame/60.f, Down=FMath::Max(0.f,T-Air), Rise=FMath::Clamp((Down-.8f)/1.19f,0.f,1.f);
            const FVector N=FMath::Lerp(FVector::UpVector,Floor,FMath::SmoothStep(0.f,.19f,Down)).GetSafeNormal();
            Rig.DrawFall(T,FMath::Min(T,Air),Down,Rise,N,false);
            const FVector Head=Rig.Parts[Rig.Head]->GetComponentLocation(), Origin=Rig.GetComponentLocation();
            const double Jump=FVector::Dist(Head,Previous);
            Good&=!Head.ContainsNaN() && (Frame!=0 || Jump<.1);
            HeadStep=FMath::Max(HeadStep,Jump); Previous=Head;
            if (Down>.48f && Down<.79f)
                Good&=FVector::DotProduct(Head-Origin,N)<49 && FVector::DotProduct(Head-Rig.Parts[Rig.Chest]->GetComponentLocation(),Push)>47;
            for (int I=0; I<2; ++I)
            {
                const FVector Knee=Rig.Parts[Rig.Shin+I]->GetComponentLocation(), Elbow=Rig.Parts[Rig.Forearm+I]->GetComponentLocation();
                const FTransform Foot=Rig.Parts[Rig.Boot+I]->GetComponentTransform();
                Good&=!Knee.ContainsNaN() && !Elbow.ContainsNaN() && !Foot.ContainsNaN();
                LinkError=FMath::Max3(LinkError,FMath::Abs(FVector::Dist(Knee,Rig.Parts[Rig.Thigh+I]->GetComponentLocation())-42.4),
                    FMath::Abs(FVector::Dist(Knee,Foot.GetLocation())-41.4));
                LinkError=FMath::Max(LinkError,FMath::Abs(FVector::Dist(Elbow,Rig.Parts[Rig.Shoulder+I]->GetComponentLocation())-32.));
                if (Down>.45f && Rise<.75f)
                {
                    MinJoint=FMath::Min3(MinJoint,FVector::DotProduct(Knee-Origin,N),FVector::DotProduct(Elbow-Origin,N));
                    for (int J=0; J<12; ++J)
                    {
                        const double U=J*UE_TWO_PI/12.;
                        const FVector Sole=Foot.TransformPosition(BusanMap::FromMap(.083*FMath::Cos(U),-.121,.161*FMath::Sin(U)-.054));
                        MinSole=FMath::Min(MinSole,FVector::DotProduct(Sole-Origin,N));
                    }
                }
            }
        }
        Good&=Rig.Parts[Rig.Chest]->GetRelativeLocation().Z>95 && FVector::DotProduct(Rig.GetForwardVector(),P.GetActorForwardVector())>.999;
    }
    P.SetActorRotation(OldHeading); Rig.SetRelativeRotation(FRotator::ZeroRotator);
    Rig.Animate(0,0,FVector::ZeroVector,false,false,true);
    const bool WasThird=Rig.ThirdView;
    Rig.SetView(true,false);
    const FVector N=FVector(.09,.12,1).GetSafeNormal();
    const FVector Sole=Rig.Parts[Rig.Boot]->GetComponentTransform().TransformPosition(FVector(5.4,0,-5.8));
    Rig.ContactShadows(true,false,Sole,N);
    bool Contact=Rig.Contacts[0]->IsVisible() && !Rig.Contacts[6]->IsVisible() &&
        FVector::Dist(Rig.Contacts[0]->GetComponentLocation(),Sole)<.1;
    const FVector Chest=Rig.Parts[Rig.Chest]->GetComponentTransform().TransformPosition(FVector(0,0,21));
    Rig.ContactShadows(true,true,Chest,N);
    Contact&=Rig.Contacts[6]->IsVisible() && FVector::Dist(Rig.Contacts[6]->GetComponentLocation(),Chest)<.1;
    Rig.ContactShadows(false,true,Chest,N);
    for (const auto& Spot:Rig.Contacts) Contact&=!Spot->IsVisible();
    Rig.SetView(WasThird,!WasThird && P.Power==4);
    Good&=Contact;
    UE_LOG(LogTemp,Display,TEXT("BUSAN_PHYSICS grounded boot, prone torso and airborne contact shadows=%d"),int(Contact));
    UE_LOG(LogTemp,Display,TEXT("BUSAN_PHYSICS suit cases=144 link error=%.5f cm, sole min=%.5f cm, joint min=%.5f cm, head step=%.3f cm, pose=%d"),
        LinkError,MinSole,MinJoint,HeadStep,int(Good));
    return Good && LinkError<.1 && MinSole>-.1 && MinJoint>-.1 && HeadStep<34;
}

// Elevated anonymous fixtures exercise the same swept movement, skeletal pose and input
// functions used in a normal play session. The ocean test uses the actual city surface.
void ABusanBenchmark::CheckPhysics(ABusanPlayer& P,float Dt)
{
    const FVector Base(0,0,32000);
    auto* Move=P.GetCharacterMovement();
    PhysicsTime+=Dt;
    auto Fail=[&](const TCHAR* Reason)
    {
        UE_LOG(LogTemp,Error,TEXT("BUSAN_PHYSICS failed step=%d reason=%s hp=%.0f pos=%s vel=%s state=%d cause=%s"),
            Step,Reason,P.Health,*P.GetActorLocation().ToString(),*Move->Velocity.ToString(),int(P.Recovery),*P.HurtText);
        SetActorTickEnabled(false); FPlatformMisc::RequestExitWithStatus(false,1);
    };
    if (PhysicsTime>12) { Fail(TEXT("phase timeout")); return; }
    auto Next=[&]() { ++Step; PhysicsTime=0; };
    auto Put=[&](FVector Where,EMovementMode Mode,FVector Velocity=FVector::ZeroVector)
    {
        P.CancelAction(); P.ResetRecovery(); P.Swimming=false; P.Health=100;
        P.SetActorLocation(Where,false,nullptr,ETeleportType::TeleportPhysics);
        P.LastPos=Where;
        P.Controller->SetControlRotation(FRotator::ZeroRotator);
        Move->SetMovementMode(Mode); Move->Velocity=Velocity;
    };
    auto Box=[&](FVector Center,FVector Extent,FName Tag)
    {
        auto* C=NewObject<UBoxComponent>(this);
        C->InitBoxExtent(Extent); C->SetWorldLocation(Center);
        C->SetCollisionProfileName(TEXT("BlockAll")); C->CanCharacterStepUpOn=ECB_No;
        C->ComponentTags.Add(Tag); C->RegisterComponent();
        return C;
    };
    const FVector Loc=P.GetActorLocation();
    switch (Step)
    {
    case 0:
        if (!P.City->ReadyForPlay || !P.Rig->Complete()) { Fail(TEXT("missing city or suit")); return; }
        if (!CheckFallPoses(P)) { Fail(TEXT("original suit pose invariants")); return; }
        TestFloor=Box(Base-FVector(0,0,50),FVector(9000,9000,50),TEXT("Platform"));
        Box(Base-FVector(0,0,770),FVector(9000,9000,50),TEXT("Platform"));
        TestWall=Box(Base+FVector(800,0,6000),FVector(30,6000,6000),TEXT("Facade"));
        Put(Base+FVector(726,0,1200),MOVE_Flying,FVector(1800,0,0));
        Next(); return;
    case 1:
        if (PhysicsTime<.22f) return;
        if (P.Health!=100 || Loc.X<733 || Loc.X>737) { Fail(TEXT("slow contact should stop without damage")); return; }
        Put(Base+FVector(733,0,1200),MOVE_Flying,FVector(600,4800,0)); Next(); return;
    case 2:
        P.Right(1);
        if (PhysicsTime<.22f) return;
        if (P.Health!=100 || Loc.Y<520 || Loc.X>737) { Fail(TEXT("glancing slide")); return; }
        Put(Base+FVector(-3600,0,1700),MOVE_Flying); Next(); return;
    case 3:
        P.Forward(1);
        if (P.Health>=100) return;
        if (P.Health!=94 || !P.Flying() || !P.HurtText.Contains(TEXT("건물 충돌"))) { Fail(TEXT("normal flight damage")); return; }
        FirstHP=P.Health; Next(); return;
    case 4:
        P.Forward(1);
        if (PhysicsTime<.5f) return;
        if (P.Health!=FirstHP) { Fail(TEXT("wall charged duplicate damage")); return; }
        UE_LOG(LogTemp,Display,TEXT("BUSAN_PHYSICS safe glide, wall slide, normal flight wall damage=%.0f"),100-P.Health);
        Put(Base+FVector(-6000,0,9600),MOVE_Flying); P.StartBoost(); Next(); return;
    case 5:
        P.Forward(1);
        if (!P.Recovering())
        {
            if (Loc.X>200 && P.PunchWait<0) P.StartFire();
            return;
        }
        FirstHP=P.Health;
        if (FirstHP<30 || FirstHP>60 || P.Firing || P.PunchWait>=0 || P.Flying() || P.Rig->LeadHand()!=1)
        { Fail(TEXT("boost impact did not interrupt the airborne punch")); return; }
        UE_LOG(LogTemp,Display,TEXT("BUSAN_PHYSICS boosted wall damage=%.0f"),100-FirstHP);
        Next(); return;
    case 6:
        P.Flight(); P.StartFire();
        if (P.Flying() || P.Firing || P.Health!=FirstHP) { Fail(TEXT("input or secondary damage while down")); return; }
        SawAir|=P.Recovery==ABusanPlayer::ERecovery::Thrown && P.AirTime>2;
        SawDown|=P.Recovery==ABusanPlayer::ERecovery::Down && P.Rig->FallEyeHeight(P.Rise)<95;
        if (P.Recovery!=ABusanPlayer::ERecovery::Rising) return;
        if (!SawDown || !SawAir) { Fail(TEXT("airtime or prone pose")); return; }
        TestFloor->SetCollisionEnabled(ECollisionEnabled::NoCollision); Next(); return;
    case 7:
        if (P.Recovery==ABusanPlayer::ERecovery::Thrown) SawRise=true;
        if (P.Recovering()) return;
        if (!SawRise || Loc.Z>Base.Z-600 || P.Health!=FirstHP) { Fail(TEXT("lost support or safe secondary landing")); return; }
        P.StartFire(); P.StopFire();
        if (P.PunchWait<0 || P.Rig->LeadHand()!=0) { Fail(TEXT("control after rise")); return; }
        P.CancelAction(); TestFloor->SetCollisionEnabled(ECollisionEnabled::QueryOnly);
        Put(Base+FVector(0,0,2892),MOVE_Falling); Next(); return;
    case 8:
        if (P.Health>=100) return;
        FirstHP=100-P.Health;
        if (FirstHP<22 || FirstHP>26 || !P.Recovering() || !P.HurtText.Contains(TEXT("추락"))) { Fail(TEXT("dry fall")); return; }
        for (int X=-200000; X<=200000; X+=10000) for (int Y=-260000; Y<=260000; Y+=10000)
        {
            const FVector Sea(X,Y,-165);
            if (P.City->Ground(Sea)>-200) continue;
            FHitResult H;
            if (!GetWorld()->LineTraceSingleByChannel(H,Sea+FVector(0,0,3000),Sea-FVector(0,0,100),ECC_Pawn,
                FCollisionQueryParams(SCENE_QUERY_STAT(BusanCheckWater),false,&P)) || !H.GetComponent() ||
                !H.GetComponent()->ComponentHasTag(TEXT("BusanWater"))) continue;
            WaterAt=Sea;
            Put(Sea+FVector(0,0,2892),MOVE_Falling); Next(); return;
        }
        Fail(TEXT("missing ocean support")); return;
    case 9:
        if (!P.Swimming) return;
        if (100-P.Health!=FMath::RoundToInt(FirstHP*.28) || P.Recovering() || !P.HurtText.Contains(TEXT("수면 충돌")))
        { Fail(TEXT("water multiplier")); return; }
        UE_LOG(LogTemp,Display,TEXT("BUSAN_PHYSICS dry fall=%.0f water fall=%.0f, support loss, prone and rise passed"),FirstHP,100-P.Health);
        Put(Base+FVector(620,0,1200),MOVE_Flying);
        P.Cooldown[4]=0; P.StartFire(); P.StopFire(); Next(); return;
    case 10:
        if (PhysicsTime<.09f && P.HitFlash>0) { Fail(TEXT("early punch contact")); return; }
        if (P.HitFlash<=0) return;
        if (PhysicsTime<.12f || PhysicsTime>.18f || P.Rig->Extension()<.88f) { Fail(TEXT("strike at peak extension")); return; }
        Next(); return;
    case 11:
        if (PhysicsTime<.4f) return;
        P.StartFire(); P.StopFire(); P.OpenPage("pause"); P.OpenPage("game");
        if (P.PunchWait>=0 || P.Rig->Extension()!=0) { Fail(TEXT("stale punch after menu")); return; }
        Put(Base+FVector(0,0,2892),MOVE_Falling); P.Health=10; Next(); return;
    case 12:
        if (P.Health>0) return;
        if (P.Page!="defeat") { Fail(TEXT("lethal landing")); return; }
        P.Activate(TEXT("retry"));
        if (P.Health!=100 || P.Recovering() || P.Page!="game" || P.PunchWait>=0 || P.Flying()) { Fail(TEXT("retry reset")); return; }
        Put(WaterAt+FVector(0,0,8292),MOVE_Falling); SawDown=SawRise=false; Next(); return;
    case 13:
        SawDown|=P.Swimming && P.Recovery==ABusanPlayer::ERecovery::Down && P.RecoveryText()==TEXT("물에 빠졌습니다");
        SawRise|=P.Swimming && P.Recovery==ABusanPlayer::ERecovery::Rising && P.RecoveryText()==TEXT("수영 준비 중");
        if (!SawRise || P.Recovering()) return;
        if (!SawDown || !P.Swimming || P.Health>=87) { Fail(TEXT("water recovery and swim")); return; }
        Put(Base+FVector(100,100,4092),MOVE_Flying); Next(); return;
    case 14:
        P.Vertical(-1);
        if (PhysicsTime<1.6f) return;
        if (!P.Flying() || P.Health!=100 || FMath::Abs(Loc.Z-Base.Z-92)>3) { Fail(TEXT("ordinary flying descent")); return; }
        Put(Base+FVector(100,100,6092),MOVE_Flying); P.StartBoost(); Next(); return;
    case 15:
        P.Vertical(-1);
        if (P.Health>=100) return;
        if (!P.Recovering() || !P.HurtText.Contains(TEXT("지면 충돌"))) { Fail(TEXT("boosted flying descent")); return; }
        // Sample an anonymous cooked facade. The sweep exercises the normal city's
        // complex collision and owner mapping, in addition to the controlled boxes.
        for (int Y=-160000; Y<=160000; Y+=10000) for (int X=-160000; X<=160000; X+=10000)
        {
            FVector Probe(X,Y,0);
            Probe.Z=P.City->Ground(Probe)+1100;
            const FCollisionQueryParams Q(SCENE_QUERY_STAT(BusanCheckFacade),false,&P);
            FHitResult H;
            if (!GetWorld()->LineTraceSingleByChannel(H,Probe,Probe+FVector(6500,0,0),ECC_Pawn,Q) ||
                !H.GetComponent() || !H.GetComponent()->ComponentHasTag(TEXT("Facade")) || FMath::Abs(H.ImpactNormal.Z)>.03 ||
                P.City->BuildingAt(H)<=0) continue;
            const FVector Start=H.ImpactPoint+H.ImpactNormal*210;
            if (GetWorld()->OverlapBlockingTestByChannel(Start,FQuat::Identity,ECC_Pawn,FCollisionShape::MakeCapsule(34,92),Q)) continue;
            ContactDirection=-H.ImpactNormal;
            Put(Start,MOVE_Flying,ContactDirection*5000);
            P.AddMovementInput(ContactDirection,1);
            Next(); return;
        }
        Fail(TEXT("no cooked facade found")); return;
    case 16:
        P.AddMovementInput(ContactDirection,1);
        if (P.Health>=100) return;
        if (P.Health!=94 || P.LastLot<=0 || !P.HurtText.Contains(TEXT("건물 충돌"))) { Fail(TEXT("cooked building impact")); return; }
        UE_LOG(LogTemp,Display,TEXT("BUSAN_PHYSICS cooked facade damage=%.0f lot resolved"),100-P.Health);
        if (FParse::Value(FCommandLine::Get(),TEXT("BusanCaptureDir="),CaptureDir))
        {
            IFileManager::Get().MakeDirectory(*CaptureDir,true);
            FRotator Facing; bool Airborne;
            const FVector Beach=P.City->StartPoint(Facing,Airborne);
            Put(Beach+FVector(0,0,2800),MOVE_Falling);
            P.City->Progress->ThirdPerson=true; P.SetView();
            P.Controller->SetControlRotation(Facing);
            Next(); return;
        }
        Step=19; return;
    case 17:
        if (P.Recovery!=ABusanPlayer::ERecovery::Down || P.GroundTime<.50f) return;
        FScreenshotRequest::RequestScreenshot(FPaths::Combine(CaptureDir,TEXT("14-fall-down.png")),false,false);
        Next(); return;
    case 18:
        if (P.Recovery!=ABusanPlayer::ERecovery::Rising || P.Rise<.48f || FScreenshotRequest::IsScreenshotRequested()) return;
        FScreenshotRequest::RequestScreenshot(FPaths::Combine(CaptureDir,TEXT("15-fall-rise.png")),false,false);
        Next(); return;
    case 19:
        if (FScreenshotRequest::IsScreenshotRequested()) return;
        UE_LOG(LogTemp,Display,TEXT("BUSAN_PHYSICS done"));
        SetActorTickEnabled(false); FPlatformMisc::RequestExitWithStatus(false,0); return;
    }
}
