#include "BusanBenchmark.h"
#include "BusanCity.h"
#include "BusanStreetLife.h"
#include "BusanPlayer.h"
#include "BusanPilotRig.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/Engine.h"
#include "Engine/GameViewportClient.h"
#include "Engine/World.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/PlayerController.h"
#include "HAL/IConsoleManager.h"
#include "HAL/PlatformMisc.h"
#include "HAL/PlatformTime.h"
#include "Misc/CommandLine.h"
#include "RHI.h"
#include "DynamicRHI.h"
#include "InputKeyEventArgs.h"
#include "HAL/FileManager.h"
#include "Misc/Paths.h"
#include "Misc/FileHelper.h"
#include "Kismet/GameplayStatics.h"
#include "UnrealClient.h"

namespace
{
    bool CheckProfiles()
    {
        const FString Dir=FPaths::ProjectSavedDir()/TEXT("Automation/BusanProfiles");
        IFileManager::Get().MakeDirectory(*Dir,true);
        TOptional<bool> Window;
        auto Load=[&](const TCHAR* Name,const FString& Contents)
        {
            const FString File=Dir/Name;
            if (!FFileHelper::SaveStringToFile(Contents,*File)) return static_cast<UBusanProgress*>(nullptr);
            return ABusanCity::LoadProfile(nullptr,File,Window);
        };
        auto* Old=Load(TEXT("legacy.cfg"),TEXT("[play]\nflown=1000.0\nwalked=150.0\ncontacts=PackedStringArray(\"a\", \"b\", \"c\", \"a\")\n"));
        if (!Old || Old->Quests!=TArray<int32>({16,16,16,16})) return false;
        auto* New=Load(TEXT("current.cfg"),TEXT("[play]\nquests=PackedInt32Array(-1, 1, -1, -1)\nbest=1234\nquality=2\nhour=0\nsensitivity=1.75\nvolume=37\nfullscreen=true\nthird_person=true\n"));
        if (!New || New->Quests!=TArray<int32>({-1,1,-1,-1}) || New->Graphics!=2 || New->Best!=1234 ||
            New->Hour!=0 || New->Sensitivity!=1.75f || New->Volume!=37 || !New->ThirdPerson || !Window.Get(false)) return false;
        auto* Bad=Load(TEXT("malformed.cfg"),TEXT("[play]\nvolume=n/a\nminimap=invalid\nquality=broken\nquests=PackedInt32Array(0,,x,2,1)\n"));
        if (!Bad || Bad->Volume!=55 || !Bad->Minimap || Bad->Graphics!=1 || Bad->Quests!=TArray<int32>({-1,-1,-1,-1})) return false;
        TArray<uint8> Saved,Read; const FString File=Dir/TEXT("existing.sav");
        if (!UGameplayStatics::SaveGameToMemory(New,Saved) || !FFileHelper::SaveArrayToFile(Saved,*File) || !FFileHelper::LoadFileToArray(Read,*File)) return false;
        auto* Existing=Cast<UBusanProgress>(UGameplayStatics::LoadGameFromMemory(Read));
        if (!Existing || ABusanCity::LoadProfile(Existing,Dir/TEXT("legacy.cfg"),Window)!=Existing ||
            Existing->Best!=1234 || Existing->Quests!=New->Quests || Window.IsSet()) return false;
        UE_LOG(LogTemp,Display,TEXT("BUSAN_CHECK profiles legacy current malformed existing ok"));
        return true;
    }

