#include "BusanMap.h"
#include "Misc/Compression.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Serialization/JsonSerializer.h"

FString BusanMap::File(const FString& Name)
{
    return FPaths::Combine(FPaths::ProjectContentDir(), TEXT("CityData"), Name);
}

FVector BusanMap::FromMap(double East, double Up, double South)
{
    return FVector(-South, East, Up) * 100.0;
}

TSharedPtr<FJsonValue> BusanMap::ReadJson(const FString& Name)
{
    FString Text;
    TSharedPtr<FJsonValue> Value;
    if (!FFileHelper::LoadFileToString(Text, *File(Name))
        || !FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Text), Value))
    {
        UE_LOG(LogTemp, Error, TEXT("Could not read CityData/%s. Run Tools/prepare_city.py."), *Name);
    }
    return Value;
}

FString FBusanTile::AssetPath() const
{
    return FString::Printf(TEXT("/Game/Busan/City/%s.%s"), *Name, *Name);
}

bool BusanMap::ReadTiles(TArray<FBusanTile>& Tiles)
{
    const TSharedPtr<FJsonValue> Value = ReadJson(TEXT("world.json"));
    if (!Value || Value->Type != EJson::Object) return false;
    const auto Root = Value->AsObject();
    if (Root->GetIntegerField(TEXT("format")) != 1) return false;
    for (const auto& Entry : Root->GetArrayField(TEXT("tiles")))
    {
        const auto Tile = Entry->AsObject();
        const auto& P = Tile->GetArrayField(TEXT("origin"));
        bool Model=false;
        Tile->TryGetBoolField(TEXT("model"),Model);
        Tiles.Add({Tile->GetStringField(TEXT("name")), Tile->GetStringField(TEXT("material")),
            FVector(P[0]->AsNumber(), P[1]->AsNumber(), P[2]->AsNumber()), float(Tile->GetNumberField(TEXT("radius"))),Model});
    }
    return !Tiles.IsEmpty();
}

namespace
{
    template<class T> T Read(const uint8*& Cursor)
    {
        T Value;
        FMemory::Memcpy(&Value, Cursor, sizeof(T));
        Cursor += sizeof(T);
        return Value;
    }
}

bool FBusanMesh::Load(const FString& Name)
{
    TArray<uint8> Packed, Raw;
    if (!FFileHelper::LoadFileToArray(Packed, *BusanMap::File(Name+TEXT(".bmt"))) || Packed.Num() < 5) return false;
    const uint8* Cursor = Packed.GetData();
    const uint32 Bytes = Read<uint32>(Cursor);
    if (Bytes < 12 || Bytes > 128*1024*1024) return false;
    Raw.SetNumUninitialized(Bytes);
    if (!FCompression::UncompressMemory(NAME_Zlib, Raw.GetData(), Bytes, Cursor, Packed.Num()-4)) return false;
    Cursor = Raw.GetData();
    if (FMemory::Memcmp(Cursor, "BMU1", 4) != 0) return false;
    Cursor += 4;
    const int32 N = Read<int32>(Cursor);
    const int32 M = Read<int32>(Cursor);
    if (N <= 0 || M <= 0 || M % 3 || 12LL + 38LL*N + 4LL*M != Bytes) return false;
    Positions.SetNumUninitialized(N);
    Normals.SetNumUninitialized(N);
    UV.SetNumUninitialized(N);
    Colors.SetNumUninitialized(N);
    BuildingIDs.SetNumUninitialized(N);
    for (int32 I = 0; I < N; ++I)
    {
        float P[8];
        FMemory::Memcpy(P, Cursor, sizeof(P));
        Cursor += sizeof(P);
        Positions[I] = FVector(P[0], P[1], P[2]);
        Normals[I] = FVector(P[3], P[4], P[5]);
        UV[I] = FVector2D(P[6], P[7]);
        Colors[I] = FLinearColor(Cursor[0]/255.f, Cursor[1]/255.f, Cursor[2]/255.f, Cursor[3]/255.f);
        Cursor += 4;
        BuildingIDs[I] = Read<uint16>(Cursor);
    }
    Indices.SetNumUninitialized(M);
    FMemory::Memcpy(Indices.GetData(), Cursor, M*sizeof(int32));
    for (const int32 I : Indices) if (I < 0 || I >= N) return false;
    return true;
}
