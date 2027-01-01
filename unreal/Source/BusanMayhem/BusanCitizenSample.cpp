#include "BusanCitizenSample.h"
#include "BusanCity.h"
#include "Camera/CameraComponent.h"
#include "Components/DirectionalLightComponent.h"
#include "Components/SkyLightComponent.h"
#include "Components/InputComponent.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/SceneCaptureComponent2D.h"
#include "Engine/Engine.h"
#include "Engine/GameViewportClient.h"
#include "Engine/StaticMesh.h"
#include "Engine/TextureCube.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerController.h"
#include "GroomAsset.h"
#include "GroomComponent.h"
#include "HAL/FileManager.h"
#include "HAL/IConsoleManager.h"
#include "Misc/CommandLine.h"
#include "Misc/Paths.h"
#include "RHI.h"
#if WITH_EDITOR
#include "ShaderCompiler.h"
#endif
#include "UnrealClient.h"

namespace
{
    constexpr double SubjectYaw = 183;
    constexpr double CoatReviewAngle = -29;
    constexpr double FrontReviewAngle = 18.57;
    enum { CoastDaylight, OppositeSun, SkyOnly, BaseColor };
    struct FFraming
    {
        FVector Target;
        double Distance;
        double Elevation;
        float FOV;
        float Aperture;
    };
    // Distances are in centimetres. These cameras also frame the original resident.
    const FFraming Frames[] = {
        {{0,0,85}, 648, 11, 29, 7.1f}, {{2,0,144}, 217, 3, 29, 3.8f},
        {{16,0,104}, 123, 4, 29, 6.3f}, {{9,21,138}, 149, 3, 28, 5.6f},
        {{1,0,119}, 354, 7, 32, 4.5f}, {{-4,0,142}, 203, 3, 28, 6.3f},
        {{11.8,23.6,136.2}, 79, 3, 26, 8.f},
        {{10,0,125}, 314, 9, 31, 7.1f}, {{5,0,79}, 749, 15, 29, 7.1f},
        {{44,0,138}, 99, 15, 26, 10.f}
    };
    struct FShot { const TCHAR* Name; int Framing; double Angle; bool Old; int Hour; int Light=CoastDaylight; };
    const FShot Stills[] = {
        {TEXT("01-original-full"),0,21,true,0}, {TEXT("02-photographer-full"),0,21,false,0},
        {TEXT("03-original-portrait"),1,21,true,0}, {TEXT("04-photographer-portrait"),1,21,false,0},
        {TEXT("05-camera"),2,-8,false,0}, {TEXT("06-hand"),3,4,false,0},
        {TEXT("07-coast-sunset"),4,17,false,1}, {TEXT("08-side"),4,-62,false,0},
        {TEXT("09-hair-back"),5,173,false,0}, {TEXT("10-hair-temple"),1,-53,false,0},
        {TEXT("11-hair-back-sunset"),5,173,false,1}, {TEXT("12-hair-quarter"),5,-128,false,0},
        {TEXT("13-coat-review"),1,CoatReviewAngle,false,0}, {TEXT("14-coat-review-evening"),1,CoatReviewAngle,false,1},
        {TEXT("15-hand-side"),3,-39,false,0},
        {TEXT("16-front-day"),1,FrontReviewAngle,false,0}, {TEXT("17-front-opposite"),1,FrontReviewAngle,false,0,OppositeSun},
        {TEXT("18-front-sky"),1,FrontReviewAngle,false,0,SkyOnly}, {TEXT("19-front-pigment"),1,FrontReviewAngle,false,0,BaseColor},
        {TEXT("20-grip-day"),6,FrontReviewAngle,false,0}, {TEXT("21-grip-opposite"),6,FrontReviewAngle,false,0,OppositeSun},
        {TEXT("22-grip-side"),6,-34,false,0}, {TEXT("23-grip-sky"),6,FrontReviewAngle,false,0,SkyOnly}
    };
}

ABusanCitizenSampleMode::ABusanCitizenSampleMode()
{
    DefaultPawnClass = ABusanCitizenSample::StaticClass();
    HUDClass = ABusanHUD::StaticClass();
}