    bool CheckGameplay(ABusanPlayer& Player)
    {
        if (!CheckProfiles()) return false;
        ABusanCity& City=*Player.City;
        if (!City.ReadyForPlay) return false;
        FRotator Facing;
        bool Airborne=false;
        const FVector Start=City.StartPoint(Facing,Airborne);
        FHitResult Ground;
        FCollisionQueryParams Query(SCENE_QUERY_STAT(BusanGroundCheck),true,&Player);
        if (Airborne || !City.GetWorld()->LineTraceSingleByChannel(Ground,Start+FVector(0,0,100),
            Start-FVector(0,0,1200),ECC_Visibility,Query)) return false;

        auto Talk=[&]()
        {
            const FVector Eyes=City.Waypoint(Start)+FVector(-140,0,-45);
            return City.Interact(Eyes,FVector::ForwardVector,Eyes-FVector(0,0,130)) && City.Dialogue(true);
        };
        for (const int32 Job : {1,3,0,2})
        {
            if (City.HasPower(Job) || !Talk()) return false;
            FVector Previous=Start;
            if (Job==1)
            {
                for (int32 I=0; I<2; ++I)
                    if (!City.Interact(City.Waypoint(Start)+FVector(0,0,130),FVector::ForwardVector,City.Waypoint(Start))) return false;
            }
            else if (Job==3)
            {
                for (int32 I=0; I<3; ++I)
                {
                    const FVector Beacon=City.Waypoint(Start);
                    City.AimObjective(Beacon-FVector(3000,0,0),Beacon,1);
                }
            }
            else if (Job==0)
            {
                for (int32 I=0; I<4; ++I)
                {
                    const FVector Gate=City.Waypoint(Previous);
                    const FVector Delta=(Gate-Previous).GetSafeNormal2D()*350;
                    City.CrossGate(Gate-Delta,Gate+Delta);
                    Previous=Gate;
                }
            }
            else
            {
                const FVector Star=City.Waypoint(Start);
                if (City.Progress->Hour!=2) City.ChangeHour();
                City.Wave(Star);
                if (City.Progress->Quests[Job]!=0) return false;
                City.AimObjective(Star-FVector(2500,0,0),Star,0);
                City.Wave(Star);
            }
            if (!Talk() || !City.HasPower(Job)) return false;
            UE_LOG(LogTemp,Display,TEXT("BUSAN_CHECK quest %d reward claimed"),Job);
        }
        City.RestoreCity();
        City.StartPoint(Facing,Airborne);
        return Airborne && City.Score==0;
    }
}

ABusanBenchmark::ABusanBenchmark()
{
    PrimaryActorTick.bCanEverTick=true;
    PrimaryActorTick.TickGroup=TG_PostUpdateWork;
    PrimaryActorTick.bTickEvenWhenPaused=true;
}

bool ABusanBenchmark::SkipTitle()
{
    const TCHAR* Cmd=FCommandLine::Get();
    return FParse::Param(Cmd,TEXT("BusanBench")) || FParse::Param(Cmd,TEXT("BusanCheck")) ||
        FParse::Param(Cmd,TEXT("BusanPhysicsCheck")) || FParse::Param(Cmd,TEXT("BusanPlayCheck"));
}

bool ABusanBenchmark::Requested()
{
    return SkipTitle() || FParse::Param(FCommandLine::Get(),TEXT("BusanPresentationCheck"));
}

