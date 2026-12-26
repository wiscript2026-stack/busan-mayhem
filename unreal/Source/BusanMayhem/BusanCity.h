#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "GameFramework/SaveGame.h"
#include "BusanMap.h"
#include "BusanCity.generated.h"

class UStaticMeshComponent;
class UProceduralMeshComponent;
class UMaterialInstanceDynamic;
class UDirectionalLightComponent;
class USkyLightComponent;
class ABusanStreetLife;
class UBusanDetails;
class USoundBase;

UCLASS()
class UBusanProgress : public USaveGame
{
    GENERATED_BODY()
public:
    UPROPERTY() TArray<int32> Quests;
    UPROPERTY() int32 Best = 0;
    UPROPERTY() int32 Hour = 1;
    UPROPERTY() bool ThirdPerson = false;
    UPROPERTY() bool Minimap = true;
    UPROPERTY() int32 Graphics = 1;
    UPROPERTY() int32 Volume = 55;
    UPROPERTY() float Sensitivity = 1.f;
    UPROPERTY() bool Shake = true;
};

UCLASS()
class ABusanCity : public AActor
{
    GENERATED_BODY()
public:
    ABusanCity();
    virtual void BeginPlay() override;
    double Ground(const FVector& P) const;
    int32 BuildingAt(const FHitResult& Hit);
    double RoofLimit(int32 BuildingID) const;
    void ChangeHour();
    void RestoreCity();
    void Save();
    static UBusanProgress* LoadProfile(UBusanProgress* Existing,const FString& Original,TOptional<bool>& Window);
    void ClearQuestProgress();
    FString NearestRoad(FVector Position);
    void Impact(const FHitResult& Hit, int32 Power);
    UStaticMeshComponent* Shape(FName Name, const FVector& P, const FVector& Size,
                                 const FLinearColor& Tint, float Glow = 0);
    FVector Waypoint(const FVector& Player) const;
    FVector StartPoint(FRotator& Facing, bool& Airborne) const;
    FString Instruction() const;
    FString QuestTitle() const;
    bool Interact(const FVector& Eye, const FVector& Look,const FVector& Feet,bool CanTalk=true);
    bool CanCollect(int32 Index,FVector Eye,FVector Feet) const;
    void CloseDialogue();
    bool ClearSight(FVector From,FVector To) const;
    FString SpeakerName(int32 Id) const;
    int32 SpeakerClient() const;
    FString District(FVector P) const;
    bool Dialogue(bool Accept);
    void CrossGate(const FVector& From, const FVector& To);
    void AimObjective(const FVector& Eye, const FVector& End, int32 Power);
    bool GoalRay(FVector Eye,FVector& End,int32& Job,int32& Step) const;
    void StrikeGoal(int32 Job,int32 Step,int32 Power);
    void Wind(float Speed);
    void StreetSound(FName Key,FVector Position,float Volume);
    void Wave(const FVector& P);
    bool HasPower(int32 Power) const;
    void Say(const FString& Text);
    void Sound(FName Key, float Volume=.55f);
    void SetGraphics(int32 Quality);
    void Flash(const FVector& From,const FVector& To,const FLinearColor& Color,float Width,float Seconds);
    void Burst(const FVector& At,const FLinearColor& Color,float Size,float Seconds);
    bool ReadyForPlay = false;
    int32 Score = 0;
    int32 Destroyed = 0;
    double LostBuildings = 0;
    double DestructionPercent() const { return 100.*LostBuildings/FMath::Max(1,Lots.Num()-1); }
    bool Talking = false;
    bool ReminderRead = false;
    int32 Partner=INDEX_NONE;
    double AwardUntil=-1, ScoredAt=-10;
    int32 AwardId=INDEX_NONE, LastGain=0;
    FString Message;
    double MessageUntil = 0;
    UPROPERTY() TObjectPtr<UBusanProgress> Progress;
    UPROPERTY() TObjectPtr<ABusanStreetLife> Street;
    UPROPERTY() TObjectPtr<UBusanDetails> Details;

private:
    struct FLot { float Base; float Height; int32 Floors; };
    TArray<FLot> Lots;
    TArray<float> Heights;
    TArray<FBusanTile> Tiles;
    TMap<const UPrimitiveComponent*,int32> TileIndex;
    UPROPERTY() TArray<TObjectPtr<UStaticMeshComponent>> StaticTiles;
    UPROPERTY() TMap<int32,TObjectPtr<UProceduralMeshComponent>> ChangedTiles;
    TMap<int32,int32> Remaining;
    TMap<int32,int32> Wear;
    TMap<int32,FVector> Scorches;
    TMap<int32,int32> SurfaceMarks;
    UPROPERTY() TObjectPtr<class UInstancedStaticMeshComponent> Ruins;
    UPROPERTY() TArray<TObjectPtr<UStaticMeshComponent>> LooseChips;
    void Scatter(FVector Point,FVector Normal,int32 Seed,bool Persistent);
    TMap<int32,FBusanMesh> HitSources;
    struct FRoadSample { FVector2D At; FName Road; };
    TMap<FIntPoint,TArray<FRoadSample>> RoadNames;
    bool RoadsLoaded=false;
    UPROPERTY() TArray<TObjectPtr<UStaticMeshComponent>> Marks;
    UPROPERTY() TMap<FString,TObjectPtr<UMaterialInstanceDynamic>> Paints;
    UPROPERTY() TObjectPtr<UMaterialInstanceDynamic> Facade;
    UPROPERTY() TObjectPtr<UMaterialInstanceDynamic> SkyPanorama;
    UPROPERTY() TObjectPtr<UDirectionalLightComponent> Sun;
    UPROPERTY() TMap<FName,TObjectPtr<USoundBase>> Sounds;
    UPROPERTY() TObjectPtr<class UAudioComponent> WindLoop;
    USoundBase* Sample(FName Key);
    UPROPERTY() TObjectPtr<USkyLightComponent> Sky;
    UPROPERTY() TArray<TObjectPtr<UStaticMeshComponent>> GoalShapes;
    TArray<FString> Clients, Titles, Powers, Briefs, Thanks;
    TArray<FString> ChatNames, Greetings, BeachLines, TownLines;
    bool SmallTalk=false;
    FString ChatLine;
    TArray<int32> Order, Steps;
    TArray<FVector> Sites, Films, Lights, Gates;
    FVector Star = FVector::ZeroVector;
    float GateRadius = 1400;
    bool IsBenchmark = false;
    void LoadGoals();
    void ShowGoals();
    void SetLight();
    int32 Current() const;
    bool Mark(int32 Job, int32 Step);
    int32 FullMask(int32 Job) const;
    bool Working(int32 Job) const;
    void DrawChanged(int32 Tile, const FBusanMesh& Source);
    friend class ABusanHUD;
    friend class ABusanStreetLife;
    friend class ABusanBenchmark;
};