ABusanCitizenSample::ABusanCitizenSample()
{
    PrimaryActorTick.bCanEverTick = true;
    RootComponent = CreateDefaultSubobject<USceneComponent>(TEXT("Study"));
    Photographer = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("Photographer"));
    Photographer->SetupAttachment(RootComponent);
    Performer = CreateDefaultSubobject<USkeletalMeshComponent>(TEXT("Citizen"));
    Performer->SetupAttachment(RootComponent);
    Performer->SetRelativeRotation(FRotator(0, SubjectYaw, 0));
    Performer->SetCollisionEnabled(ECollisionEnabled::NoCollision);
    Performer->SetVisibility(false);
    Performer->AddTickPrerequisiteActor(this);
    Phone = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("Phone"));
    Phone->SetupAttachment(RootComponent);
    Phone->SetCollisionEnabled(ECollisionEnabled::NoCollision);
    Phone->SetVisibility(false);
    PhoneLens = CreateDefaultSubobject<USceneCaptureComponent2D>(TEXT("PhoneLens"));
    PhoneLens->SetupAttachment(Phone);
    PhoneLens->SetRelativeLocation(FVector(1,0,0));
    PhoneLens->bCaptureEveryFrame = false;
    PhoneLens->bCaptureOnMovement = false;
    PhoneLens->bAlwaysPersistRenderingState = true;
    PhoneLens->FOVAngle = 69;
    Hair = CreateDefaultSubobject<UGroomComponent>(TEXT("CombedHair"));
    Hair->SetupAttachment(Photographer);
    Hair->SetCollisionEnabled(ECollisionEnabled::NoCollision);
    Hair->SetCanEverAffectNavigation(false);
    Original = CreateDefaultSubobject<UInstancedStaticMeshComponent>(TEXT("OriginalResident"));
    Original->SetupAttachment(RootComponent);
    for (UMeshComponent* Mesh : {static_cast<UMeshComponent*>(Photographer), static_cast<UMeshComponent*>(Original)})
    {
        Mesh->SetCollisionEnabled(ECollisionEnabled::NoCollision);
        Mesh->SetCanEverAffectNavigation(false);
        Mesh->SetRelativeRotation(FRotator(0, SubjectYaw, 0));
    }
    Camera = CreateDefaultSubobject<UCameraComponent>(TEXT("ReviewCamera"));
    Camera->SetupAttachment(RootComponent);
    Camera->bConstrainAspectRatio = false;
    Camera->PostProcessSettings.bOverride_DepthOfFieldFocalDistance = true;
    Camera->PostProcessSettings.bOverride_DepthOfFieldFstop = true;
    Camera->PostProcessSettings.bOverride_DepthOfFieldSensorWidth = true;
    Camera->PostProcessSettings.DepthOfFieldSensorWidth = 36;
}

void ABusanCitizenSample::BeginPlay()
{
    Super::BeginPlay();
    FParse::Value(FCommandLine::Get(), TEXT("CitizenCaptureDir="), CaptureDir);
    FParse::Value(FCommandLine::Get(), TEXT("CitizenSkyScale="), TestSkyScale);
    if (FParse::Param(FCommandLine::Get(),TEXT("CitizenLightStudy")) && !CaptureDir.IsEmpty()) FirstShot=Shot=15;
    if (!CaptureDir.IsEmpty()) IFileManager::Get().MakeDirectory(*CaptureDir, true);
    if (FParse::Param(FCommandLine::Get(),TEXT("CitizenPair")))
    {
        Pair.SetNum(CitizenMotion::ProfileCount);
        FString Requested;
        FParse::Value(FCommandLine::Get(),TEXT("CitizenFocus="),Requested);
        for (int32 I=0; I<Pair.Num(); ++I)
        {
            if (!Pair[I].Load(*this,static_cast<CitizenMotion::EProfile>(I)))
            {
                UE_LOG(LogTemp,Error,TEXT("CITIZEN_PAIR missing %s"),CitizenMotion::Profiles[I].Mesh);
                FPlatformMisc::RequestExitWithStatus(false,1);
                return;
            }
            if (Requested.Equals(CitizenMotion::Profiles[I].Mesh,ESearchCase::IgnoreCase)) Focus=I+1;
        }
        for (TActorIterator<ABusanCity> It(GetWorld()); It; ++It) { City = *It; break; }
        return;
    }
    Photographer->SetStaticMesh(LoadObject<UStaticMesh>(nullptr, TEXT("/Game/CitizenSample/SM_ShorePhotographer/StaticMeshes/SM_ShorePhotographer.SM_ShorePhotographer")));
    if (auto* Groom=LoadObject<UGroomAsset>(nullptr, TEXT("/Game/CitizenSample/GA_PhotographerHair.GA_PhotographerHair")))
    {
        Hair->SetGroomAsset(Groom);
        UE_LOG(LogTemp, Display, TEXT("CITIZEN_SAMPLE groom groups=%d strands=%d"),
            Groom->GetNumHairGroups(), Groom->GetHairGroupsInfo().IsEmpty() ? 0 : Groom->GetHairGroupsInfo()[0].NumCurves);
    }
    Original->SetStaticMesh(LoadObject<UStaticMesh>(nullptr, TEXT("/Game/Busan/City/Walker1.Walker1")));
    Original->SetNumCustomDataFloats(5);
    Original->AddInstance(FTransform(FQuat::Identity, FVector::ZeroVector, FVector(.955)));
    const float OriginalPose[] = {0,0,0,3,0};
    Original->SetCustomData(0, MakeArrayView(OriginalPose));
    Original->SetVisibility(false);
    for (TActorIterator<ABusanCity> It(GetWorld()); It; ++It) { City = *It; break; }
}

