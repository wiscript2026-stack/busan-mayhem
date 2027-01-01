#include "BusanCitizenSample.h"
#include "BusanCity.h"
#include "Animation/AnimSequence.h"
#include "Components/PostProcessComponent.h"
#include "Components/SceneCaptureComponent2D.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/SkeletalMesh.h"
#include "Engine/StaticMesh.h"
#include "Engine/TextureRenderTarget2D.h"
#include "GameFramework/PlayerController.h"
#include "GroomComponent.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Misc/Paths.h"
#include "UnrealClient.h"
#if WITH_EDITOR
#include "ShaderCompiler.h"
#endif

using namespace CitizenMotion;

bool ABusanCitizenSample::LoadMotions()
{
    if (Sequences.Num()==StudyCount) return true;
    auto* Rig = LoadObject<USkeletalMesh>(nullptr,
        TEXT("/Game/CitizenSample/Motion/SK_Photographer/SkeletalMeshes/SK_Photographer.SK_Photographer"));
    auto* Device = LoadObject<UStaticMesh>(nullptr,
        TEXT("/Game/CitizenSample/Motion/SM_Phone/StaticMeshes/SM_Phone.SM_Phone"));
    if (!Rig || !Device || Rig->GetRefSkeleton().FindBoneIndex(TEXT("phone"))==INDEX_NONE)
    {
        UE_LOG(LogTemp,Error,TEXT("CITIZEN_MOTION missing rig or phone"));
        return false;
    }
    Sequences.Reset();
    for (int32 I=0; I<StudyCount; ++I)
    {
        const FClip& Clip=Clips[I];
        const FString Path=FString::Printf(TEXT("/Game/CitizenSample/Motion/A_Citizen_%s.A_Citizen_%s"),Clip.Asset,Clip.Asset);
        auto* Sequence=LoadObject<UAnimSequence>(nullptr,*Path);
        if (!Sequence || Sequence->GetSkeleton()!=Rig->GetSkeleton() || Sequence->GetPlayLength()<=0)
        {
            UE_LOG(LogTemp,Error,TEXT("CITIZEN_MOTION invalid clip %s"),Clip.Asset);
            return false;
        }
        Sequences.Add(Sequence);
    }
    Performer->SetSkeletalMesh(Rig);
    Phone->AttachToComponent(Performer,FAttachmentTransformRules::SnapToTargetNotIncludingScale,TEXT("phone"));
    Performer->SetAnimationMode(EAnimationMode::AnimationSingleNode);
    Performer->SetBoundsScale(1.5f);
    Phone->SetStaticMesh(Device);
    DisplayMaterial=Phone->CreateDynamicMaterialInstance(Phone->GetMaterialIndex(TEXT("Display")));
    if (!DisplayMaterial)
    {
        UE_LOG(LogTemp,Error,TEXT("CITIZEN_MOTION missing phone display"));
        Sequences.Reset();
        return false;
    }
    auto* Screen=NewObject<UTextureRenderTarget2D>(this);
    Screen->ClearColor=FLinearColor::Black;
    Screen->InitCustomFormat(480,224,PF_B8G8R8A8,false);
    PhoneLens->TextureTarget=Screen;
    PhoneLens->CaptureSource=ESceneCaptureSource::SCS_FinalColorLDR;
    PhoneLens->HideActorComponents(this);
    DisplayMaterial->SetTextureParameterValue(TEXT("LiveView"),Screen);
    return true;
}

