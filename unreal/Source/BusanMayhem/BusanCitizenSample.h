#pragma once

#include "BusanPlayer.h"
#include "BusanCitizenSample.generated.h"

class UCameraComponent;
class UDirectionalLightComponent;
class USkyLightComponent;
class UTextureCube;
class UGroomComponent;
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
    UPROPERTY() TObjectPtr<UStaticMeshComponent> Photographer;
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