void ABusanCitizenSample::SetupPlayerInputComponent(UInputComponent* Input)
{
    Super::SetupPlayerInputComponent(Input);
    const FKey Keys[] = {EKeys::One,EKeys::Two,EKeys::Three,EKeys::Four,
                         EKeys::Five,EKeys::Six,EKeys::Seven,EKeys::Eight,EKeys::Nine};
    for (int Index=0; Index<UE_ARRAY_COUNT(Keys); ++Index)
    {
        FInputKeyBinding Binding(FInputChord(Keys[Index]), IE_Pressed);
        Binding.KeyDelegate.GetDelegateForManualSet().BindLambda([this,Index]{ SelectNumber(Index); });
        Input->KeyBindings.Add(MoveTemp(Binding));
    }
    Input->BindKey(EKeys::M, IE_Pressed, this, &ABusanCitizenSample::ToggleMotions);
    Input->BindKey(EKeys::L, IE_Pressed, this, &ABusanCitizenSample::CycleLight);
    Input->BindKey(EKeys::Tab, IE_Pressed, this, &ABusanCitizenSample::ToggleReference);
    Input->BindKey(EKeys::T, IE_Pressed, this, &ABusanCitizenSample::NextHour);
    Input->BindKey(EKeys::MouseScrollUp, IE_Pressed, this, &ABusanCitizenSample::ZoomIn);
    Input->BindKey(EKeys::MouseScrollDown, IE_Pressed, this, &ABusanCitizenSample::ZoomOut);
}

void ABusanCitizenSample::SelectNumber(int Index)
{
    if (!Ready || !CaptureDir.IsEmpty()) return;
    if (Action != INDEX_NONE)
    {
        if (Index < MotionCount())
        {
            CycleActions=false;
            PlayMotion(Index);
        }
        return;
    }
    if (Index>=8) return;
    if (Index<4) SelectFrame(Index);
    else if (Index==4) { Orbit=173; SelectFrame(5); }
    else if (Index==5) { Orbit=CoatReviewAngle; SelectFrame(1); }
    else { Orbit=FrontReviewAngle; SelectFrame(Index==6 ? 1 : 6); }
}

void ABusanCitizenSample::SelectFrame(int NewFrame) { Frame = NewFrame; Zoom = 1; UpdateView(); }
void ABusanCitizenSample::RememberDaylight()
{
    TimeOfDayDirection=Sun->GetComponentRotation();
    TimeOfDaySun=Sun->Intensity;
    TimeOfDaySky=Sky->Intensity;
}

void ABusanCitizenSample::SetStudyLight(int32 NewMode)
{
    const bool BufferChanged = (NewMode==BaseColor)!=(LightMode==BaseColor);
    LightMode=NewMode;
    FRotator Direction=TimeOfDayDirection;
    if (NewMode==OppositeSun)
    {
        const double ViewYaw=SubjectYaw+FrontReviewAngle;
        const double LightSide=FMath::FindDeltaAngleDegrees(ViewYaw,Direction.Yaw+180.);
        Direction.Yaw=ViewYaw+180.-FMath::Sign(LightSide)*46.;
    }
    Sun->SetWorldRotation(Direction);
    Sun->SetIntensity(NewMode==SkyOnly ? 0.f : TimeOfDaySun);
    const int32 Hour=City->Progress->Hour;
    UTextureCube* Probe=Hour==0 ? DayProbe.Get() : Hour==1 ? DuskProbe.Get() : nullptr;
    const auto Source=Probe ? SLS_SpecifiedCubemap : SLS_CapturedScene;
    if (Sky->SourceType!=Source || Sky->Cubemap!=Probe)
    {
        Sky->SourceType=Source;
        Sky->SetCubemap(Probe);
        Sky->MarkRenderStateDirty();
        Sky->RecaptureSky();
    }
    // Both diagnostic sun directions use the same coastal diffuse environment
    // and fixed camera exposure. The observer never carries a fill light.
    const float SkyLuminance=Hour==0 ? 1150.f : 270.f;
    Sky->SetIntensity(Probe ? SkyLuminance*(TestSkyScale>=0.f ? TestSkyScale : 1.f) : TimeOfDaySky);
    if (BufferChanged)
    {
        if (auto* Buffer=IConsoleManager::Get().FindConsoleVariable(TEXT("r.BufferVisualizationTarget")))
            Buffer->Set(NewMode==BaseColor ? TEXT("BaseColor") : TEXT("None"),ECVF_SetByCode);
        GEngine->GameViewport->SetViewMode(NewMode==BaseColor ? VMI_VisualizeBuffer : VMI_Lit);
    }
}