void ABusanCitizenSample::ToggleMotions()
{
    if (!Ready) return;
    if (!Pair.IsEmpty())
    {
        Focus=(Focus+1)%(Pair.Num()+1);
        if (Frame==1 && !Focus) SelectFrame(7);
        UpdateView();
        SampleMotion(MotionTime);
        return;
    }
    if (Action==INDEX_NONE)
    {
        if (!LoadMotions()) return;
        if (Reference) ToggleReference();
        Photographer->SetVisibility(false);
        Performer->SetVisibility(true);
        Hair->AttachToComponent(Performer,FAttachmentTransformRules::KeepRelativeTransform,TEXT("head"));
        // Groom positions were authored in mesh space. Move their pivot to the head socket.
        const FMatrix BindHead=Performer->GetSkeletalMeshAsset()->GetComposedRefPoseMatrix(TEXT("head"));
        Hair->SetRelativeTransform(FTransform(BindHead).Inverse());
        CycleActions=true;
        PlayMotion(Walk);
        return;
    }
    Action=INDEX_NONE;
    Phone->SetVisibility(false);
    Performer->SetVisibility(false);
    Hair->AttachToComponent(Photographer,FAttachmentTransformRules::SnapToTargetNotIncludingScale);
    Photographer->SetVisibility(true);
    SetActorLocation(StartLocation);
    Orbit=21;
    SelectFrame(0);
}

void ABusanCitizenSample::PlayMotion(int Index)
{
    Action=Index;
    MotionTime=0;
    NextPhoneFrame=0;
    Paused=false;
    if (!Pair.IsEmpty())
    {
        Orbit=Index>=Drink ? Clips[Index].Angle : Clips[Index].Speed>0 ? 15. : -14.;
        SelectFrame(Clips[Index].Speed>0 ? 8 : 7);
        SampleMotion(0);
        return;
    }
    Performer->SetAnimation(Sequences[Index]);
    Phone->SetVisibility(Index==Photo || Index==Video);
    Orbit=Clips[Index].Angle;
    SelectFrame(Index<Talk ? 8 : 7);
    SampleMotion(0);
    UE_LOG(LogTemp,Display,TEXT("CITIZEN_MOTION %s duration=%.3f speed=%.1f"),Clips[Index].Asset,
        Sequences[Index]->GetPlayLength(),Clips[Index].Speed);
}

void ABusanCitizenSample::SampleMotion(double Time)
{
    if (!Pair.IsEmpty())
    {
        const FRotator Direction=Performer->GetComponentRotation();
        const FVector Across=FRotator(0,Direction.Yaw+Orbit,0).RotateVector(FVector::RightVector);
        const double Speed=Clips[Action].Speed;
        FVector Mid=StartLocation+Direction.Vector()*FMath::Fmod(Time*Speed,2600.);
        Mid.Z=City->Ground(Mid)+.35;
        SetActorLocation(Mid);
        for (int I=0; I<Pair.Num(); ++I)
        {
            auto& Person=Pair[I];
            const bool Show=Focus ? Focus==I+1 : (I==Gaeun || I==Minjun);
            if (!Show) { Person.Hide(); continue; }
            FVector At=Mid+Across*(Focus?0.:I==0?51.:-51.);
            At.Z=City->Ground(At)+.35;
            Person.Pose(At,Direction,Action,Speed>0?Time/Person.LegRatio:Time);
        }
        return;
    }
    const double Phase=FMath::Fmod(Time,double(Sequences[Action]->GetPlayLength()));
    Performer->SetPosition(Phase,false);
    // Track along the same clear strip of sand. Keep the actor close to the
    // preview origin even if a single loop is left running indefinitely.
    FVector Location=StartLocation+Performer->GetForwardVector()*FMath::Fmod(Time*Clips[Action].Speed,2600.);
    Location.Z=City->Ground(Location)+.35;
    SetActorLocation(Location);
    if (!Phone->IsVisible()) return;
    if (const auto* Exposure=City->FindComponentByClass<UPostProcessComponent>())
    {
        auto& Settings=PhoneLens->PostProcessSettings;
        Settings.bOverride_AutoExposureMethod=true;
        Settings.AutoExposureMethod=AEM_Manual;
        Settings.bOverride_AutoExposureApplyPhysicalCameraExposure=true;
        Settings.AutoExposureApplyPhysicalCameraExposure=false;
        Settings.bOverride_AutoExposureBias=true;
        Settings.AutoExposureBias=Exposure->Settings.AutoExposureBias;
        DisplayMaterial->SetScalarParameterValue(TEXT("Brightness"),.55f*FMath::Exp2(-Settings.AutoExposureBias));
    }
    const bool Recording=Action==Video && Phase>=1.6 && Phase<4.56;
    const bool Shutter=Action==Photo && ((Phase>=2.58 && Phase<2.71) || (Phase>=4.01 && Phase<4.14));
    DisplayMaterial->SetScalarParameterValue(TEXT("Recording"),Recording?1.f:0.f);
    DisplayMaterial->SetScalarParameterValue(TEXT("Shutter"),Shutter?1.f:0.f);
    if (Time>=NextPhoneFrame && !Shutter)
    {
        // Only render the secondary view when it can be seen through the camera.
        if (FMath::Cos(FMath::DegreesToRadians(Orbit))<.3) PhoneLens->CaptureSceneDeferred();
        NextPhoneFrame=Time+1./15.;
    }
}

