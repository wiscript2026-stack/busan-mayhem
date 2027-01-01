#pragma once

#include "BusanPlayer.h"
#include "BusanCitizen.h"
#include "BusanCitizenSample.generated.h"

class UCameraComponent;
class UDirectionalLightComponent;
class USkyLightComponent;
class UTextureCube;
class UGroomComponent;
class UAnimSequence;
class USceneCaptureComponent2D;
class UMaterialInstanceDynamic;

class UInstancedStaticMeshComponent;
class UStaticMeshComponent;

// Selected by the preview launcher through the map URL. The usual game keeps its pawn and HUD.
UCLASS()
class ABusanCitizenSampleMode : public ABusanGameMode
{
    GENERATED_BODY()
public:
    ABusanCitizenSampleMode();
};

UCLASS()
class ABusanCitizenSample : public APawn
{
    GENERATED_BODY()
public:
    ABusanCitizenSample();
    virtual void BeginPlay() override;
    virtual void Tick(float DeltaSeconds) override;
    virtual void SetupPlayerInputComponent(UInputComponent* Input) override;

private:
    UPROPERTY() TObjectPtr<UCameraComponent> Camera;
    UPROPERTY() TArray<FBusanCitizen> Pair;
    int32 Focus=0;
    UPROPERTY() TObjectPtr<UStaticMeshComponent> Photographer;
    UPROPERTY() TObjectPtr<USkeletalMeshComponent> Performer;
    UPROPERTY() TObjectPtr<UStaticMeshComponent> Phone;
    UPROPERTY() TObjectPtr<USceneCaptureComponent2D> PhoneLens;
    UPROPERTY() TObjectPtr<UMaterialInstanceDynamic> DisplayMaterial;
    UPROPERTY() TArray<TObjectPtr<UAnimSequence>> Sequences;
    UPROPERTY() TObjectPtr<UGroomComponent> Hair;
    UPROPERTY() TObjectPtr<UInstancedStaticMeshComponent> Original;
    UPROPERTY() TObjectPtr<ABusanCity> City;
    UPROPERTY() TObjectPtr<UDirectionalLightComponent> Sun;
    UPROPERTY() TObjectPtr<USkyLightComponent> Sky;
    UPROPERTY() TObjectPtr<UTextureCube> DayProbe;
    UPROPERTY() TObjectPtr<UTextureCube> DuskProbe;
    FRotator TimeOfDayDirection;
    float TimeOfDaySun = 0.f;
    float TimeOfDaySky = 0.f;
    float TestSkyScale = -1.f;
    int32 LightMode = 0;
    int Frame = 0;
    int Shot = 0;
    int FirstShot = 0;
    int Settled = 0;
    double Orbit = 0;
    double Zoom = 1;
    bool Reference = false;
    bool Ready = false;
    FString CaptureDir;
    int Action = INDEX_NONE;
    double MotionTime = 0;
    double NextPhoneFrame = 0;
    int CaptureFPS = 0;
    bool Paused = false;
    bool CycleActions = false;
    bool ShowControls = true;
    FVector StartLocation;
    int32 MotionCount() const { return Pair.IsEmpty() ? CitizenMotion::StudyCount : int32(CitizenMotion::Count); }
    bool LoadMotions();
    void ToggleMotions();
    void PlayMotion(int Index);
    void SampleMotion(double Time);
    void AdvanceMotion(float Dt);
    void CaptureMotion();
    void SelectNumber(int Index);
    friend class ABusanHUD;
    void SelectFrame(int NewFrame);
    void UpdateView();
    void ToggleReference();
    void NextHour();
    void RememberDaylight();
    void SetStudyLight(int32 NewMode);
    void CycleLight();
    void ZoomIn();
    void ZoomOut();
    void Capture();
};
