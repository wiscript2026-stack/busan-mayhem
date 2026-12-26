#pragma once

#include "GameFramework/Actor.h"
#include "BusanBenchmark.generated.h"

UCLASS()
class ABusanBenchmark : public AActor
{
    GENERATED_BODY()
public:
    ABusanBenchmark();
    static bool Requested();
    static bool SkipTitle();
    virtual void Tick(float Dt) override;
private:
    void CheckPhysics(class ABusanPlayer& P,float Dt);
    void CheckPlay(class ABusanPlayer& P);
    int32 Scenario=0, FramesInCase=0, FixtureVehicle=INDEX_NONE, PushSign=0;
    bool ContactKnocked=false;
    UPROPERTY() TObjectPtr<class UBoxComponent> PracticeCover;
    bool CheckFallPoses(class ABusanPlayer& P);
    UPROPERTY() TObjectPtr<class UBoxComponent> TestFloor;
    UPROPERTY() TObjectPtr<class UBoxComponent> TestWall;
    float PhysicsTime=0, FirstHP=0;
    bool SawAir=false, SawDown=false, SawRise=false;
    FVector WaterAt=FVector::ZeroVector;
    FVector ContactDirection=FVector::ZeroVector;
    double BootTime = 0;
    double Started = 0;
    double LastFrame = 0;
    int32 Pass = 0;
    TArray<double> Frames;
    void CheckPresentation(class ABusanPlayer& P,class APlayerController& PC);
    int32 Step=0, PhaseFrames=0;
    double StepTime=0;
    FString CaptureDir;
    FVector RestHand=FVector::ZeroVector;
};