void ABusanCitizenSample::AdvanceMotion(float Dt)
{
    if (const auto* PC=Cast<APlayerController>(GetController()))
    {
        if (PC->WasInputKeyJustPressed(EKeys::SpaceBar)) Paused=!Paused;
        if (PC->WasInputKeyJustPressed(EKeys::A)) CycleActions=!CycleActions;
        if (PC->WasInputKeyJustPressed(EKeys::H)) ShowControls=!ShowControls;
        if (PC->WasInputKeyJustPressed(EKeys::V))
        {
            if (!Pair.IsEmpty() && Focus && Frame==7) SelectFrame(1);
            else if (Pair.IsEmpty() && Frame==7 && Action>=Photo) { Orbit=-149; SelectFrame(9); }
            else
            {
                if (Frame==9) Orbit=Clips[Action].Angle;
                SelectFrame(Frame==8?7:8);
            }
        }
        if (Paused && Phone->IsVisible() && (PC->WasInputKeyJustPressed(EKeys::V) ||
            PC->IsInputKeyDown(EKeys::Left) || PC->IsInputKeyDown(EKeys::Right)))
            PhoneLens->CaptureSceneDeferred();
    }
    if (Paused) return;
    MotionTime+=Dt;
    if (CycleActions && MotionTime>=Clips[Action].PreviewSeconds) PlayMotion((Action+1)%MotionCount());
    else SampleMotion(MotionTime);
}

