#include "BusanDetails.h"
#include "BusanCity.h"
#include "Components/HierarchicalInstancedStaticMeshComponent.h"
#include "Engine/StaticMesh.h"
#include "Misc/Compression.h"
#include "Misc/FileHelper.h"
#include "Scalability.h"

void UBusanDetails::Setup(ABusanCity* InCity)
{
    City=InCity;
    Box=LoadObject<UStaticMesh>(nullptr,TEXT("/Game/Busan/City/Box.Box"));
    const auto Data=BusanMap::ReadJson(TEXT("details.json"));
    if (!Data || !FFileHelper::LoadFileToArray(Packed,*BusanMap::File(TEXT("details.bmd")))) return;
    for (const auto& Item : Data->AsArray())
    {
        const auto& V=Item->AsArray();
        if (V.Num()!=7 || V[0]->AsNumber()<0 || V[0]->AsNumber()>2) { Groups.Reset(); return; }
        Groups.Add({int32(V[0]->AsNumber()),int32(V[1]->AsNumber()),FVector2D(V[2]->AsNumber(),V[3]->AsNumber()),
            float(V[4]->AsNumber()),int32(V[5]->AsNumber()),int32(V[6]->AsNumber())});
    }
}

void UBusanDetails::Remove(int32 ID)
{
    if (auto* C=Loaded.Find(ID)) (*C)->DestroyComponent();
    Loaded.Remove(ID);
    Owners.Remove(ID);
}

void UBusanDetails::Reset()
{
    TArray<int32> Keys;
    Loaded.GetKeys(Keys);
    for (int32 ID : Keys) Remove(ID);
    LastCamera=FVector(1.e9);
    Pending.Reset();
}

void UBusanDetails::Changed(int32 Owner)
{
    TArray<int32> Keys;
    for (const auto& Pair : Owners) if (Pair.Value.Contains(Owner)) Keys.Add(Pair.Key);
    for (int32 ID : Keys) Remove(ID);
    Next=0;
}

void UBusanDetails::Update(const FVector& Camera,double Time)
{
    if (!Box || Groups.IsEmpty()) return;
    if (Time>=Next || FVector::DistSquared2D(Camera,LastCamera)>FMath::Square(6500.))
    {
        const int32 Quality=Scalability::GetQualityLevels().ViewDistanceQuality;
        const int32 Budget=Quality>=3 ? 42000 : Quality==2 ? 24000 : 9000;
        const double Ranges[]={Quality>=2 ? 17500. : 8500.,Quality>=2 ? 41000. : 16000.,Quality>=2 ? 140000. : 65000.};
        TArray<TPair<float,int32>> Candidates;
        for (int32 I=0; I<Groups.Num(); ++I)
        {
            const auto& G=Groups[I];
            const float D=FMath::Max(0.,FVector2D::Distance(FVector2D(Camera.X,Camera.Y),G.Center)-G.Radius);
            if (D<Ranges[G.Tier]) Candidates.Emplace(D/Ranges[G.Tier],I);
        }
        Candidates.Sort([](const auto& A,const auto& B){return A.Key<B.Key || (A.Key==B.Key && A.Value<B.Value);});
        int32 Count=0;
        TSet<int32> Desired;
        Pending.Reset();
        for (const auto& Candidate : Candidates)
        {
            const int32 ID=Candidate.Value;
            if (Count+Groups[ID].Count>Budget) continue;
            Count+=Groups[ID].Count;
            Desired.Add(ID);
            if (!Loaded.Contains(ID)) Pending.Add(ID);
        }
        TArray<int32> Keys;
        Loaded.GetKeys(Keys);
        for (int32 ID : Keys) if (!Desired.Contains(ID)) Remove(ID);
        LastCamera=Camera; Next=Time+.8;
    }
    if (!Pending.IsEmpty())
    {
        const int32 ID=Pending[0];
        Pending.RemoveAt(0);
        LoadGroup(ID);
    }
}

void UBusanDetails::LoadGroup(int32 ID)
{
    const auto& G=Groups[ID];
    if (G.Count<1 || G.Count>60000 || G.Offset<0 || G.Bytes<1 || int64(G.Offset)+G.Bytes>Packed.Num()) return;
    TArray<uint8> Raw;
    Raw.SetNumUninitialized(G.Count*32);
    if (!FCompression::UncompressMemory(NAME_Zlib,Raw.GetData(),Raw.Num(),Packed.GetData()+G.Offset,G.Bytes)) return;
    const FLinearColor Palette[]={{.48f,.46f,.42f},{.29f,.34f,.37f},{.14f,.17f,.19f},{.32f,.21f,.16f},
        {.53f,.58f,.57f},{.19f,.23f,.24f},{.81f,.78f,.56f},{.87f,.43f,.27f}};
    auto* C=NewObject<UHierarchicalInstancedStaticMeshComponent>(City);
    C->SetupAttachment(City->GetRootComponent());
    C->SetRelativeLocation(FVector(G.Center.X,G.Center.Y,0));
    C->SetMobility(EComponentMobility::Static);
    C->SetCollisionEnabled(ECollisionEnabled::NoCollision);
    C->SetCanEverAffectNavigation(false);
    // The parent facade already supplies the solid volume for indirect lighting.
    C->bAffectDistanceFieldLighting=false; C->bAffectDynamicIndirectLighting=false;
    C->SetCastShadow(G.Tier==0);
    C->SetStaticMesh(Box);
    C->SetNumCustomDataFloats(3);
    TArray<FTransform> Instances;
    TArray<FLinearColor> Colors;
    auto& LotIDs=Owners.FindOrAdd(ID);
    for (int32 I=0; I<G.Count; ++I)
    {
        const uint8* Row=Raw.GetData()+32*I;
        float V[7]; uint16 Owner;
        FMemory::Memcpy(V,Row,28); FMemory::Memcpy(&Owner,Row+28,2);
        LotIDs.Add(Owner);
        if (V[2]>City->RoofLimit(Owner)) continue;
        Instances.Emplace(FRotator(0,V[6],0),FVector(V[0]-G.Center.X,V[1]-G.Center.Y,V[2]),FVector(V[3],V[4],V[5]));
        Colors.Add(Palette[FMath::Min<int32>(Row[30],7)]*(Row[31]/128.f));
    }
    C->AddInstances(Instances,false,false,false);
    for (int32 I=0; I<Colors.Num(); ++I)
    {
        C->SetCustomDataValue(I,0,Colors[I].R,false);
        C->SetCustomDataValue(I,1,Colors[I].G,false);
        C->SetCustomDataValue(I,2,Colors[I].B,false);
    }
    C->RegisterComponent();
    Loaded.Add(ID,C);
}
