#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "BusanCitizen.h"
#include "BusanStreetLife.generated.h"

class ABusanCity;
class ABusanPlayer;
class UInstancedStaticMeshComponent;
class UPointLightComponent;
class UDirectionalLightComponent;

UCLASS()
class ABusanStreetLife : public AActor
{
    GENERATED_BODY()
public:
    ABusanStreetLife();
    void Setup(ABusanCity* InCity);
    virtual void Tick(float Dt) override;
    bool Disturb(const FVector& P, float Radius, float Damage);
    bool Punch(const FVector& From,const FVector& To);
    void ResetState();
    int32 SpeakerAt(FVector Feet,FVector Eye,FVector Look,int32 Job) const;
    bool CanConverse(int32 Id,FVector Feet,FVector Eye) const;
    int32 ResidentId(int32 Job) const { return Residents.IsValidIndex(Job) ? Residents[Job] : INDEX_NONE; }
    bool InspectPerson(FVector Eye,FVector Look,double Distance,FString& Description) const;
    FString AlertText() const;
    bool IsReady() const { return SceneryReady && ModelsReady && !Vehicles.IsEmpty() && !Walkers.IsEmpty(); }
private:
    struct FRoute
    {
        TArray<FVector> Points;
        TArray<double> Stops;
        double Length = 0;
        FVector Center = FVector::ZeroVector;
        void Add(FVector P);
        FVector Sample(double Distance,FVector& Direction) const;
    };
    struct FVehicle
    {
        int32 Route, Model, Slot;
        double Start, Speed, Lane;
        bool Bridge;
        FVector Position = FVector::ZeroVector;
        double LastTouch = -100;
        FVector Face=FVector::ZeroVector;
        FQuat Frame=FQuat::Identity;
        bool Positioned=false;
    };
    struct FWalker
    {
        int32 Appearance=INDEX_NONE;
        bool Jogging=false;
        int32 Path=0, Ordinal=0, Style=0, Dye=0, Client=INDEX_NONE, Door=INDEX_NONE;
        enum EVisit { Street, Enter, Inside, Exit, Sheltered } Visit=Street;
        double Along=0, Start=0, Lane=0, Speed=140, Sign=1, Height=1, Width=1, Into=0;
        double Wait=0, NextVisit=0, Phase=0, Stride=0;
        double PanicUntil = 0;
        double DownUntil = 0;
        double FellAt=-1;
        int32 FallClip=0;
        FVector FallFacing=FVector::ForwardVector;
        float Health = 100;
        FVector Facing=FVector::ForwardVector;
        FVector LastPosition = FVector::ZeroVector;
        FVector Rest = FVector::ZeroVector;
    };
    struct FDoor
    {
        int32 Lot, Guest=INDEX_NONE;
        double Along, Travel, Open=0, Hold=0;
        bool Shop;
        FVector Threshold, Normal;
    };
    struct FPath { FRoute Route; TArray<int32> People, Doors; };
    struct FSign { int32 Mesh,Lot; FTransform Frame; };
    struct FLamp { int32 Lot; FVector Position; bool Shop; double Base; };
    TArray<FPath> Paths;
    TArray<FDoor> Doors;
    TArray<int32> Residents, VisibleDoors;
    TArray<FSign> Signs;
    TArray<FLamp> Lamps;
    TMap<FIntPoint,TArray<int32>> SignCells,LampCells;
    UPROPERTY() TArray<TObjectPtr<UInstancedStaticMeshComponent>> SignMeshes;
    UPROPERTY() TArray<TObjectPtr<UInstancedStaticMeshComponent>> DoorMeshes;
    UPROPERTY() TArray<TObjectPtr<UPointLightComponent>> LightPool;
    FRandomStream WalkRandom{78423};
    int32 LastQuality=-1, LightHour=-1, LightQuality=-1;
    FVector LightAt=FVector(1.e9);
    int32 Entries=0, Exits=0;
    UPROPERTY() TObjectPtr<ABusanCity> City;
    UPROPERTY() TArray<TObjectPtr<UInstancedStaticMeshComponent>> Cars;
    UPROPERTY() TArray<TObjectPtr<UInstancedStaticMeshComponent>> People;
    UPROPERTY() TArray<FBusanCitizen> Featured;
    UPROPERTY() TObjectPtr<UDirectionalLightComponent> ShoreBounce;
    UPROPERTY() TObjectPtr<UInstancedStaticMeshComponent> FootShadows;
    TArray<FRoute> Roads;
    TArray<FVehicle> Vehicles;
    TArray<FWalker> Walkers;
    TMap<FIntPoint,TArray<int32>> WalkCells;
    TArray<int32> Nearby;
    FVector LastSelection = FVector(1.e9);
    double Clock = 0;
    double SelectAt = 0;
    double ReportAt = -1;
    double AlertUntil = -1;
    bool SceneryReady = false;
    bool ModelsReady = true;
    void LoadScenery();
    void LoadTraffic();
    void LoadWalkers();
    void SelectWalkers(const FVector& Player);
    void MoveTraffic(ABusanPlayer& Player,float Dt);
    void VehicleContact(ABusanPlayer& Player,FVehicle& Vehicle,const FVector& Center,const FVector& Size,float Dt);
    void MoveWalkers(float Dt,FVector Player);
    void StepWalker(int32 Id,float Dt,FVector Player);
    void ReleaseDoor(int32 Id);
    void LoadShops();
    void UpdateShops(FVector Player,bool Refresh);
    UInstancedStaticMeshComponent* Batch(const FString& Model, bool Static);
    friend class ABusanBenchmark;
    friend class ABusanCity;
};
