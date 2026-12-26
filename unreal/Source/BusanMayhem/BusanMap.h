#pragma once

#include "CoreMinimal.h"
#include "Dom/JsonObject.h"

struct FBusanTile
{
    FString Name;
    FString Material;
    FVector Origin;
    float Radius = 0;
    bool Model = false;
    FString AssetPath() const;
};

struct FBusanMesh
{
    TArray<FVector> Positions;
    TArray<FVector> Normals;
    TArray<FVector2D> UV;
    TArray<FLinearColor> Colors;
    TArray<uint16> BuildingIDs;
    TArray<int32> Indices;
    bool Load(const FString& Name);
};

namespace BusanMap
{
    FString File(const FString& Name);
    TSharedPtr<FJsonValue> ReadJson(const FString& Name);
    bool ReadTiles(TArray<FBusanTile>& Tiles);
    FVector FromMap(double East, double Up, double South);
}
