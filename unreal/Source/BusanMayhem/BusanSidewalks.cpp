#include "BusanStreetLife.h"
#include "BusanCity.h"
#include "BusanCitizenSample.h"
#include "Components/DirectionalLightComponent.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Engine/StaticMesh.h"
#include "Materials/MaterialInterface.h"

void ABusanStreetLife::LoadWalkers()
{
    const auto Value=BusanMap::ReadJson(TEXT("walkways.json"));
    if (!Value) return;
    FootShadows=NewObject<UInstancedStaticMeshComponent>(this);
    FootShadows->SetupAttachment(RootComponent);
    FootShadows->SetMobility(EComponentMobility::Movable);
    FootShadows->SetCollisionEnabled(ECollisionEnabled::NoCollision);
    FootShadows->SetCanEverAffectNavigation(false); FootShadows->SetCastShadow(false);
    FootShadows->SetReceivesDecals(false); FootShadows->bAffectDistanceFieldLighting=false;
    FootShadows->SetStaticMesh(LoadObject<UStaticMesh>(nullptr,TEXT("/Engine/BasicShapes/Plane.Plane")));
    auto* Shadow=LoadObject<UMaterialInterface>(nullptr,TEXT("/Game/Busan/Materials/M_FootShadow.M_FootShadow"));
    ModelsReady &= Shadow!=nullptr;
    FootShadows->SetMaterial(0,Shadow); FootShadows->SetCullDistances(8000,11000); FootShadows->RegisterComponent();
    for (int K=0; K<7; ++K)
    {
        auto* C=Batch(K==6 ? TEXT("DistantPerson") : FString::Printf(TEXT("Walker%d"),K),false);
        C->SetNumCustomDataFloats(5); C->SetCullDistances(23000,27000);
        // The rest-pose distance field cannot follow the joints animated in the material.
        C->bAffectDistanceFieldLighting=false; C->bAffectDynamicIndirectLighting=false;
        if (K==6) C->SetCastShadow(false);
        C->SetBoundsScale(2.5f);
        C->RegisterComponent(); People.Add(C);
    }
    for (const TCHAR* Name:{TEXT("DoorFrame"),TEXT("DoorPanel")})
    {
        auto* C=Batch(Name,false); C->SetCullDistances(23500,27000); C->RegisterComponent(); DoorMeshes.Add(C);
    }
    auto Populate=[&](FPath& Path,int Count,int Client)
    {
        auto& Route=Path.Route;
        FVector Dir;
        Route.Center=Route.Sample(Route.Length*.5,Dir); Route.Center.Z=City->Ground(Route.Center);
        const int PathId=Paths.Num()-1;
        if (Client<0) WalkCells.FindOrAdd({FMath::FloorToInt32(Route.Center.X/11200),FMath::FloorToInt32(Route.Center.Y/11200)}).Add(PathId);
        for (int I=0; I<Count; ++I)
        {
            const int Id=Walkers.AddDefaulted();
            auto& W=Walkers[Id];
            Path.People.Add(Id); W.Ordinal=I; W.Path=PathId; W.Client=Client;
            W.Style=WalkRandom.RandRange(0,5); W.Dye=WalkRandom.RandRange(0,13);
            constexpr int Coats[]={0,4,11};
            if (W.Style==4) W.Dye=Coats[WalkRandom.RandRange(0,2)];
            W.Height=WalkRandom.FRandRange(.956,1.089)-.035*(W.Style%2); W.Width=WalkRandom.FRandRange(.91,1.14);
            W.Speed=WalkRandom.FRandRange(103,171); W.Sign=WalkRandom.FRand()<.5 ? 1 : -1;
            W.Lane=W.Sign*29.4; W.Start=Route.Length*(I+WalkRandom.FRandRange(.17,.83))/Count;
            W.Phase=WalkRandom.FRand()*UE_TWO_PI;
            if (Client>=0)
            {
                constexpr int Styles[]={3,1,4,2}, Dyes[]={8,3,11,5};
                constexpr double Height[]={.97,.955,1.05,1.025};
                W.Style=Styles[Client]; W.Dye=Dyes[Client]; W.Height=Height[Client]; W.Width=1;
                W.Start=Route.Length*.5; W.Lane=0; Residents.Add(Id);
            }
            W.Along=W.Start; W.LastPosition=Route.Sample(W.Along,W.Facing); W.Facing*=W.Sign;
            W.LastPosition.Z=City->Ground(W.LastPosition);
        }
    };
    for (const auto& Item:Value->AsArray())
    {
        const auto& Row=Item->AsArray();
        auto& Path=Paths.AddDefaulted_GetRef();
        const auto& Points=Row[1]->AsArray();
        for (int I=0; I+1<Points.Num(); I+=2) Path.Route.Add(BusanMap::FromMap(Points[I]->AsNumber(),0,Points[I+1]->AsNumber()));
        for (const auto& Entry:Row[2]->AsArray())
        {
            const auto& A=Entry->AsArray();
            auto& D=Doors.AddDefaulted_GetRef();
            D.Lot=int(A[0]->AsNumber()); D.Along=FMath::Min(Path.Route.Length,A[1]->AsNumber()*100.);
            D.Normal=BusanMap::FromMap(A[4]->AsNumber(),0,A[5]->AsNumber()).GetSafeNormal();
            D.Shop=A[6]->AsNumber()>0;
            D.Threshold=BusanMap::FromMap(A[2]->AsNumber(),0,A[3]->AsNumber())+D.Normal*(D.Shop ? 19. : 4.);
            FVector Dir; D.Travel=FVector::Dist2D(Path.Route.Sample(D.Along,Dir),D.Threshold);
            D.Threshold.Z=City->Lots.IsValidIndex(D.Lot) ? City->Lots[D.Lot].Base : City->Ground(D.Threshold);
            Path.Doors.Add(Doors.Num()-1);
        }
        const double Spacing[]={4100,2800,1400,820};
        const int Tier=FMath::Clamp(int(Row[0]->AsNumber()),0,3);
        Populate(Path,FMath::Max(Path.Doors.IsEmpty()?1:2,FMath::RoundToInt32(Path.Route.Length/Spacing[Tier])),INDEX_NONE);
    }
    for (int I=0; I<City->Sites.Num(); ++I)
    {
        auto& Path=Paths.AddDefaulted_GetRef();
        const FVector Offset=BusanMap::FromMap(4,0,-8);
        Path.Route.Add(City->Sites[I]-Offset); Path.Route.Add(City->Sites[I]+Offset);
        Populate(Path,1,I);
    }
    // Keep the quest walker and put the two joggers on separate stretches
    // of Gwangalli. Both routes participate in the existing crowd cap.
    if (Residents.IsValidIndex(1) && !GetWorld()->GetAuthGameMode<ABusanCitizenSampleMode>())
    {
        Featured.SetNum(CitizenMotion::ProfileCount);
        const bool Photographer=Featured[CitizenMotion::Gaeun].Load(*this,CitizenMotion::Gaeun);
        const bool Local=Featured[CitizenMotion::Minjun].Load(*this,CitizenMotion::Minjun);
        const bool Visitor=Featured[CitizenMotion::Visitor].Load(*this,CitizenMotion::Visitor);
        if (!Photographer || !Local || !Visitor)
            UE_LOG(LogTemp,Warning,TEXT("BUSAN_CITIZEN incomplete roster, using ordinary walkers for missing assets"));
        if (Photographer) Walkers[Residents[1]].Appearance=CitizenMotion::Gaeun;
        // Fixed shore-side bounce for otherwise black silhouettes at sunset.
        // No shadow map, no light on buildings or the existing instanced crowd.
        ShoreBounce=NewObject<UDirectionalLightComponent>(this);
        ShoreBounce->SetMobility(EComponentMobility::Movable);
        ShoreBounce->SetCastShadows(false);
        ShoreBounce->SetLightingChannels(false,true,false);
        ShoreBounce->SetWorldRotation(FRotator(-24,62,0));
        ShoreBounce->SetLightColor(FLinearColor(.79f,.87f,1.f));
        ShoreBounce->SetVisibility(false);
        ShoreBounce->RegisterComponent();
        auto AddJogger=[&](CitizenMotion::EProfile Profile,FVector Mid,FVector HalfRoute)
        {
            auto& Path=Paths.AddDefaulted_GetRef();
            Path.Route.Add(Mid+HalfRoute);
            Path.Route.Add(Mid-HalfRoute);
            Populate(Path,1,INDEX_NONE);
            auto& W=Walkers[Path.People[0]];
            W.Appearance=Profile; W.Jogging=true; W.Sign=1; W.Style=2; W.Height=1.04; W.Width=1.1;
            W.Dye=Profile==CitizenMotion::Minjun ? 0 : 2;
            W.Speed=296; W.Start=W.Along=Path.Route.Length*.5;
            W.Lane=0; W.Wait=6; W.Facing=FVector(-1.,-.5,0.).GetSafeNormal();
            W.LastPosition=Mid; W.LastPosition.Z=City->Ground(Mid);
        };
        if (Local) AddJogger(CitizenMotion::Minjun,City->Sites[1]+FVector(145,185,0),FVector(1130,0,0));
        if (Visitor) AddJogger(CitizenMotion::Visitor,City->Sites[1]+FVector(-9600,-4900,0),FVector(1010,505,0));
    }
}

