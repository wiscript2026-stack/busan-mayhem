#include "BusanStreetLife.h"
#include "BusanCity.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Components/PointLightComponent.h"
#include "Engine/Scene.h"

namespace
{
    FIntPoint Cell(FVector P) { return {FMath::FloorToInt32(P.X/10000),FMath::FloorToInt32(P.Y/10000)}; }
}

void ABusanStreetLife::LoadShops()
{
    const auto Value=BusanMap::ReadJson(TEXT("shops.json"));
    if (!Value) return;
    const auto Rows=Value->AsObject(); TMap<FString,int32> Names;
    for (const auto& V:Rows->GetArrayField(TEXT("signs")))
    {
        const auto& A=V->AsArray(); const FString Name=A[0]->AsString();
        if (!Names.Contains(Name))
        {
            auto* C=Batch(Name,false); C->SetCastShadow(false); C->SetCullDistances(14400,15400);
            C->RegisterComponent(); Names.Add(Name,SignMeshes.Add(C));
        }
        const FVector P=BusanMap::FromMap(A[2]->AsNumber(),A[3]->AsNumber(),A[4]->AsNumber());
        const FVector N=BusanMap::FromMap(A[5]->AsNumber(),0,A[6]->AsNumber());
        SignCells.FindOrAdd(Cell(P)).Add(Signs.Add({Names[Name],int(A[1]->AsNumber()),FTransform((-N).Rotation(),P,FVector(A[7]->AsNumber()))}));
    }
    for (const auto& V:Rows->GetArrayField(TEXT("fixtures")))
    {
        const auto& A=V->AsArray();
        const FVector P=BusanMap::FromMap(A[1]->AsNumber(),A[2]->AsNumber(),A[3]->AsNumber());
        LampCells.FindOrAdd(Cell(P)).Add(Lamps.Add({int(A[0]->AsNumber()),P,A[4]->AsBool(),A[5]->AsNumber()*100.}));
    }
    for (int I=0; I<30; ++I)
    {
        auto* L=NewObject<UPointLightComponent>(this);
        L->SetupAttachment(RootComponent); L->SetMobility(EComponentMobility::Movable); L->SetCastShadows(false);
        L->SetIntensityUnits(ELightUnits::Candelas); L->SetSpecularScale(.19f); L->SetVisibility(false);
        L->RegisterComponent(); LightPool.Add(L);
    }
}

void ABusanStreetLife::UpdateShops(FVector Player,bool Refresh)
{
    const FIntPoint Key=Cell(Player);
    if (Refresh)
    {
        TArray<TArray<FTransform>> Draw; Draw.SetNum(SignMeshes.Num());
        for (int X=-2; X<=2; ++X) for (int Y=-2; Y<=2; ++Y)
            if (const auto* Ids=SignCells.Find(Key+FIntPoint(X,Y))) for (int Id:*Ids)
            {
                const auto& S=Signs[Id]; const FVector P=S.Frame.GetLocation();
                if (P.Z<City->RoofLimit(S.Lot) && FVector::DistSquared(P,Player)<16500.*16500) Draw[S.Mesh].Add(S.Frame);
            }
        for (int I=0; I<Draw.Num(); ++I)
        {
            auto* C=SignMeshes[I].Get(); C->ClearInstances();
            if (!Draw[I].IsEmpty()) C->AddInstances(Draw[I],false,false,false);
        }
    }
    const int Hour=City->Progress->Hour,Q=City->Progress->Graphics;
    if (!Refresh && Hour==LightHour && Q==LightQuality && FVector::DistSquared(LightAt,Player)<=500.*500) return;
    LightHour=Hour; LightQuality=Q; LightAt=Player;
    TArray<int> Near;
    if (Hour!=0 && Q>0)
        for (int X=-1; X<=1; ++X) for (int Y=-1; Y<=1; ++Y)
            if (const auto* Ids=LampCells.Find(Key+FIntPoint(X,Y))) for (int Id:*Ids)
            {
                const auto& L=Lamps[Id];
                if (FVector::DistSquared(L.Position,Player)<10000.*10000 && City->RoofLimit(L.Lot)>=L.Base+470) Near.Add(Id);
            }
    Near.Sort([&](int A,int B){return FVector::DistSquared(Lamps[A].Position,Player)<FVector::DistSquared(Lamps[B].Position,Player);});
    const int Count=FMath::Min(Near.Num(),Q==2?30:12);
    for (int I=0; I<LightPool.Num(); ++I)
    {
        auto* L=LightPool[I].Get(); L->SetVisibility(I<Count);
        if (I>=Count) continue;
        const auto& F=Lamps[Near[I]];
        const double Fade=1.-FMath::SmoothStep(6500.,10000.,FVector::Dist(F.Position,Player));
        L->SetWorldLocation(F.Position); L->SetLightColor(FLinearColor(F.Shop?FColor(255,186,114):FColor(255,237,199)));
        L->SetAttenuationRadius(F.Shop?950:1900); L->SetIntensity((F.Shop?450.:1700.)*(Hour==2?1.:.23)*Fade);
    }
}

