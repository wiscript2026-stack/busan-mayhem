#pragma once

#include "Components/ActorComponent.h"
#include "BusanDetails.generated.h"

class ABusanCity;
class UInstancedStaticMeshComponent;
class UStaticMesh;

UCLASS()
class UBusanDetails : public UActorComponent
{
    GENERATED_BODY()
public:
    void Setup(ABusanCity* InCity);
    void Update(const FVector& Camera,double Time);
    void Changed(int32 Owner);
    void Reset();
    bool IsReady() const { return Box!=nullptr && !Groups.IsEmpty() && !Packed.IsEmpty(); }
private:
    struct FGroup { int32 Tier,Count; FVector2D Center; float Radius; int32 Offset,Bytes; };
    TArray<FGroup> Groups;
    TArray<uint8> Packed;
    TArray<int32> Pending;
    TMap<int32,TSet<int32>> Owners;
    UPROPERTY() TObjectPtr<ABusanCity> City;
    UPROPERTY() TObjectPtr<UStaticMesh> Box;
    UPROPERTY() TMap<int32,TObjectPtr<UInstancedStaticMeshComponent>> Loaded;
    FVector LastCamera=FVector(1.e9);
    double Next=0;
    void LoadGroup(int32 ID);
    void Remove(int32 ID);
};