void ABusanStreetLife::ReleaseDoor(int32 Id)
{
    auto& W=Walkers[Id];
    if (Doors.IsValidIndex(W.Door) && Doors[W.Door].Guest==Id) Doors[W.Door].Guest=INDEX_NONE;
    W.Door=INDEX_NONE; W.Into=0;
}

void ABusanStreetLife::SelectWalkers(const FVector& Player)
{
    constexpr int Limits[]={104,184,280};
    constexpr double Range[]={12800,18000,23800};
    const int Q=City->Progress->Graphics;
    TArray<int> Selected,Candidates;
    for (int Id:Residents)
        if (FVector::Dist(Paths[Walkers[Id].Path].Route.Center,Player)<Range[Q]+1600) Selected.Add(Id);
    const FIntPoint Key(FMath::FloorToInt(Player.X/11200),FMath::FloorToInt(Player.Y/11200));
    for (int X=-3; X<=3; ++X) for (int Y=-3; Y<=3; ++Y)
        if (const auto* Cell=WalkCells.Find(Key+FIntPoint(X,Y)))
            for (int Id:*Cell)
                if (FVector::Dist(Paths[Id].Route.Center,Player)<Range[Q]+Paths[Id].Route.Length*.51) Candidates.Add(Id);
    Candidates.Sort([&](int A,int B){return FVector::DistSquared(Paths[A].Route.Center,Player)<FVector::DistSquared(Paths[B].Route.Center,Player);});
    VisibleDoors.Reset();
    for (int Id:Candidates)
    {
        auto& Path=Paths[Id];
        if (Selected.Num()+Path.People.Num()>Limits[Q]) continue;
        Selected.Append(Path.People); VisibleDoors.Append(Path.Doors);
        const int First=Path.People[0];
        auto& W=Walkers[First];
        if (!Nearby.Contains(First) && W.Health==100 && !Path.Doors.IsEmpty() && W.Visit==FWalker::Street)
        {
            const int Door=Path.Doors[WalkRandom.RandRange(0,Path.Doors.Num()-1)];
            auto& D=Doors[Door];
            if (D.Guest==INDEX_NONE && City->RoofLimit(D.Lot)>=D.Threshold.Z+470)
            {
                D.Guest=First; W.Door=Door; W.Visit=FWalker::Inside; W.Along=D.Along; W.Into=1;
                W.Wait=Clock+WalkRandom.FRandRange(.85,5.7);
            }
        }
        if (Selected.Num()>=Limits[Q]) break;
    }
    for (int Id:Nearby)
        if (Walkers[Id].Door!=INDEX_NONE && !Selected.Contains(Id))
        {
            auto& D=Doors[Walkers[Id].Door]; D.Hold=D.Open=0; ReleaseDoor(Id); Walkers[Id].Visit=FWalker::Street;
        }
    Nearby=MoveTemp(Selected); LastQuality=Q; LastSelection=Player; SelectAt=Clock+1.25;
}