void ABusanCitizenSample::NextHour()
{
    if (!Ready) return;
    City->ChangeHour();
    RememberDaylight();
    SetStudyLight(CoastDaylight);
}

void ABusanCitizenSample::CycleLight() { if (Ready) SetStudyLight((LightMode+1)%3); }
void ABusanCitizenSample::ZoomIn() { Zoom = FMath::Max(.55, Zoom / 1.1); UpdateView(); }
void ABusanCitizenSample::ZoomOut() { Zoom = FMath::Min(1.6, Zoom * 1.1); UpdateView(); }
void ABusanCitizenSample::ToggleReference()
{
    if (!Pair.IsEmpty()) return;
    if (Action!=INDEX_NONE) ToggleMotions();
    Reference = !Reference;
    Original->SetVisibility(Reference);
    Photographer->SetVisibility(!Reference);
    Hair->SetVisibility(!Reference);
}

void ABusanCitizenSample::UpdateView()
{
    const FFraming& F = Frames[Frame];
    const bool Duo=!Pair.IsEmpty();
    const double Lift=!Focus ? 6.5 : Focus==CitizenMotion::Gaeun+1 ? 0. : 13.;
    const FVector Target = GetActorLocation() + FRotator(0,SubjectYaw,0).RotateVector(F.Target)+
        FVector(0,0,Duo?Lift:0.);
    const double Distance = F.Distance * Zoom*(Duo && !Focus ? (Frame==7?1.32:1.10) : 1.);
    const FVector Offset = FRotator(0,SubjectYaw+Orbit,0).Vector() * Distance + FVector(0,0,F.Elevation);
    Camera->SetWorldLocationAndRotation(Target+Offset, (-Offset).Rotation());
    Camera->SetFieldOfView(F.FOV);
    Camera->PostProcessSettings.DepthOfFieldFstop = F.Aperture;
    Camera->PostProcessSettings.DepthOfFieldFocalDistance = Offset.Size();
}

void ABusanCitizenSample::Capture()
{
    const int OrbitFrames = FirstShot>0 || FParse::Param(FCommandLine::Get(), TEXT("CitizenStillsOnly")) ? 0 : 120;
    constexpr int Count = UE_ARRAY_COUNT(Stills);
    if (FScreenshotRequest::IsScreenshotRequested()) return;
#if WITH_EDITOR
    // A first run can still be compiling the game permutations when the mesh appears.
    if (GShaderCompilingManager && GShaderCompilingManager->IsCompiling()) { Settled=0; return; }
#endif
    if (Shot == Count + OrbitFrames)
    {
        UE_LOG(LogTemp, Display, TEXT("CITIZEN_SAMPLE capture complete: %d stills, %d orbit frames"), Count-FirstShot, OrbitFrames);
        FPlatformMisc::RequestExit(false);
        return;
    }
    const bool IsStill = Shot < Count;
    if (Settled == 0)
    {
        const int Hour = IsStill ? Stills[Shot].Hour : 0;
        while (City->Progress->Hour != Hour) NextHour();
        SetStudyLight(IsStill ? Stills[Shot].Light : CoastDaylight);
        Orbit = IsStill ? Stills[Shot].Angle : 21. + 360.*(Shot-Count)/OrbitFrames;
        SelectFrame(IsStill ? Stills[Shot].Framing : 0);
        if (Reference != (IsStill && Stills[Shot].Old)) ToggleReference();
    }
    if (++Settled < (Shot==0 || (IsStill && Shot>=15) ? 120 : IsStill ? 48 : 9)) return;
    const FString Name = IsStill ? FString(Stills[Shot].Name) : FString::Printf(TEXT("orbit-%03d"),Shot-Count);
    FScreenshotRequest::RequestScreenshot(FPaths::Combine(CaptureDir,Name+TEXT(".png")),false,false);
    if (IsStill) UE_LOG(LogTemp, Display, TEXT("CITIZEN_SAMPLE %s camera=%s sun_yaw=%.2f sun=%.2f sky=%.2f view=%d"),
        *Name,*Camera->GetComponentLocation().ToCompactString(),Sun->GetComponentRotation().Yaw,Sun->Intensity,Sky->Intensity,GEngine->GameViewport->ViewModeIndex);
    ++Shot;
    Settled = 0;
}

