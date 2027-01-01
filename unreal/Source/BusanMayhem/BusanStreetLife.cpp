#include "BusanStreetLife.h"
#include "BusanCity.h"
#include "BusanDetails.h"
#include "BusanPlayer.h"
#include "Algo/BinarySearch.h"
#include "Components/HierarchicalInstancedStaticMeshComponent.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"
#include "Misc/FileHelper.h"
#include "Serialization/MemoryReader.h"

ABusanStreetLife::ABusanStreetLife()
{
    RootComponent=CreateDefaultSubobject<USceneComponent>(TEXT("Streets"));
    RootComponent->SetMobility(EComponentMobility::Static);
    PrimaryActorTick.bCanEverTick=true;
    PrimaryActorTick.TickGroup=TG_PostPhysics;
}

void ABusanStreetLife::FRoute::Add(FVector P)
{
    if (!Points.IsEmpty())
    {
        const double D=FVector::Dist(Points.Last(),P);
        if (D<1.) return;
        Length+=D;
    }
    Stops.Add(Length);
    Points.Add(P);
}

FVector ABusanStreetLife::FRoute::Sample(double Distance,FVector& Direction) const
{
    if (Points.Num()<2) { Direction=FVector::ForwardVector; return Center; }
    const int32 B=FMath::Clamp(Algo::UpperBound(Stops,Distance),1,Points.Num()-1);
    const int32 A=B-1;
    Direction=(Points[B]-Points[A]).GetSafeNormal();
    return FMath::Lerp(Points[A],Points[B],FMath::Clamp((Distance-Stops[A])/(Stops[B]-Stops[A]),0.,1.));
}

UInstancedStaticMeshComponent* ABusanStreetLife::Batch(const FString& Model,bool Static)
{
    UInstancedStaticMeshComponent* C=Static ?
        static_cast<UInstancedStaticMeshComponent*>(NewObject<UHierarchicalInstancedStaticMeshComponent>(this)) :
        NewObject<UInstancedStaticMeshComponent>(this);
    C->SetupAttachment(RootComponent);
    C->SetMobility(Static ? EComponentMobility::Static : EComponentMobility::Movable);
    C->SetCollisionEnabled(ECollisionEnabled::NoCollision);
    C->SetCanEverAffectNavigation(false);
    C->SetStaticMesh(LoadObject<UStaticMesh>(nullptr,*(TEXT("/Game/Busan/City/")+Model+TEXT(".")+Model)));
    ModelsReady &= C->GetStaticMesh()!=nullptr;
    C->SetNumCustomDataFloats(3);
    return C;
}

void ABusanStreetLife::Setup(ABusanCity* InCity)
{
    City=InCity;
    LoadScenery();
    LoadTraffic();
    LoadWalkers();
    LoadShops();
}

void ABusanStreetLife::LoadScenery()
{
    TArray<uint8> Raw;
    if (!FFileHelper::LoadFileToArray(Raw,*BusanMap::File(TEXT("scenery.bin"))) || Raw.Num()<8) return;
    FMemoryReader Reader(Raw);
    uint32 Magic,Count;
    Reader << Magic << Count;
    if (Magic!=0x31494d42 || Count>10000) return;
    const TCHAR* Kinds[]={TEXT("Box"),TEXT("Cylinder"),TEXT("Tree"),TEXT("Parasol")};
    for (uint32 G=0; G<Count; ++G)
    {
        uint32 Kind,N; float X,Y;
        Reader << Kind << X << Y << N;
        if (Kind>=4 || Reader.TotalSize()-Reader.Tell()<int64(N)*51) return;
        auto* BatchMesh=Batch(Kinds[Kind],true);
        BatchMesh->SetRelativeLocation(FVector(X,Y,0));
        BatchMesh->SetCullDistances(0,Kind==2 ? 115000 : 85000);
        if (Kind==2) BatchMesh->SetWorldPositionOffsetDisableDistance(6500);
        TArray<FTransform> Transforms;
        TArray<FColor> Colors;
        Transforms.Reserve(N); Colors.Reserve(N);
        for (uint32 I=0; I<N; ++I)
        {
            float V[12]; uint8 RGB[3];
            Reader.Serialize(V,sizeof(V)); Reader.Serialize(RGB,3);
            const FVector P(V[0],V[1],V[2]), A(V[3],V[4],V[5]), B(V[6],V[7],V[8]), C(V[9],V[10],V[11]);
            FMatrix Matrix=FMatrix::Identity;
            Matrix.SetAxes(&A,&B,&C,&P);
            Transforms.Emplace(Matrix);
            Colors.Emplace(RGB[0],RGB[1],RGB[2],255);
        }
        BatchMesh->AddInstances(Transforms,false,false,false);
        for (int32 I=0; I<Colors.Num(); ++I)
        {
            const auto& Color=Colors[I];
            BatchMesh->SetCustomDataValue(I,0,Color.R/255.f,false);
            BatchMesh->SetCustomDataValue(I,1,Color.G/255.f,false);
            BatchMesh->SetCustomDataValue(I,2,Color.B/255.f,false);
        }
        BatchMesh->RegisterComponent();
    }
    SceneryReady=Count>0 && !Reader.IsError() && Reader.AtEnd();
}