void ABusanBenchmark::CheckPresentation(ABusanPlayer& P,APlayerController& PC)
{
    auto* HUD=Cast<ABusanHUD>(PC.GetHUD());
    const double Now=FPlatformTime::Seconds();
    if (!HUD || !GEngine || !GEngine->GameViewport || !GEngine->GameViewport->Viewport) return;
    if (StepTime==0) StepTime=Now;
    auto Fail=[&](const TCHAR* Why)
    {
        UE_LOG(LogTemp,Error,TEXT("BUSAN_UI failed step=%d page=%s reason=%s"),Step,*P.Page.ToString(),Why);
        SetActorTickEnabled(false); FPlatformMisc::RequestExitWithStatus(false,1);
    };
    if (Now-StepTime>35) { Fail(TEXT("timed out")); return; }
    if (++PhaseFrames<3) return;
    auto Next=[&]() { ++Step; PhaseFrames=0; StepTime=Now; };
    auto Key=[&](FKey K,EInputEvent Event)
    {
        PC.InputKey(FInputKeyEventArgs(GEngine->GameViewport->Viewport,FInputDeviceId::CreateFromInternalId(0),
            K,Event,Event==IE_Pressed ? 1.f : 0.f,false,FPlatformTime::Cycles64()));
    };
    auto Tap=[&](FKey K){ Key(K,IE_Pressed); Key(K,IE_Released); };
    auto Capture=[&](const TCHAR* Name)
    {
        const FString Path=FPaths::Combine(CaptureDir,FString(Name)+TEXT(".png"));
        FScreenshotRequest::RequestScreenshot(Path,false,false);
        UE_LOG(LogTemp,Display,TEXT("BUSAN_UI frame %s"),Name);
    };
    auto Zone=[&](FName Id){ return HUD->Zones.ContainsByPredicate([&](const auto& Z){return Z.Id==Id;}); };
    auto Click=[&](float X,float Y){HUD->ClickAt(HUD->Origin+FVector2D(X,Y)*HUD->Unit);};
    switch (Step)
    {
    case 0:
        if (!Zone("play") || Now-StepTime<1) return;
        if (!P.Rig->Complete() || !HUD->Wordmark || !HUD->Atlas || !Zone("settings") || !Zone("controls") || !Zone("quit"))
        { Fail(TEXT("missing source art or title buttons")); return; }
        if (!FParse::Value(FCommandLine::Get(),TEXT("BusanCaptureDir="),CaptureDir))
            CaptureDir=FPaths::ConvertRelativePathToFull(FPaths::ProjectSavedDir()/TEXT("Presentation"));
        IFileManager::Get().MakeDirectory(*CaptureDir,true);
        Capture(TEXT("01-title")); Next(); return;
    case 1:
        Click(1150,300);
        if (P.Page!="title") { Fail(TEXT("title background intercepted a click")); return; }
        Click(355,595); Next(); return;
    case 2:
        if (P.Page!="settings" || !Zone("volume+") || !Zone("done")) { Fail(TEXT("settings hit areas")); return; }
        Capture(TEXT("02-settings")); Next(); return;
    case 3:
        Click(688,655); Tap(EKeys::Escape); Next(); return;
    case 4:
        if (P.Page!="title") { Fail(TEXT("return to title")); return; }
        Tap(EKeys::Down); Next(); return;
    case 5:
        if (HUD->Focused!="play") { Fail(TEXT("keyboard focus")); return; }
        Tap(EKeys::Enter); Next(); return;
    case 6:
        if (P.Page!="game" || Now-StepTime<1.) return;
        if (!P.City->Street || P.City->Street->Featured.Num()!=CitizenMotion::ProfileCount ||
            !P.City->Street->Featured[CitizenMotion::Gaeun].Visible ||
            !P.City->Street->Featured[CitizenMotion::Minjun].Visible ||
            P.City->Street->Featured[CitizenMotion::Visitor].Visible)
        { Fail(TEXT("missing beach citizens")); return; }
        Capture(TEXT("03-first-ready")); RestHand=P.Rig->HandLocation(1,true); Next(); return;
    case 7:
        Key(EKeys::Z,IE_Pressed); Next(); return;
    case 8:
        if (P.Rig->Extension()<.88f) return;
        if (P.Rig->LeadHand()!=1 || FVector::Dist(RestHand,P.Rig->HandLocation(1,true))<32)
        { Fail(TEXT("right-hand extension")); return; }
        Capture(TEXT("04-first-right")); Next(); return;
    case 9:
        if (P.Rig->LeadHand()!=0 || P.Rig->Extension()<.88f) return;
        Capture(TEXT("05-first-left")); Key(EKeys::Z,IE_Released); Next(); return;
    case 10:
        if (P.Rig->Extension()>0 || P.Cooldown[4]>0) return;
        Tap(EKeys::G); Next(); return;
    case 11:
        if (!P.City->Talking || !Zone("accept")) { Fail(TEXT("client dialogue")); return; }
        if (P.City->Street->Featured[CitizenMotion::Gaeun].Current!=CitizenMotion::Talk)
        { Fail(TEXT("photographer did not switch to dialogue")); return; }
        Capture(TEXT("06-dialogue")); Next(); return;
    case 12:
        Tap(EKeys::Two); Next(); return;
    case 13:
        Tap(EKeys::K); Next(); return;
    case 14:
        if (P.Page!="skills" || !Zone("forget")) { Fail(TEXT("quest journal")); return; }
        Capture(TEXT("07-journal")); Next(); return;
    case 15:
        Tap(EKeys::K); Next(); return;
    case 16:
        Tap(EKeys::M); Next(); return;
    case 17:
        if (P.Page!="map" || !Zone("map_point")) { Fail(TEXT("map")); return; }
        Capture(TEXT("08-map")); Next(); return;
    case 18:
        Tap(EKeys::M); Next(); return;
    case 19:
        Tap(EKeys::V); Next(); return;
    case 20:
        if (!P.City->Progress->ThirdPerson || P.Page!="game") { Fail(TEXT("perspective switch")); return; }
        Capture(TEXT("09-third-ready")); RestHand=P.Rig->HandLocation(1,false); Next(); return;
    case 21:
        Tap(EKeys::LeftMouseButton); Next(); return;
    case 22:
        if (P.Rig->Extension()<.85f) return;
        if (FVector::Dist(RestHand,P.Rig->HandLocation(1,false))<32) { Fail(TEXT("third-person joint travel")); return; }
        Capture(TEXT("10-third-jab")); Next(); return;
    case 23:
        Tap(EKeys::P); Next(); return;
    case 24:
        if (P.Page!="pause" || !Zone("resume")) { Fail(TEXT("pause menu")); return; }
        Capture(TEXT("11-pause")); Next(); return;
    case 25:
        Tap(EKeys::P); Next(); return;
    case 26:
        if (P.Page!="game" || !CheckGameplay(P)) { Fail(TEXT("quest unlock flow")); return; }
        Tap(EKeys::V); Tap(EKeys::Two); Next(); return;
    case 27:
        if (P.Power!=1 || P.City->Progress->ThirdPerson) { Fail(TEXT("unlocked beam selection")); return; }
        Tap(EKeys::Z); Next(); return;
    case 28:
        if (P.Cooldown[1]<=0) { Fail(TEXT("beam input")); return; }
        Capture(TEXT("12-beam")); Next(); return;
    case 29:
        Tap(EKeys::One); Next(); return;
    case 30:
        Tap(EKeys::Z); Next(); return;
    case 31:
        if (P.Power!=0 || P.Cooldown[0]<=0) { Fail(TEXT("shell input")); return; }
        Tap(EKeys::Three); Next(); return;
    case 32:
        Tap(EKeys::Z); Next(); return;
    case 33:
        if (P.Power!=2 || P.Cooldown[2]<=0 || P.Shots.IsEmpty()) { Fail(TEXT("meteor flight")); return; }
        FirstHP=P.Health; Tap(EKeys::E); Next(); return;
    case 34:
        if (P.Cooldown[3]<=0 || P.Health!=FirstHP-5) { Fail(TEXT("wave input and independent cooldowns")); return; }
        Capture(TEXT("13-wave")); Next(); return;
    case 35: case 38:
    {
        if (FScreenshotRequest::IsScreenshotRequested()) return;
        if (Step==35)
        {
            // Clear the preceding combat test before greeting either jogger.
            P.OpenPage("reset"); P.Restore();
            while (P.City->Progress->Hour!=0) P.City->ChangeHour();
        }
        else Tap(EKeys::Escape);
        const auto Profile=Step==35 ? CitizenMotion::Minjun : CitizenMotion::Visitor;
        const auto* W=P.City->Street->Walkers.FindByPredicate([Profile](const auto& Person){
            return Person.Appearance==Profile;
        });
        if (!W) { Fail(TEXT("jogger has no route")); return; }
        const FVector Spot=W->LastPosition+FVector(-188,-94,100);
        P.GetCharacterMovement()->StopMovementImmediately();
        P.GetCharacterMovement()->SetMovementMode(MOVE_Walking);
        P.SetActorLocation(Spot,false,nullptr,ETeleportType::TeleportPhysics);
        P.LastPos=Spot;
        PC.SetControlRotation(FRotator(-8,26.565,0));
        Next(); return;
    }
    case 36: case 39:
        if (Now-StepTime<.55) return;
        if (P.City->Street->Featured[CitizenMotion::Visitor].Visible!=(Step==39) ||
            P.City->Street->Featured[CitizenMotion::Minjun].Visible!=(Step==36) ||
            P.City->Street->Featured[CitizenMotion::Gaeun].Visible!=(Step==36))
        { Fail(TEXT("visitor detail handoff")); return; }
        Tap(EKeys::G); Next(); return;
    case 37: case 40:
    {
        if (Now-StepTime<.45) return;
        const auto Profile=Step==37 ? CitizenMotion::Minjun : CitizenMotion::Visitor;
        if (!P.City->Talking || !P.City->Street->Walkers.IsValidIndex(P.City->Partner) ||
            P.City->Street->Walkers[P.City->Partner].Appearance!=Profile ||
            P.City->Street->Featured[Profile].Current!=CitizenMotion::Talk)
        { Fail(TEXT("jogger did not switch to dialogue")); return; }
        Capture(Step==37 ? TEXT("14-minjun") : TEXT("15-visitor")); Next(); return;
    }
    case 41:
        if (FScreenshotRequest::IsScreenshotRequested()) return;
        P.OpenPage("reset"); P.Restore();
        P.SetActorLocation(P.City->Sites[1]+FVector(-485,-242,98),false,nullptr,ETeleportType::TeleportPhysics);
        P.LastPos=P.GetActorLocation();
        PC.SetControlRotation(FRotator(-6,29,0));
        Next(); return;
    case 42: case 43: case 44:
    {
        auto& Street=*P.City->Street;
        const auto& A=Street.Featured[CitizenMotion::Gaeun];
        const auto& B=Street.Featured[CitizenMotion::Minjun];
        if (Step==42)
        {
            if (B.Elapsed<2.55) return;
            if (!A.Visible || !B.Visible || !A.Phone->IsVisible() || A.Flask->IsVisible() ||
                B.Current!=CitizenMotion::Drink || !B.Flask->IsVisible() || B.Phone->IsVisible())
            { Fail(TEXT("phone and flask before evacuation")); return; }
            Capture(TEXT("16-water-break")); Next(); return;
        }
        if (Step==43)
        {
            if (FScreenshotRequest::IsScreenshotRequested()) return;
            Street.Disturb(P.GetActorLocation(),0,0);
            Next(); return;
        }
        if (B.Elapsed<.68) return;
        if (A.Current!=CitizenMotion::ShieldRun || B.Current!=CitizenMotion::ShieldRun ||
            A.Elapsed<.3 || A.Phone->IsVisible() || A.Flask->IsVisible() ||
            B.Phone->IsVisible() || B.Flask->IsVisible())
        { Fail(TEXT("two citizens protecting their heads")); return; }
        Capture(TEXT("17-shield-run")); Next(); return;
    }
    case 45:
        if (P.City->Street->Featured[CitizenMotion::Minjun].Current!=CitizenMotion::Flee ||
            P.City->Street->Featured[CitizenMotion::Gaeun].Current!=CitizenMotion::TakeCover) return;
        UE_LOG(LogTemp,Display,TEXT("BUSAN_UI flask and phone interrupted, simultaneous shield run, sprint and cover"));
        Next(); return;
    case 46:
        if (P.City->Street->Featured[CitizenMotion::Gaeun].Current!=CitizenMotion::Walk ||
            P.City->Street->Featured[CitizenMotion::Minjun].Current!=CitizenMotion::Run) return;
        UE_LOG(LogTemp,Display,TEXT("BUSAN_UI walkers resumed their routes"));
        Next(); return;
    default:
        if (FScreenshotRequest::IsScreenshotRequested()) return;
        UE_LOG(LogTemp,Display,TEXT("BUSAN_UI done GPU=%s viewport=%dx%d"),*GRHIAdapterName,
            GEngine->GameViewport->Viewport->GetSizeXY().X,GEngine->GameViewport->Viewport->GetSizeXY().Y);
        SetActorTickEnabled(false); FPlatformMisc::RequestExitWithStatus(false,0);
    }
}