void ABusanCitizenSample::Tick(float Dt)
{
    Super::Tick(Dt);
    if (!City || !City->ReadyForPlay) return;
    if (!Ready)
    {
        if ((Pair.IsEmpty() && (!Photographer->GetStaticMesh() || !Original->GetStaticMesh())) || !GEngine->GameViewport)
        {
            UE_LOG(LogTemp, Error, TEXT("CITIZEN_SAMPLE missing mesh or viewport"));
            SetActorTickEnabled(false);
            if (!CaptureDir.IsEmpty()) FPlatformMisc::RequestExitWithStatus(false,1);
            return;
        }
        FVector At = BusanMap::FromMap(-1679,0,418);
        At.Z = City->Ground(At)+.35;
        StartLocation=At;
        SetActorLocationAndRotation(At,FRotator::ZeroRotator);
        Sun=City->FindComponentByClass<UDirectionalLightComponent>();
        Sky=City->FindComponentByClass<USkyLightComponent>();
        const FString Folder=Pair.IsEmpty()?TEXT("/Game/CitizenSample/"):TEXT("/Game/Citizens/");
        DayProbe=LoadObject<UTextureCube>(nullptr,*(Folder+TEXT("TC_ShoreDay.TC_ShoreDay")));
        DuskProbe=LoadObject<UTextureCube>(nullptr,*(Folder+TEXT("TC_ShoreDusk.TC_ShoreDusk")));
        if (!Sun || !Sky)
        {
            UE_LOG(LogTemp,Error,TEXT("CITIZEN_SAMPLE missing coastal lighting"));
            SetActorTickEnabled(false);
            if (!CaptureDir.IsEmpty()) FPlatformMisc::RequestExitWithStatus(false,1);
            return;
        }
        RememberDaylight();
        SetStudyLight(CoastDaylight);
        if (Pair.IsEmpty()) Photographer->PrestreamTextures(180,true);
        Orbit=21;
        if (FParse::Param(FCommandLine::Get(),TEXT("CitizenFront"))) { Orbit=FrontReviewAngle; Frame=1; }
        UpdateView();
        const FIntPoint Size=GEngine->GameViewport->Viewport->GetSizeXY();
        if (Pair.IsEmpty()) UE_LOG(LogTemp,Display,TEXT("CITIZEN_SAMPLE ready gpu=%s viewport=%dx%d lods=%d bounds=%s"),
            *GRHIAdapterName,Size.X,Size.Y,Photographer->GetStaticMesh()->GetNumLODs(),
            *Photographer->GetStaticMesh()->GetBoundingBox().GetSize().ToCompactString());
        Ready=true;
        if (!Pair.IsEmpty() || FParse::Param(FCommandLine::Get(),TEXT("CitizenMotion")))
        {
            FParse::Value(FCommandLine::Get(),TEXT("CitizenMotionFPS="),CaptureFPS);
            CaptureFPS=FMath::Clamp(CaptureFPS,0,60);
            if (Pair.IsEmpty()) ToggleMotions();
            else
            {
                CycleActions=true;
                PlayMotion(FParse::Param(FCommandLine::Get(),TEXT("CitizenActivities")) ?
                    CitizenMotion::Drink : CitizenMotion::Walk);
            }
            if (Action==INDEX_NONE) { FPlatformMisc::RequestExitWithStatus(false,1); return; }
        }
    }
    if (!CaptureDir.IsEmpty())
    {
        if (Action!=INDEX_NONE) CaptureMotion();
        else Capture();
        return;
    }
    if (Action!=INDEX_NONE) AdvanceMotion(Dt);
    if (const auto* PC=Cast<APlayerController>(GetController()))
    {
        const int Direction=int(PC->IsInputKeyDown(EKeys::Right))-int(PC->IsInputKeyDown(EKeys::Left));
        if (Direction)
        {
            Orbit=FMath::Fmod(Orbit+Direction*65.*Dt,360.);
            UpdateView();
            if (!Pair.IsEmpty()) SampleMotion(MotionTime);
        }
        if (PC->WasInputKeyJustPressed(EKeys::Escape)) FPlatformMisc::RequestExit(false);
    }
}