void ABusanStreetLife::LoadTraffic()
{
    const auto Value=BusanMap::ReadJson(TEXT("traffic.json"));
    if (!Value) return;
    const auto Data=Value->AsObject();
    for (const auto& Item : Data->GetArrayField(TEXT("routes")))
    {
        auto& R=Roads.AddDefaulted_GetRef();
        for (const auto& P : Item->AsArray())
        {
            const auto& Pos=P->AsArray();
            R.Add(BusanMap::FromMap(Pos[0]->AsNumber(),Pos[1]->AsNumber(),Pos[2]->AsNumber()));
        }
    }
    for (const TCHAR* Name : {TEXT("Car"),TEXT("Bus"),TEXT("Boat")})
    {
        auto* C=Batch(Name,false); C->SetCullDistances(0,250000); Cars.Add(C);
    }
    for (const auto& Item : Data->GetArrayField(TEXT("vehicles")))
    {
        const auto& V=Item->AsArray();
        const FString Name=V[0]->AsString();
        const int32 Model=Name==TEXT("Car") ? 0 : Name==TEXT("Bus") ? 1 : 2;
        auto* C=Cars[Model].Get();
        const int32 Slot=C->AddInstance(FTransform::Identity);
        for (int32 K=0; K<3; ++K) C->SetCustomDataValue(Slot,K,.38f+.62f*V[6+K]->AsNumber(),false);
        Vehicles.Add({int32(V[1]->AsNumber()),Model,Slot,V[2]->AsNumber()*100,V[3]->AsNumber()*100,
            V[4]->AsNumber()*100,V[5]->AsBool()});
    }
    for (UInstancedStaticMeshComponent* C : Cars) C->RegisterComponent();
}


void ABusanStreetLife::MoveTraffic(ABusanPlayer& Player,float Dt)
{
    TArray<FTransform> Draw[3];
    for (auto& V : Vehicles)
    {
        const auto& R=Roads[V.Route];
        if (R.Length<1) { Draw[V.Model].Add(FTransform::Identity); continue; }
        double D=FMath::Fmod(V.Start+Clock*V.Speed,R.Length);
        if (D<0) D+=R.Length;
        FVector Dir;
        FVector P=R.Sample(D,Dir);
        // Average both sides of a bend just as Curve3D.sample_baked does in the source.
        FVector Unused;
        const FVector Tangent=R.Sample(FMath::Min(R.Length,D+36),Unused)-R.Sample(FMath::Max(0.,D-36),Unused);
        Dir=Tangent.GetSafeNormal(UE_SMALL_NUMBER,Dir)*FMath::Sign(V.Speed);
        P+=FVector::CrossProduct(FVector::UpVector,Dir).GetSafeNormal()*V.Lane;
        if (!V.Bridge && V.Model!=2) P.Z=FMath::Max(0.,City->Ground(P));
        static const FVector Sizes[]={FVector(433,200,162),FVector(840,200,290),FVector(1000,350,254)};
        const FVector Size=Sizes[V.Model];
        P.Z+=2.7;
        const FVector Center=P+FVector(0,0,Size.Z*.5);
        V.Frame=Dir.Rotation().Quaternion();
        const FQuat MeshRotation=V.Frame*FRotator(0,-90,0).Quaternion();
        Draw[V.Model].Emplace(MeshRotation,V.Model==2 ? Center : P,FVector::OneVector);
        if (V.Positioned && Player.Health>0 && Player.Page=="game") VehicleContact(Player,V,Center,Size,Dt);
        V.Position=Center; V.Positioned=true;
    }
    for (int32 I=0; I<Cars.Num(); ++I)
        if (!Draw[I].IsEmpty()) Cars[I]->BatchUpdateInstancesTransforms(0,Draw[I],false,false,true);
}


void ABusanStreetLife::Tick(float Dt)
{
    Super::Tick(Dt);
    auto* PC=GetWorld()->GetFirstPlayerController();
    auto* P=PC ? Cast<ABusanPlayer>(PC->GetPawn()) : nullptr;
    if (!City || !P) return;
    Clock+=Dt;
    City->Details->Update(P->GetActorLocation(),Clock);
    const bool Refresh=Clock>=SelectAt || LastQuality!=City->Progress->Graphics ||
        FVector::DistSquared(LastSelection,P->GetActorLocation())>FMath::Square(1500.);
    if (Refresh)
        SelectWalkers(P->GetActorLocation());
    MoveTraffic(*P,Dt); MoveWalkers(Dt,P->GetActorLocation()); UpdateShops(P->GetActorLocation(),Refresh);
    if (ReportAt>0 && Clock>=ReportAt) { ReportAt=-1; AlertUntil=Clock+18; City->Say(TEXT("시민 신고 접수")); }
}

