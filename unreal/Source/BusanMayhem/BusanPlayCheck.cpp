#include "BusanBenchmark.h"
#include "BusanCity.h"
#include "BusanPlayer.h"
#include "BusanStreetLife.h"
#include "Components/BoxComponent.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Engine/World.h"
#include "HAL/PlatformMisc.h"
#include "HAL/FileManager.h"
#include "Misc/CommandLine.h"
#include "Misc/Paths.h"
#include "UnrealClient.h"

void ABusanBenchmark::CheckPlay(ABusanPlayer& P)
{
    auto& Street=*P.City->Street;
    auto* Move=P.GetCharacterMovement();
    const FVector Base(0,0,30000);
    struct FRoadCase { const TCHAR* Key; int Model; double Speed,Pilot,Lane; };
    static const FRoadCase Roads[]={
        {TEXT("car_slow"),0,8,0,0},{TEXT("car_light"),0,12,0,0},{TEXT("car_normal"),0,18,0,0},
        {TEXT("bus_normal"),1,18,0,0},{TEXT("boat_relative"),2,7,-6,0},{TEXT("matched_speed"),0,18,18,0},
        {TEXT("opposing"),0,12,-6,0},{TEXT("beside"),0,18,0,3.8}};
    struct FPowerCase { const TCHAR* Key; int Power; double Distance; int Delay; };
    static const FPowerCase Powers[]={{TEXT("beam_near"),1,1.5,0},{TEXT("shell_half"),0,8.25,0},{TEXT("meteor_half"),2,28.5,0},
        {TEXT("meteor_escape"),2,28.5,1},{TEXT("meteor_cover"),2,28.5,2},{TEXT("wave"),3,20,0}};
    auto Record=[](const TCHAR* Key,int Value){ UE_LOG(LogTemp,Display,TEXT("BUSAN_PLAY %s=%d"),Key,Value); };
    auto Box=[&](FVector At,FVector Half)
    {
        auto* C=NewObject<UBoxComponent>(this);
        C->InitBoxExtent(Half); C->SetWorldLocation(At); C->SetCollisionProfileName(TEXT("BlockAll")); C->RegisterComponent();
        return C;
    };
    if (!TestFloor)
    {
        TestFloor=Box(Base-FVector(0,0,50),FVector(11000,6000,50));
        TestWall=Box(Base+FVector(0,6000,200),FVector(25,400,400));
        PracticeCover=Box(Base+FVector(0,6000,200),FVector(25,400,400));
        P.City->Progress->Quests.Init(16,4);
        auto& Route=Street.Roads.AddDefaulted_GetRef();
        Route.Add(Base-FVector(9000,0,0)); Route.Add(Base+FVector(9000,0,0));
    }
    const int NR=UE_ARRAY_COUNT(Roads);
    if (Scenario>=NR+UE_ARRAY_COUNT(Powers))
    {
        // Follow actual traffic, sidewalk streaming and G/1/2 dialogue in the live beach district.
        auto Relocate=[&](FVector Feet,FRotator View)
        {
            P.CancelAction(); P.ResetRecovery(); P.Swimming=false; P.Health=100;
            P.SetActorLocation(Feet+FVector(0,0,92),false,nullptr,ETeleportType::TeleportPhysics);
            P.LastPos=P.GetActorLocation(); Move->SetMovementMode(MOVE_Flying); Move->StopMovementImmediately();
            P.Controller->SetControlRotation(View);
        };
        if (FramesInCase==0)
        {
            P.City->SetGraphics(1);
            Relocate(BusanMap::FromMap(-1760,.02,503),FRotator::ZeroRotator);
            Street.Entries=Street.Exits=0;
            if (FParse::Value(FCommandLine::Get(),TEXT("BusanCaptureDir="),CaptureDir)) IFileManager::Get().MakeDirectory(*CaptureDir,true);
        }
        if (!CaptureDir.IsEmpty() && (FramesInCase==180 || FramesInCase==1510))
            FScreenshotRequest::RequestScreenshot(CaptureDir/(FramesInCase==180?TEXT("sidewalk.png"):TEXT("resident-chat.png")),false,false);
        if (FramesInCase==5)
        {
            Record(TEXT("crowd_capacity"),Street.Nearby.Num()>20 && Street.Nearby.Num()<=184);
            Record(TEXT("door_count"),Street.Doors.Num());
            Record(TEXT("shop_signs"),Street.Signs.Num());
        }
        if (FramesInCase==1500)
        {
            Record(TEXT("door_arrival"),Street.Entries>0); Record(TEXT("door_departure"),Street.Exits>0);
            const int Id=Street.ResidentId(1); const FVector At=Street.Walkers[Id].LastPosition;
            const FVector Offset(-160,-80,0);
            auto Facing=(-Offset).Rotation(); Facing.Pitch=-9;
            Relocate(At+Offset+FVector(0,0,8),Facing);
        }
        if (FramesInCase==1510) P.Interact();
        if (FramesInCase==1511)
        {
            Record(TEXT("resident_chat"),P.City->Talking && P.City->Partner==Street.ResidentId(1));
            P.SelectShell();
            Record(TEXT("local_story"),P.City->Talking && P.City->ReminderRead); P.Interact();
        }
        if (FramesInCase==1513)
        {
            P.Interact(); P.SelectBeam(); Record(TEXT("quest_hint"),P.City->Talking && P.City->ReminderRead); P.Interact();
            auto& W=Street.Walkers[Street.ResidentId(1)]; W.PanicUntil=Street.Clock+3;
            P.Interact(); Record(TEXT("panic_blocks_talk"),P.City->Partner!=Street.ResidentId(1));
            P.City->RestoreCity();
            Record(TEXT("resident_restored"),W.Health==100 && W.PanicUntil==0 && W.Door==INDEX_NONE);
        }
        if (FramesInCase==1514 || FramesInCase==1515)
        {
            const bool Air=FramesInCase==1515;
            Move->SetMovementMode(Air?MOVE_Flying:MOVE_Walking);
            P.Travel(FVector2D(.5,.5));
            Record(Air?TEXT("travel_air_cm"):TEXT("travel_ground_cm"),FMath::RoundToInt32(P.GetActorLocation().Z-92));
            Record(Air?TEXT("travel_air_pitch"):TEXT("travel_ground_pitch"),
                FMath::RoundToInt32(FMath::DegreesToRadians(FRotator::NormalizeAxis(P.GetControlRotation().Pitch))*1000.));
        }
        if (++FramesInCase<1517) return;
        UE_LOG(LogTemp,Display,TEXT("BUSAN_PLAY done"));
        SetActorTickEnabled(false); FPlatformMisc::RequestExitWithStatus(false,0); return;
    }
    const bool Driving=Scenario<NR;
    if (!FramesInCase)
    {
        P.CancelAction(); P.ResetRecovery(); P.Health=100; P.Swimming=false;
        P.SetActorLocation(Base+FVector(0,0,92),false,nullptr,ETeleportType::TeleportPhysics);
        P.LastPos=P.GetActorLocation(); P.Controller->SetControlRotation(FRotator::ZeroRotator);
        Move->SetMovementMode(MOVE_Flying); Move->StopMovementImmediately();
        for (float& Time:P.Cooldown) Time=0;
        TestWall->SetWorldLocation(Base+FVector(0,6000,200));
        PracticeCover->SetWorldLocation(Base+FVector(0,6000,200));
        if (FixtureVehicle!=INDEX_NONE)
        {
            const auto& Old=Street.Vehicles.Last();
            Street.Cars[Old.Model]->RemoveInstance(Old.Slot); Street.Vehicles.Pop(); FixtureVehicle=INDEX_NONE;
        }
        if (Driving)
        {
            const auto& C=Roads[Scenario];
            const double HalfLength=C.Model==0 ? 216.5 : C.Model==1 ? 420 : 500;
            const int Slot=Street.Cars[C.Model]->AddInstance(FTransform::Identity);
            const double Start=9000-HalfLength-320-Street.Clock*C.Speed*100;
            FixtureVehicle=Street.Vehicles.Add({Street.Roads.Num()-1,C.Model,Slot,Start,C.Speed*100,C.Lane*100,true});
            Move->Velocity=FVector(C.Pilot*100,0,0);
        }
        else
        {
            const auto& C=Powers[Scenario-NR];
            TestWall->SetWorldLocation(Base+FVector(C.Distance*100+25,0,200));
        }
        FirstHP=100; ContactKnocked=false; PushSign=0;
    }
    if (Driving)
    {
        const auto& C=Roads[Scenario];
        if (P.CanAct()) P.AddMovementInput(FVector::ForwardVector,C.Pilot/50.);
        if (P.Health<FirstHP)
        {
            FirstHP=P.Health; ContactKnocked=P.Recovering();
            const FVector V=ContactKnocked ? Move->PendingLaunchVelocity : Move->Velocity;
            PushSign=FMath::Sign(FMath::RoundToInt(V.X));
        }
        if (++FramesInCase<=42) return;
        Record(C.Key,FMath::RoundToInt(100-P.Health));
        Record(*(FString(C.Key)+TEXT("_push")),PushSign);
        Record(*(FString(C.Key)+TEXT("_down")),ContactKnocked);
    }
    else
    {
        const auto& C=Powers[Scenario-NR];
        if (FramesInCase==4)
        {
            if (C.Power==3) P.Wave();
            else { P.Select(C.Power); P.StartFire(); P.StopFire(); }
        }
        if (FramesInCase==5)
        {
            if (C.Delay==1) P.SetActorLocation(P.GetActorLocation()+FVector(0,8000,0),false,nullptr,ETeleportType::TeleportPhysics);
            if (C.Delay==2) PracticeCover->SetWorldLocation(Base+FVector(C.Distance*50,0,200));
        }
        if (++FramesInCase<=(C.Power==2 ? 81 : 17)) return;
        Record(C.Key,FMath::RoundToInt(100-P.Health));
    }
    ++Scenario; FramesInCase=0;
}