void ABusanStreetLife::StepWalker(int32 Id,float Dt,FVector Player)
{
    auto& W=Walkers[Id]; const auto& Path=Paths[W.Path]; const auto& R=Path.Route;
    if (W.Health<=0 || W.DownUntil>Clock || W.Visit==FWalker::Sheltered) { W.Stride=0; return; }
    const bool Running=W.PanicUntil>Clock;
    const bool Talking=!Running && City->Talking && Id==City->Partner;
    FVector Dir;
    auto LanePoint=[&]()
    {
        FVector P=R.Sample(W.Along,Dir);
        P+=FVector::CrossProduct(FVector::UpVector,Dir)*W.Lane; P.Z=City->Ground(P); return P;
    };
    const FVector Previous=W.LastPosition;
    if (W.Door!=INDEX_NONE)
    {
        auto& D=Doors[W.Door];
        if (City->RoofLimit(D.Lot)<D.Threshold.Z+470)
        {
            if (W.Visit==FWalker::Inside) { W.Visit=FWalker::Sheltered; ReleaseDoor(Id); return; }
            W.Visit=FWalker::Exit; W.PanicUntil=Clock+5;
        }
        if (W.Visit==FWalker::Inside)
        {
            if (W.Wait-Clock<.56) D.Hold=.64;
            if (Clock<W.Wait) return;
            W.Visit=FWalker::Exit; W.Sign=WalkRandom.FRand()<.5 ? 1 : -1; ++Exits;
        }
        const bool In=W.Visit==FWalker::Enter;
        W.Into=FMath::Clamp(W.Into+(In?1.:-1.)*Dt*(Running?324.:W.Speed)/(D.Travel+32),0.,1.);
        W.LastPosition=FMath::Lerp(LanePoint(),D.Threshold-D.Normal*32.,W.Into);
        const double Left=(1.-W.Into)*(D.Travel+32.);
        if (Left<196) D.Hold=.68;
        W.LastPosition.Z=FMath::Lerp(double(D.Threshold.Z+12.5),City->Ground(W.LastPosition),FMath::SmoothStep(82.,142.,Left));
        if (In && W.Into>=1) { W.Visit=FWalker::Inside; W.Wait=Clock+WalkRandom.FRandRange(4.2,12.); ++Entries; }
        else if (!In && W.Into<=0) { ReleaseDoor(Id); W.Visit=FWalker::Street; W.NextVisit=Clock+WalkRandom.FRandRange(6,13); }
    }
    else if (Talking || (W.Client>=0 && !Running))
    {
        if (!Talking)
        {
            W.Along=FMath::FInterpConstantTo(W.Along,R.Length*.5,double(Dt),W.Speed);
            W.Lane=FMath::FInterpConstantTo(W.Lane,0.,double(Dt),100.); W.LastPosition=LanePoint();
        }
        const FVector Face=Player-W.LastPosition;
        if (Face.SizeSquared2D()>900 && Face.SizeSquared2D()<360000) W.Facing=Face.GetSafeNormal2D();
    }
    else if (Running || Clock>=W.Wait)
    {
        double Speed=Running && W.Jogging ? 442. : W.Speed+(Running?292:0);
        for (int Other:Path.People)
        {
            const auto& O=Walkers[Other];
            if (Other==Id || O.Sign!=W.Sign || O.Visit!=FWalker::Street || O.Health<=0) continue;
            const double Gap=(O.Along-W.Along)*W.Sign;
            if (Gap>0 && Gap<135) Speed=FMath::Min(Speed,(O.Speed+(Running?292:0))*FMath::Clamp((Gap-43.)/100.,0.,1.));
        }
        const double Last=W.Along;
        W.Along=FMath::Clamp(Last+Dt*Speed*W.Sign,0.,R.Length);
        if (Last==W.Along && Speed>2 && (!Running || W.Jogging))
        {
            if (!Running) W.Wait=Clock+(W.Jogging ? 6. : .52+.14*W.Dye);
            W.Sign=-W.Sign;
        }
        R.Sample(W.Along,Dir);
        double Lane=W.Sign*(30.2+4.6*FMath::Sin(W.Along*.0045+W.Dye));
        const FVector Side=FVector::CrossProduct(FVector::UpVector,Dir);
        if (FVector::DistSquared2D(Player,Previous)<62500)
        {
            const double Across=FVector::DotProduct(Player-Previous,Side)+W.Lane;
            if (FMath::Abs(Across-Lane)<78) Lane=FMath::Clamp(Across+(Lane>=Across?87.:-87.),-56.,56.);
        }
        W.Lane=FMath::FInterpConstantTo(W.Lane,Lane,double(Dt),123.);
        W.LastPosition=LanePoint();
        if (!Running && Clock>=W.NextVisit) for (int Door:Path.Doors)
        {
            auto& D=Doors[Door];
            if ((D.Along-Last)*W.Sign<0 || (D.Along-W.Along)*W.Sign>0 || D.Guest!=INDEX_NONE ||
                City->RoofLimit(D.Lot)<D.Threshold.Z+470 || WalkRandom.FRand()>(D.Shop?.51:.39)) continue;
            D.Guest=Id; W.Door=Door; W.Visit=FWalker::Enter; W.Along=D.Along; W.Into=0; break;
        }
    }
    const FVector Motion=W.LastPosition-Previous;
    if (Motion.SizeSquared2D()>.001) W.Facing=Motion.GetSafeNormal2D();
    W.Stride=FMath::FInterpTo(W.Stride,Motion.SizeSquared2D()>.001 ? (Running ? 2. : 1.) : 0.,double(Dt),8.);
    W.Phase+=Dt*(Talking ? 1. : Running ? 11.8 : 6.4);
}