bool ABusanStreetLife::Punch(const FVector& From,const FVector& To)
{
    int32 Closest=INDEX_NONE;
    double First=1.;
    const FVector Reach=To-From;
    for (int32 Id : Nearby)
    {
        const auto& W=Walkers[Id];
        if (W.Health<=0 || W.Visit==FWalker::Inside || W.Visit==FWalker::Sheltered) continue;
        FVector OnReach,OnBody;
        FMath::SegmentDistToSegmentSafe(From,To,W.LastPosition+FVector(0,0,32),W.LastPosition+FVector(0,0,141),OnReach,OnBody);
        const double T=FVector::DotProduct(OnBody-From,Reach)/FMath::Max(Reach.SizeSquared(),1.);
        if (T>=0 && T<=First && FVector::DistSquared(OnReach,OnBody)<=FMath::Square(27.))
        { Closest=Id; First=T; }
    }
    if (Closest==INDEX_NONE) return false;
    auto& W=Walkers[Closest];
    if (W.DownUntil<=Clock) W.Rest=W.LastPosition;
    W.Health=FMath::Max(0.f,W.Health-10);
    Disturb(W.LastPosition,0,0);
    return true;
}

bool ABusanStreetLife::Disturb(const FVector& P,float Radius,float Damage)
{
    bool Witness=false;
    bool Contact=false;
    for (int32 ID : Nearby)
    {
        auto& W=Walkers[ID];
        if (W.Health<=0 || W.Visit==FWalker::Inside || W.Visit==FWalker::Sheltered) continue;
        const double D=FVector::Dist(W.LastPosition+FVector(0,0,86),P);
        if (D<Radius)
        {
            Contact=true;
            W.Health=FMath::Max(0.f,W.Health-float(Damage*(1.-D/Radius)));
            if (W.DownUntil<=Clock) W.Rest=W.LastPosition;
            if (Damage>=12)
            {
                ReleaseDoor(ID); W.Visit=FWalker::Street;
                const FVector Away=(W.LastPosition-P).GetSafeNormal2D(UE_SMALL_NUMBER,W.Facing);
                const FVector Side=FVector::CrossProduct(FVector::UpVector,W.Facing);
                const double Angle=FMath::Atan2(FVector::DotProduct(Away,Side),FVector::DotProduct(Away,W.Facing));
                W.FallClip=(FMath::RoundToInt32(Angle/(UE_PI*.25))+8)%8+(Damage>=80 ? 8:0);
                W.FallFacing=W.Facing; W.FellAt=Clock;
                W.DownUntil=Clock+2.19+.47*FMath::Clamp(double(Damage)/125.,0.,1.)+.022*W.Dye;
            }
        }
        if (D<11000)
        {
            FVector Dir; Paths[W.Path].Route.Sample(W.Along,Dir);
            W.Sign=FVector::DotProduct(Dir,W.LastPosition-P)>=0?1.:-1.;
            W.PanicUntil=Clock+6; if (D>=Radius) Witness=true;
        }
    }
    if (Witness && ReportAt<0 && Clock>=AlertUntil) ReportAt=Clock+1.8;
    return Contact;
}

FString ABusanStreetLife::AlertText() const
{
    if (ReportAt>0) return TEXT("목격자 신고 중");
    if (AlertUntil>Clock) return TEXT("신고 접수");
    return FString();
}

void ABusanStreetLife::ResetState()
{
    for (auto& W : Walkers)
    {
        W.Health=100; W.DownUntil=W.PanicUntil=W.Wait=W.NextVisit=W.Into=0; W.FellAt=-1;
        W.Door=INDEX_NONE; W.Visit=FWalker::Street; W.Along=W.Start; W.Lane=0;
        W.LastPosition=Paths[W.Path].Route.Sample(W.Along,W.Facing); W.LastPosition.Z=City->Ground(W.LastPosition);
        if (W.Jogging) { W.Wait=6; W.Sign=1; W.Facing=FVector(-1.,-.5,0.).GetSafeNormal(); }
    }
    for (auto& D:Doors) { D.Open=D.Hold=0; D.Guest=INDEX_NONE; }
    Entries=Exits=0; LastQuality=LightQuality=-1; Nearby.Reset();
    City->CloseDialogue();
    for (auto& V : Vehicles) { V.LastTouch=-100; V.Positioned=false; V.Face=FVector::ZeroVector; }
    Clock=0; SelectAt=0; ReportAt=-1; AlertUntil=-1;
}