void ABusanCitizenSample::CaptureMotion()
{
    if (FScreenshotRequest::IsScreenshotRequested()) return;
#if WITH_EDITOR
    if (GShaderCompilingManager && GShaderCompilingManager->IsCompiling()) { Settled=0; return; }
#endif
    // A short inspection pass samples contact, swing and hand poses. A positive
    // frame rate exports the same sequence at a fixed time step, independent of GPU load.
    constexpr double Times[Count][6]={
        {.19,.28,.19,.53,.76,.96},{.18,.05,.35,.39,.43,.52},
        {.09,.01,.35,.39,.71,1.83},{.12,.84,1.83,2.38,3.36,5.06},
        {.1,1.05,2.58,3.15,3.15,5.58},{.1,1.5,2.,3.,2.8,5.6},
        {.24,1.4,2.15,2.85,3.35,4.82},{.18,.52,.82,1.13,1.57,2.14},
        {.25,.75,1.2,1.62,2.15,2.9}
    };
    const int Frames=CaptureFPS ? FMath::RoundToInt(Clips[Action].PreviewSeconds*CaptureFPS) : 6;
    if (Shot==Frames)
    {
        if (Action==MotionCount()-1)
        {
            UE_LOG(LogTemp,Display,TEXT("CITIZEN_MOTION capture complete"));
            FPlatformMisc::RequestExit(false);
            return;
        }
        PlayMotion(Action+1);
        Shot=0;
    }
    const double Time=CaptureFPS ? double(Shot)/CaptureFPS : Times[Action][Shot];
    const bool ShowScreen=Pair.IsEmpty() && Action>=Photo && (CaptureFPS ? (Time>=1.9 && Time<4.7) : Shot==4);
    if (!Settled)
    {
        double Angle=ShowScreen ? -149. : Clips[Action].Angle;
        int View=ShowScreen ? 9 : Clips[Action].Speed>0 ? 8 : 7;
        if (Action==TakeCover)
        {
            if (!CaptureFPS)
            {
                constexpr double CoverAngles[]={40.,-56.,110.,20.,-8.,-158.};
                Angle=CoverAngles[Shot];
                if (Shot==0 || Shot==2 || Shot==4) View=8;
            }
        }
        else if (Action==ShieldRun)
        {
            if (CaptureFPS) Angle=Time<1.25 ? 26. : 72.;
            else
            {
                constexpr double ShieldAngles[]={38.,19.,-57.,68.,164.,-27.};
                Angle=ShieldAngles[Shot];
                if (Shot==1 || Shot==4) View=7;
            }
        }
        else if (Action==Drink)
        {
            if (CaptureFPS) Angle=Time<2.9 ? -32. : 24.;
            else
            {
                constexpr double SipAngles[]={28.,-25.,-82.,-32.,57.,18.};
                Angle=SipAngles[Shot];
                if (Focus && Shot>=2 && Shot<=4) View=1;
            }
        }
        else if (Action<Talk)
        {
            // Check the shoulder line from both sides, and the recovering calf
            // in profile and from behind. Use the same angles on every export.
            constexpr double Inspection[3][6]={
                {179,0,179,49,-83,138}, {0,90,90,158,-90,38}, {0,90,90,158,58,-90}
            };
            constexpr double Alternate[3]={167.,4.,90.};
            if (!CaptureFPS)
            {
                Angle=Inspection[Action][Shot];
                if (Action==Walk && Shot<2) View=7;
            }
            else if (Time>=Clips[Action].PreviewSeconds*.5) Angle=Alternate[Action];
        }
        // Include the sunlit collar and the far shoulder as the head turns.
        // Only change the inspection cameras, not the player's orbit.
        else if (!Pair.IsEmpty() && Action==Talk && (CaptureFPS ? Time<3. : Shot==3)) Angle=-14.;
        else if (Action==Talk && !CaptureFPS && Shot>=4) Angle=Shot==4?-83.:175.;
        if (Focus && !CaptureFPS && Action==Talk && (Shot==1 || Shot==3)) View=1;
        if (Focus && !CaptureFPS && Action==Walk && Shot<2) View=1;
        const bool Cut=Frame!=View || Orbit!=Angle;
        if (Cut)
        {
            Orbit=Angle;
            NextPhoneFrame=0;
            SelectFrame(View);
        }
        SampleMotion(Time);
        if (Cut) Settled=-9;
    }
    const int Warmup=Shot==0 ? 32 : CaptureFPS ? 1 : 9;
    if (++Settled<Warmup) return;
    if (!CaptureFPS && ShowScreen)
    {
        TArray<FColor> Pixels;
        PhoneLens->TextureTarget->GameThread_GetRenderTargetResource()->ReadPixels(Pixels);
        uint8 Low=255, High=0;
        for (FColor Color : Pixels) { Low=FMath::Min(Low,Color.G); High=FMath::Max(High,Color.G); }
        UE_LOG(LogTemp,Display,TEXT("CITIZEN_MOTION phone preview range=%d..%d"),Low,High);
    }
    const FString File=FString::Printf(TEXT("%s-%04d.png"),Clips[Action].Asset,Shot);
    FScreenshotRequest::RequestScreenshot(FPaths::Combine(CaptureDir,File),false,false);
    ++Shot;
    Settled=0;
}