void ABusanStreetLife::MoveWalkers(float Dt,FVector Player)
{
    bool Seen[CitizenMotion::ProfileCount]={};
    TArray<FTransform> Draw[7],Portal[2],Shadows; TArray<int> Drawn[7];
    for (int Id:Nearby)
    {
        auto& W=Walkers[Id];
        const FVector Previous=W.LastPosition;
        StepWalker(Id,Dt,Player);
        if (W.Visit==FWalker::Inside || W.Visit==FWalker::Sheltered) continue;
        const int Style=FVector::DistSquared(W.LastPosition,Player)>5500.*5500 ? 6 : W.Style;
        FVector P=W.LastPosition; FRotator R=W.Facing.Rotation();
        if (W.Health<=0 || W.DownUntil>Clock) { P=W.Rest; R=W.FallFacing.Rotation(); }
        bool Detailed=false;
        if (W.Appearance!=INDEX_NONE && W.Health>0 && W.DownUntil<=Clock)
        {
            auto& Citizen=Featured[W.Appearance];
            // Hysteresis prevents repeated hand-offs while hovering near the boundary.
            if (FVector::DistSquared(P,Player)<FMath::Square(Citizen.Visible?4100.:3600.))
            {
                const double Speed=FVector::Dist2D(P,Previous)/FMath::Max(.0001f,Dt);
                int Action=CitizenMotion::Photo;
                if (W.PanicUntil>Clock)
                {
                    // Joggers reverse at the ends of their routes. A quest giver
                    // stops there until the area is safe enough to walk back.
                    Action=Speed<2 && !W.Jogging ? CitizenMotion::TakeCover : CitizenMotion::Flee;
                }
                else if (City->Talking && City->Partner==Id) Action=CitizenMotion::Talk;
                else if (Speed>2) Action=Speed>210 ? CitizenMotion::Run : CitizenMotion::Walk;
                else if (W.Jogging)
                {
                    // Alternate the two six-second rests. Do not pull a prop
                    // out for the brief pause just after closing a conversation.
                    if (Citizen.Current==CitizenMotion::Talk && W.Wait-Clock<.5) Action=CitizenMotion::Talk;
                    else Action=W.Sign>0 ? CitizenMotion::Drink : CitizenMotion::Video;
                }
                else if (int(Clock/6.)%2) Action=CitizenMotion::Video;
                Citizen.Move(P+FVector(0,0,.35),R,Action,Speed,Dt);
                Seen[W.Appearance]=true;
                Detailed=true;
            }
        }
        if (!Detailed)
        {
            Drawn[Style].Add(Id);
            Draw[Style].Emplace(R,P,FVector(W.Height,W.Height*W.Width,W.Height));
        }
        if (FVector::DistSquared(P,Player)<FMath::Square(11000.))
        {
            const double Fallen=W.Health<=0 ? 1. : FMath::Clamp((W.DownUntil-Clock)/1.14,0.,1.);
            Shadows.Emplace(R,P+FVector(0,0,1.8),FVector(.61+1.3*Fallen,.72,1.));
        }
    }
    bool AnyVisible=false;
    for (int I=0;I<Featured.Num();++I)
    {
        if (!Seen[I]) Featured[I].Hide();
        else AnyVisible=true;
    }
    if (ShoreBounce)
    {
        const int Hour=City->Progress->Hour;
        ShoreBounce->SetVisibility(AnyVisible && Hour!=2);
        ShoreBounce->SetIntensity(Hour==0 ? 1780.f : 875.f);
    }
    for (int Id:VisibleDoors)
    {
        auto& D=Doors[Id];
        if (City->RoofLimit(D.Lot)<D.Threshold.Z+470) continue;
        const bool Opening=D.Open==0 && D.Hold>0;
        D.Hold=FMath::Max(0.,D.Hold-Dt); D.Open=FMath::FInterpConstantTo(D.Open,D.Hold>0?1.:0.,double(Dt),2.64);
        if (Opening) City->StreetSound(TEXT("slide"),D.Threshold,.43);
        const FQuat Q=(-D.Normal).Rotation().Quaternion();
        Portal[0].Emplace(Q,D.Threshold);
        const FVector Side=Q.GetRightVector()*(37.5+D.Open*69.);
        for (double Sign:{-1.,1.}) Portal[1].Emplace(Q,D.Threshold+D.Normal*41.9+Side*Sign);
    }
    auto Update=[](UInstancedStaticMeshComponent* C,const TArray<FTransform>& Transforms)
    {
        if (Transforms.Num()!=C->GetInstanceCount()) { C->ClearInstances(); C->AddInstances(Transforms,false,false,false); }
        // UE 5.9 uploads changed instances without recreating the entire scene proxy.
        else if (!Transforms.IsEmpty()) C->BatchUpdateInstancesTransforms(0,Transforms,false,false,true);
    };
    for (int I=0; I<7; ++I)
    {
        auto* C=People[I].Get(); Update(C,Draw[I]);
        for (int J=0; J<Drawn[I].Num(); ++J)
        {
            const int Id=Drawn[I][J]; const auto& W=Walkers[Id];
            int Row=0;
            if (W.FellAt>=0 && (W.Health<=0 || W.DownUntil>Clock))
            {
                const double Left=W.DownUntil-Clock;
                const int Frame=(W.Health<=0 || Left>1.14) ? FMath::Clamp(FMath::FloorToInt32((Clock-W.FellAt)*24),0,41) :
                    42+FMath::RoundToInt32(29*(1.-FMath::Clamp(Left/1.14,0.,1.)));
                Row=1+W.FallClip*72+Frame;
            }
            const float Channels[]={float(W.Phase),float(W.Stride),float(City->Talking && City->Partner==Id),float(W.Dye),float(Row)};
            C->SetCustomData(J,MakeArrayView(Channels));
        }
    }
    for (int I=0; I<2; ++I) Update(DoorMeshes[I],Portal[I]);
    Update(FootShadows,Shadows);
}