void ABusanBenchmark::Tick(float Dt)
{
    Super::Tick(Dt);
    const double Now=FPlatformTime::Seconds();
    if (BootTime==0) BootTime=Now;
    auto* Controller=GetWorld()->GetFirstPlayerController();
    auto* P=Controller ? Cast<ABusanPlayer>(Controller->GetPawn()) : nullptr;
    if (Started==0 && Now-BootTime>60)
    {
        UE_LOG(LogTemp,Error,TEXT("Busan validation timed out waiting for the player or viewport"));
        FPlatformMisc::RequestExitWithStatus(false,1);
        return;
    }
    if (!P || !P->City || !P->City->Progress) return;
    if (FParse::Param(FCommandLine::Get(),TEXT("BusanPlayCheck")))
    {
        if (P->Started) CheckPlay(*P);
        return;
    }
    if (FParse::Param(FCommandLine::Get(),TEXT("BusanPhysicsCheck")))
    {
        if (P->Started) CheckPhysics(*P,Dt);
        return;
    }
    if (FParse::Param(FCommandLine::Get(),TEXT("BusanPresentationCheck")))
    {
        CheckPresentation(*P,*Controller);
        return;
    }
    if (FParse::Param(FCommandLine::Get(),TEXT("BusanCheck")))
    {
        SetActorTickEnabled(false);
        const bool Passed=CheckGameplay(*P);
        if (Passed)
        {
            UE_LOG(LogTemp,Display,TEXT("BUSAN_CHECK done"));
        }
        else
        {
            UE_LOG(LogTemp,Error,TEXT("BUSAN_CHECK failed at city startup or quest progression"));
        }
        FPlatformMisc::RequestExitWithStatus(false,Passed ? 0 : 1);
        return;
    }
    if (!GEngine || !GEngine->GameViewport) return;
    if (Started==0)
    {
        if (!P->City->ReadyForPlay)
        {
            UE_LOG(LogTemp,Error,TEXT("Busan benchmark requires all city tiles, materials and objectives"));
            FPlatformMisc::RequestExitWithStatus(false,1);
            return;
        }
        FVector2D Screen;
        GEngine->GameViewport->GetViewportSize(Screen);
        if (Screen.X<1 || Screen.Y<1) return;
        if (!GDynamicRHI || FString(GDynamicRHI->GetName())==TEXT("Null"))
        {
            UE_LOG(LogTemp,Error,TEXT("Busan benchmark requires a GPU viewport"));
            FPlatformMisc::RequestExitWithStatus(false,1);
            return;
        }
        IConsoleManager::Get().FindConsoleVariable(TEXT("t.MaxFPS"))->Set(0,ECVF_SetByCode);
        IConsoleManager::Get().FindConsoleVariable(TEXT("r.VSync"))->Set(0,ECVF_SetByCode);
        auto* Percentage=IConsoleManager::Get().FindConsoleVariable(TEXT("r.ScreenPercentage"));
        UE_LOG(LogTemp,Display,TEXT("BUSAN_BENCH render %s GPU=%s output=%.0fx%.0f internal=%.1f%%"),
            GDynamicRHI->GetName(),*GRHIAdapterName,Screen.X,Screen.Y,Percentage ? Percentage->GetFloat() : 0);
        P->GetCharacterMovement()->DisableMovement();
        Started=LastFrame=Now;
    }
    const double Elapsed=Now-Started;
    const double Duration=14;
    const double Alpha=FMath::Clamp(Elapsed/Duration,0.,1.);
    FVector Point;
    FRotator View;
    if (Pass<2)
    {
        Point=BusanMap::FromMap(-1680-65*Alpha,0,419+85*Alpha);
        Point.Z=P->City->Ground(Point)+100;
        View=FRotator(-3,42+100*Alpha,0);
    }
    else
    {
        Point=BusanMap::FromMap(-1680+1420*Alpha,85+80*Alpha,419+250*Alpha);
        View=FRotator(-10,-14+100*Alpha,0);
    }
    P->SetActorLocation(Point,false,nullptr,ETeleportType::TeleportPhysics);
    Controller->SetControlRotation(View);
    // Warm each route once before timing it. Exclude teleport and capture setup.
    if ((Pass==1 || Pass==3) && Elapsed>.5) Frames.Add((Now-LastFrame)*1000.);
    LastFrame=Now;
    if (Elapsed<Duration) return;
    if (!Frames.IsEmpty())
    {
        Frames.Sort();
        double Total=0;
        for (double Ms : Frames) Total+=Ms;
        const int32 P95=FMath::CeilToInt(Frames.Num()*.95)-1;
        const int32 P99=FMath::CeilToInt(Frames.Num()*.99)-1;
        UE_LOG(LogTemp,Display,TEXT("BUSAN_BENCH %s frames=%d average=%.1f fps p95=%.2f ms p99=%.2f ms"),
            Pass==1 ? TEXT("beach") : TEXT("flight"),Frames.Num(),Frames.Num()*1000./Total,Frames[P95],Frames[P99]);
        Frames.Reset();
    }
    ++Pass;
    Started=Now;
    if (Pass==4)
    {
        UE_LOG(LogTemp,Display,TEXT("BUSAN_BENCH done"));
        FPlatformMisc::RequestExit(false);
    }
}