bool ABusanStreetLife::CanConverse(int32 Id,FVector Feet,FVector Eye) const
{
    if (!Walkers.IsValidIndex(Id)) return false;
    const auto& W=Walkers[Id];
    return W.Visit==FWalker::Street && W.Health>0 && W.DownUntil<=Clock && W.PanicUntil<=Clock &&
        FVector::DistSquared(W.LastPosition,Feet)<=370.*370 && City->ClearSight(Eye,W.LastPosition+FVector(0,0,148*W.Height));
}

int32 ABusanStreetLife::SpeakerAt(FVector Feet,FVector Eye,FVector Look,int32 Job) const
{
    double Best=-DBL_MAX; int Winner=INDEX_NONE;
    auto Consider=[&](int Id)
    {
        const auto& W=Walkers[Id];
        if (FVector::DistSquared(W.LastPosition,Feet)>330.*330) return;
        const FVector To=W.LastPosition+FVector(0,0,145*W.Height)-Eye;
        const double Facing=FVector::DotProduct(Look,To.GetSafeNormal());
        if (Facing<.72 || !CanConverse(Id,Feet,Eye)) return;
        const double Score=Facing-To.Length()*.00045+((Job>=0 && W.Client==Job)?.32:0);
        if (Score>Best) { Best=Score; Winner=Id; }
    };
    for (int Id:Nearby) if (Walkers[Id].Client<0) Consider(Id);
    for (int Id:Residents) Consider(Id);
    return Winner;
}

bool ABusanStreetLife::InspectPerson(FVector Eye,FVector Look,double Distance,FString& Description) const
{
    int Nearest=INDEX_NONE; double Best=FMath::Min(Distance,12000.);
    for (int Id:Nearby)
    {
        const auto& W=Walkers[Id];
        if (W.Visit==FWalker::Inside || W.Visit==FWalker::Sheltered) continue;
        const FVector Center=W.LastPosition+FVector(0,0,W.DownUntil>Clock || W.Health<=0 ? 28. : W.Height*86.);
        const double Along=FVector::DotProduct(Center-Eye,Look);
        if (Along<0 || Along>Best) continue;
        const FVector To=Eye+Look*Along-Center;
        if (To.SizeSquared2D()>FMath::Square(W.Height*26.) || FMath::Abs(To.Z)>W.Height*85.) continue;
        Best=Along; Nearest=Id;
    }
    if (Nearest<0) return false;
    const auto& W=Walkers[Nearest];
    const TCHAR* Activity=W.Health<=0?TEXT("사망"):W.DownUntil>Clock?TEXT("충격으로 넘어짐"):
        W.PanicUntil>Clock?TEXT("대피 중"):W.Visit==FWalker::Enter?TEXT("건물로 들어가는 중"):
        W.Visit==FWalker::Exit?TEXT("건물에서 나오는 중"):W.Wait>Clock?TEXT("잠시 멈춤"):
        W.Jogging?TEXT("달리는 중"):TEXT("걷는 중");
    Description=FString::Printf(TEXT("%s   ·   %s   ·   HP %d"),*City->SpeakerName(Nearest),Activity,FMath::RoundToInt(W.Health));
    return true;
}
