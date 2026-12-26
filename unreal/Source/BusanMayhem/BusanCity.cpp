#include "BusanCity.h"
#include "BusanBenchmark.h"
#include "BusanCitizenSample.h"
#include "Components/BoxComponent.h"
#include "Components/AudioComponent.h"
#include "BusanStreetLife.h"
#include "BusanDetails.h"
#include "Components/DirectionalLightComponent.h"
#include "Components/ExponentialHeightFogComponent.h"
#include "Components/PostProcessComponent.h"
#include "Components/SkyAtmosphereComponent.h"
#include "Components/SkyLightComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Components/InstancedStaticMeshComponent.h"
#include "Engine/StaticMesh.h"
#include "Engine/Engine.h"
#include "Engine/World.h"
#include "GameFramework/GameUserSettings.h"
#include "Kismet/GameplayStatics.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Misc/FileHelper.h"
#include "Misc/CommandLine.h"
#include "Misc/Paths.h"
#include "HAL/PlatformMisc.h"
#include "HAL/IConsoleManager.h"
#include "ProceduralMeshComponent.h"
#include "Sound/SoundBase.h"
#include "TimerManager.h"


ABusanCity::ABusanCity()
{
    RootComponent = CreateDefaultSubobject<USceneComponent>(TEXT("City"));
    RootComponent->SetMobility(EComponentMobility::Static);
    Details=CreateDefaultSubobject<UBusanDetails>(TEXT("ArchitecturalDetails"));
    Sun = CreateDefaultSubobject<UDirectionalLightComponent>(TEXT("Sun"));
    Sun->SetupAttachment(RootComponent);
    Sun->SetMobility(EComponentMobility::Movable);
    Sun->SetAtmosphereSunLight(true);
    Sun->DynamicShadowDistanceMovableLight = 18000;
    Sun->DynamicShadowCascades = 3;
    Sky = CreateDefaultSubobject<USkyLightComponent>(TEXT("SkyLight"));
    Sky->SetupAttachment(RootComponent);
    Sky->SetMobility(EComponentMobility::Movable);
    Sky->bLowerHemisphereIsBlack = false;
    auto* Atmosphere = CreateDefaultSubobject<USkyAtmosphereComponent>(TEXT("Atmosphere"));
    Atmosphere->SetupAttachment(RootComponent);
    auto* Fog = CreateDefaultSubobject<UExponentialHeightFogComponent>(TEXT("CoastalHaze"));
    Fog->SetupAttachment(RootComponent);
    Fog->SetFogDensity(.0024f);
    Fog->SetFogHeightFalloff(.18f);
    Fog->SetStartDistance(6500);
    Fog->SetFogMaxOpacity(.46f);
    Fog->SetFogCutoffDistance(800000.f);
    auto* Exposure=CreateDefaultSubobject<UPostProcessComponent>(TEXT("CoastalExposure"));
    Exposure->SetupAttachment(RootComponent);
    Exposure->bUnbound=true;
    Exposure->Settings.bOverride_AutoExposureMethod=true;
    Exposure->Settings.AutoExposureMethod=AEM_Manual;
    Exposure->Settings.bOverride_AutoExposureApplyPhysicalCameraExposure=true;
    Exposure->Settings.AutoExposureApplyPhysicalCameraExposure=false;
    Exposure->Settings.bOverride_AutoExposureBias=true;
}

void ABusanCity::BeginPlay()
{
    Super::BeginPlay();
    const bool CharacterStudy=GetWorld()->GetAuthGameMode<ABusanCitizenSampleMode>()!=nullptr;
    IsBenchmark=ABusanBenchmark::Requested() || CharacterStudy;
    UBusanProgress* Existing=IsBenchmark?nullptr:Cast<UBusanProgress>(UGameplayStatics::LoadGameFromSlot(TEXT("Busan113"),0));
    const FString Original=IsBenchmark?FString():FPaths::Combine(FPlatformMisc::GetEnvironmentVariable(TEXT("APPDATA")),
        TEXT("Godot/app_userdata/Busan Mayhem/settings.cfg"));
    TOptional<bool> Window;
    Progress=LoadProfile(Existing,Original,Window);
    if (Window.IsSet() && !FPaths::FileExists(GGameUserSettingsIni))
    {
        auto* Settings=GEngine->GetGameUserSettings();
        Settings->SetFullscreenMode(Window.GetValue()?EWindowMode::WindowedFullscreen:EWindowMode::Windowed);
        Settings->ApplyResolutionSettings(true); Settings->ConfirmVideoMode(); Settings->SaveSettings();
    }
    if (Progress->Quests.Num() != 4) Progress->Quests.Init(-1,4);
    Progress->Hour = FMath::Clamp(Progress->Hour,0,2);
    int32 Preset=Progress->Graphics;
    if (CharacterStudy) { Progress->Hour=0; Preset=2; }
    if (IsBenchmark) FParse::Value(FCommandLine::Get(),TEXT("BusanQuality="),Preset);
    SetGraphics(Preset);
    TArray<uint8> Raw;
    if (FFileHelper::LoadFileToArray(Raw,*BusanMap::File(TEXT("elevation.bin"))) && Raw.Num()==561*431*4)
    {
        Heights.SetNumUninitialized(561*431);
        FMemory::Memcpy(Heights.GetData(),Raw.GetData(),Raw.Num());
    }
    const auto Profiles = BusanMap::ReadJson(TEXT("buildings.json"));
    if (Profiles && Profiles->Type == EJson::Array)
    {
        Lots.Add({0,0,0});
        for (const auto& Item : Profiles->AsArray())
        {
            const auto& V = Item->AsArray();
            Lots.Add({float(V[2]->AsNumber()*100),float(V[3]->AsNumber()*100),int32(V[4]->AsNumber())});
        }
    }
    if (auto* Base = LoadObject<UMaterialInterface>(nullptr,TEXT("/Game/Busan/Materials/M_Facade.M_Facade")))
        Facade = UMaterialInstanceDynamic::Create(Base,this);
    BusanMap::ReadTiles(Tiles);
    for (int32 I = 0; I < Tiles.Num(); ++I)
    {
        const auto& Tile = Tiles[I];
        StaticTiles.Add(nullptr);
        if (Tile.Model) continue;
        auto* Mesh = LoadObject<UStaticMesh>(nullptr,*Tile.AssetPath());
        if (!Mesh) continue;
        auto* C = NewObject<UStaticMeshComponent>(this);
        C->SetupAttachment(RootComponent);
        C->SetMobility(EComponentMobility::Static);
        C->SetRelativeLocation(Tile.Origin);
        C->SetStaticMesh(Mesh);
        C->SetCollisionProfileName(TEXT("BlockAll"));
        C->ComponentTags.Add(FName(*Tile.Material));
        if (Tile.Material == TEXT("Facade") && Facade) C->SetMaterial(0,Facade);
        if (Tile.Name.StartsWith(TEXT("H"))) C->SetCollisionEnabled(ECollisionEnabled::NoCollision);
        C->RegisterComponent();
        StaticTiles[I] = C;
        TileIndex.Add(C,I);
    }
    if (TileIndex.IsEmpty()) UE_LOG(LogTemp, Error, TEXT("Busan city meshes missing. Run Tools/build.ps1 first."));
    auto* Water = Shape(TEXT("Plane"),FVector(0,0,-165),FVector(22000,22000,1),FLinearColor(.025f,.13f,.17f));
    if (auto* Sea=LoadObject<UMaterialInterface>(nullptr,TEXT("/Game/Busan/Materials/M_Sea.M_Sea"))) Water->SetMaterial(0,Sea);
    Water->SetCastShadow(false);
    // The Godot ocean has a physical surface. Leave visibility and interaction traces alone.
    auto* Surface=NewObject<UBoxComponent>(this,TEXT("SwimSurface"));
    Surface->SetupAttachment(RootComponent);
    Surface->InitBoxExtent(FVector(215000,280000,100));
    Surface->SetRelativeLocation(FVector(0,0,-265));
    Surface->SetCollisionEnabled(ECollisionEnabled::QueryOnly);
    Surface->SetCollisionObjectType(ECC_WorldStatic);
    Surface->SetCollisionResponseToAllChannels(ECR_Ignore);
    Surface->SetCollisionResponseToChannel(ECC_Pawn,ECR_Block);
    Surface->SetCanEverAffectNavigation(false);
    Surface->ComponentTags.Add(TEXT("BusanWater"));
    Surface->RegisterComponent();
    if (auto* Mat=LoadObject<UMaterialInterface>(nullptr,TEXT("/Game/Busan/Materials/M_CoastalSky.M_CoastalSky")))
    {
        auto* Dome=NewObject<UStaticMeshComponent>(this,TEXT("CoastalSkyDome"));
        Dome->SetupAttachment(RootComponent);
        Dome->SetStaticMesh(LoadObject<UStaticMesh>(nullptr,TEXT("/Engine/BasicShapes/Sphere.Sphere")));
        Dome->SetRelativeScale3D(FVector(32000)); Dome->SetCollisionEnabled(ECollisionEnabled::NoCollision);
        Dome->SetCastShadow(false); Dome->SetCanEverAffectNavigation(false);
        SkyPanorama=UMaterialInstanceDynamic::Create(Mat,Dome); Dome->SetMaterial(0,SkyPanorama); Dome->RegisterComponent();
        FindComponentByClass<USkyAtmosphereComponent>()->SetVisibility(false);
        Sun->SetAtmosphereSunLight(false);
    }
    LoadGoals();
    ShowGoals();
    SetLight();
    Street=GetWorld()->SpawnActor<ABusanStreetLife>();
    if (Street) Street->Setup(this);
    Details->Setup(this);
    int32 Expected=0;
    for (const auto& Tile : Tiles) if (!Tile.Model) ++Expected;
    ReadyForPlay=Expected>0 && TileIndex.Num()==Expected && Lots.Num()>1 && Sites.Num()==4 &&
        Heights.Num()==561*431 && Facade!=nullptr && Street && Street->IsReady() && Details->IsReady();
    if (!Existing && !Original.IsEmpty() && FPaths::FileExists(Original)) Save();
}

UStaticMeshComponent* ABusanCity::Shape(FName Name, const FVector& P, const FVector& Size, const FLinearColor& Tint, float Glow)
{
    const FString Primitive = Name.ToString();
    auto* C = NewObject<UStaticMeshComponent>(this);
    C->SetupAttachment(RootComponent);
    C->SetStaticMesh(LoadObject<UStaticMesh>(nullptr,*(TEXT("/Engine/BasicShapes/")+Primitive+TEXT(".")+Primitive)));
    C->SetRelativeLocation(P);
    C->SetRelativeScale3D(Size); // Engine basic meshes are one metre across.
    C->SetCollisionEnabled(ECollisionEnabled::NoCollision);
    const FString Key=Tint.ToFColorSRGB().ToHex()+FString::SanitizeFloat(Glow);
    if (!Paints.Contains(Key))
    {
        auto* Base=LoadObject<UMaterialInterface>(nullptr,TEXT("/Game/Busan/Materials/M_Paint.M_Paint"));
        if (Base)
        {
            auto* M=UMaterialInstanceDynamic::Create(Base,this);
            M->SetVectorParameterValue(TEXT("Tint"),Tint);
            M->SetScalarParameterValue(TEXT("Glow"),Glow);
            Paints.Add(Key,M);
        }
    }
    if (const auto* Mat=Paints.Find(Key)) C->SetMaterial(0,*Mat);
    C->RegisterComponent();
    return C;
}

double ABusanCity::Ground(const FVector& P) const
{
    if (Heights.IsEmpty()) return 0;
    double X=FMath::Clamp(P.Y/1000.+280.,0.,559.99999), Y=FMath::Clamp(-P.X/1000.+215.,0.,429.99999);
    int32 K=int32(Y)*561+int32(X);
    return 100.*FMath::Lerp(FMath::Lerp(Heights[K],Heights[K+1],X-int32(X)),
        FMath::Lerp(Heights[K+561],Heights[K+562],X-int32(X)),Y-int32(Y));
}

void ABusanCity::SetLight()
{
    const int32 Hour=Progress->Hour;
    if (SkyPanorama) SkyPanorama->SetScalarParameterValue(TEXT("Hour"),Hour);
    // Match the radiance scale used by M_CoastalSky before the fixed ACES exposure.
    static const float SceneUnits[]={3200.f,1100.f,1.f};
    static const float Direct[]={1.86f,1.66f,.34f}, Ambient[]={.51f,.64f,.28f};
    static const FRotator Directions[]={FRotator(-38,-54,0),FRotator(-10,-66,0),FRotator(-16,122,0)};
    static const FColor Colors[]={FColor(255,242,221),FColor(255,186,132),FColor(146,179,255)};
    static const FColor Haze[]={FColor(166,197,223),FColor(210,157,144),FColor(52,76,119)};
    auto* Exposure=FindComponentByClass<UPostProcessComponent>();
    Exposure->Settings.AutoExposureBias=FMath::Log2(.93f/SceneUnits[Hour]);
    FindComponentByClass<UExponentialHeightFogComponent>()->SetFogInscatteringColor(FLinearColor(Haze[Hour])*SceneUnits[Hour]);
    Sun->SetWorldRotation(Directions[Hour]);
    Sun->SetLightColor(FLinearColor(Colors[Hour]));
    Sun->SetIntensity(PI*Direct[Hour]*SceneUnits[Hour]);
    Sky->SetIntensity(Ambient[Hour]);
    if (Facade) Facade->SetScalarParameterValue(TEXT("Night"),Hour==2 ? 1.f : Hour==1 ? .33f : 0.f);
    Sky->RecaptureSky();
}

void ABusanCity::ChangeHour()
{
    Progress->Hour=(Progress->Hour+1)%3;
    SetLight();
    ShowGoals();
    Save();
}

void ABusanCity::Save()
{
    if (!Progress || IsBenchmark || !ReadyForPlay) return;
    Progress->Best=FMath::Max(Progress->Best,Score);
    UGameplayStatics::SaveGameToSlot(Progress,TEXT("Busan113"),0);
}

void ABusanCity::SetGraphics(int32 Quality)
{
    auto* Settings=GEngine ? GEngine->GetGameUserSettings() : nullptr;
    if (!Settings || !Progress) return;
    const int32 Q=FMath::Clamp(Quality,0,2);
    Progress->Graphics=Q;
    Settings->SetViewDistanceQuality(Q==0 ? 1 : 2);
    Settings->SetTextureQuality(2);
    Settings->SetShadowQuality(Q==0 ? 1 : 2);
    Settings->SetPostProcessingQuality(Q==0 ? 1 : 2);
    Settings->SetGlobalIlluminationQuality(Q);
    Settings->SetReflectionQuality(Q==0 ? 1 : 2);
    Settings->SetAntiAliasingQuality(2);
    Settings->SetResolutionScaleValueEx(Q==0 ? 67.f : Q==1 ? 77.f : 88.f);
    Settings->ApplyNonResolutionSettings();
    Sun->DynamicShadowCascades=Q==2 ? 3 : 2;
    Sun->MarkRenderStateDirty();
    IConsoleManager::Get().FindConsoleVariable(TEXT("r.Shadow.MaxCSMResolution"))->Set(Q==2 ? 2048 : 1024,ECVF_SetByGameSetting);
}

USoundBase* ABusanCity::Sample(FName Key)
{
    if (!Sounds.Contains(Key))
    {
        const FString Asset=TEXT("S_")+Key.ToString();
        Sounds.Add(Key,LoadObject<USoundBase>(nullptr,*(TEXT("/Game/Busan/Audio/")+Asset+TEXT(".")+Asset)));
    }
    return Sounds.FindRef(Key).Get();
}

void ABusanCity::Sound(FName Key,float Volume)
{
    if (auto* S=Sample(Key)) UGameplayStatics::PlaySound2D(this,S,Volume*(Progress ? Progress->Volume/100.f : .55f));
}

void ABusanCity::Wind(float Speed)
{
    if (!GetWorld()->AllowAudioPlayback() || !GEngine->UseSound()) return;
    const float Gain=(.038f+Speed*.0047f)*Progress->Volume/100.f;
    if (!WindLoop) WindLoop=UGameplayStatics::SpawnSound2D(this,Sample(TEXT("wind")),FMath::Max(Gain,.0001f));
    if (WindLoop) WindLoop->SetVolumeMultiplier(Gain);
}

void ABusanCity::StreetSound(FName Key,FVector Position,float Volume)
{
    const auto* PC=GetWorld()->GetFirstPlayerController();
    FVector Eye; FRotator Facing;
    if (!PC) return;
    PC->GetPlayerViewPoint(Eye,Facing);
    const float Gain=FMath::Clamp(1.-FVector::Dist(Position,Eye)/1100.,0.,1.)*Volume*Progress->Volume/100.f;
    if (Gain>.001f) UGameplayStatics::PlaySoundAtLocation(this,Sample(Key),Position,Gain);
}

void ABusanCity::Flash(const FVector& From,const FVector& To,const FLinearColor& Color,float Width,float Seconds)
{
    if (From.Equals(To,1.)) return;
    auto* Beam=Shape(TEXT("Cylinder"),(From+To)*.5,FVector(Width,Width,FVector::Dist(From,To)/100),Color,3);
    Beam->SetWorldRotation(FRotationMatrix::MakeFromZ(To-From).Rotator());
    Beam->SetCastShadow(false);
    FTimerHandle Timer;
    TWeakObjectPtr<UStaticMeshComponent> Weak=Beam;
    GetWorldTimerManager().SetTimer(Timer,[Weak](){if (Weak.IsValid()) Weak->DestroyComponent();},Seconds,false);
}

void ABusanCity::Burst(const FVector& At,const FLinearColor& Color,float Size,float Seconds)
{
    auto* Orb=Shape(TEXT("Sphere"),At,FVector(Size),Color,3);
    Orb->SetCastShadow(false);
    FTimerHandle Timer;
    TWeakObjectPtr<UStaticMeshComponent> Weak=Orb;
    GetWorldTimerManager().SetTimer(Timer,[Weak](){if (Weak.IsValid()) Weak->DestroyComponent();},Seconds,false);
}

double ABusanCity::RoofLimit(int32 BuildingID) const
{
    const int32* Left=Remaining.Find(BuildingID);
    if (!Left || !Lots.IsValidIndex(BuildingID)) return DBL_MAX;
    if (*Left==0) return -DBL_MAX;
    const auto& Lot=Lots[BuildingID];
    return Lot.Base+Lot.Height*(*Left)/Lot.Floors;
}

void ABusanCity::Say(const FString& Text)
{
    Message=Text;
    MessageUntil=GetWorld()->GetTimeSeconds()+2.25;
}

FString ABusanCity::NearestRoad(FVector Position)
{
    auto Cell=[](FVector2D P){ return FIntPoint(FMath::FloorToInt(P.X/80),FMath::FloorToInt(P.Y/80)); };
    if (!RoadsLoaded)
    {
        RoadsLoaded=true;
        const auto Map=BusanMap::ReadJson(TEXT("streets.json"));
        if (Map && Map->Type==EJson::Object) for (const auto& Entry:Map->AsObject()->GetArrayField(TEXT("roads")))
        {
            const auto& Road=Entry->AsArray();
            if (Road.Num()<6 || Road[1]->AsNumber()<5.8 || Road[4]->AsString().IsEmpty()) continue;
            const FName Name(*Road[4]->AsString());
            const auto& Points=Road[5]->AsArray();
            double Along=0, Next=0;
            for (int I=2; I+1<Points.Num(); I+=2)
            {
                const FVector2D From(Points[I-2]->AsNumber(),Points[I-1]->AsNumber()),To(Points[I]->AsNumber(),Points[I+1]->AsNumber());
                const double Length=(To-From).Size();
                if (Length<.001) continue;
                for (; Next<Along+Length; Next+=24)
                {
                    const auto At=FMath::Lerp(From,To,(Next-Along)/Length);
                    RoadNames.FindOrAdd(Cell(At)).Add({At,Name});
                }
                Along+=Length;
            }
        }
    }
    const FVector2D At(Position.Y/100,-Position.X/100);
    const FIntPoint Center=Cell(At);
    FName Result; double Best=78.*78;
    for (int X=-1; X<=1; ++X) for (int Y=-1; Y<=1; ++Y)
        if (const auto* List=RoadNames.Find(Center+FIntPoint(X,Y))) for (const auto& Sample:*List)
        {
            const double Distance=(Sample.At-At).SizeSquared();
            if (Distance<Best) { Best=Distance; Result=Sample.Road; }
        }
    return Result.IsNone() ? FString() : Result.ToString();
}

void ABusanCity::DrawChanged(int32 Tile, const FBusanMesh& Source)
{
    auto* C=ChangedTiles.FindRef(Tile).Get();
    if (!C)
    {
        C=NewObject<UProceduralMeshComponent>(this);
        C->SetupAttachment(RootComponent);
        C->SetRelativeLocation(Tiles[Tile].Origin);
        C->SetCollisionProfileName(TEXT("BlockAll"));
        C->ComponentTags.Add(FName(*Tiles[Tile].Material));
        C->bUseComplexAsSimpleCollision=true;
        C->RegisterComponent();
        ChangedTiles.Add(Tile,C);
        TileIndex.Add(C,Tile);
    }
    TArray<FVector> Positions=Source.Positions;
    TArray<FLinearColor> Colors=Source.Colors;
    TArray<int32> Indices;
    Indices.Reserve(Source.Indices.Num());
    for (int32 I=0; I<Positions.Num(); ++I)
    {
        const int32 ID=Source.BuildingIDs[I];
        if (const auto* Floors=Remaining.Find(ID))
        {
            const auto& Lot=Lots[ID];
            Positions[I].Z=FMath::Min(Positions[I].Z,Lot.Base+Lot.Height*(*Floors)/Lot.Floors-Tiles[Tile].Origin.Z);
        }
        if (const auto* Mark=Scorches.Find(ID); Mark && FVector::DistSquared(Positions[I],*Mark)<FMath::Square(550.0))
            Colors[I].G=.02f;
    }
    for (int32 I=0; I<Source.Indices.Num(); I+=3)
    {
        const int32 ID=Source.BuildingIDs[Source.Indices[I]];
        const int32* Floors=Remaining.Find(ID);
        if (!Floors || *Floors>0) Indices.Append(&Source.Indices[I],3);
    }
    C->CreateMeshSection_LinearColor(0,Positions,Indices,Source.Normals,Source.UV,Colors,{},true,false);
    C->SetMaterial(0,Facade);
    StaticTiles[Tile]->SetVisibility(false);
    StaticTiles[Tile]->SetCollisionEnabled(ECollisionEnabled::NoCollision);
}

int32 ABusanCity::BuildingAt(const FHitResult& Hit)
{
    const int32* Found=TileIndex.Find(Hit.GetComponent());
    if (!Found || Tiles[*Found].Material!=TEXT("Facade")) return 0;
    const int32 Tile=*Found;
    FBusanMesh& Source=HitSources.FindOrAdd(Tile);
    if (Source.Positions.IsEmpty() && !Source.Load(Tiles[Tile].Name)) return 0;
    const FVector P=Hit.ImpactPoint-Tiles[Tile].Origin;
    int32 ID=0;
    double Best=DBL_MAX;
    for (int32 I=0; I<Source.Indices.Num(); I+=3)
    {
        const int32 BuildingID=Source.BuildingIDs[Source.Indices[I]];
        if (!BuildingID || !Lots.IsValidIndex(BuildingID)) continue;
        const auto& Lot=Lots[BuildingID];
        const int32* Floors=Remaining.Find(BuildingID);
        if (Floors && *Floors==0) continue;
        FVector Vert[3];
        for (int32 K=0; K<3; ++K)
        {
            Vert[K]=Source.Positions[Source.Indices[I+K]];
            if (Floors) Vert[K].Z=FMath::Min(Vert[K].Z,Lot.Base+Lot.Height*(*Floors)/Lot.Floors-Tiles[Tile].Origin.Z);
        }
        if (FVector::CrossProduct(Vert[1]-Vert[0],Vert[2]-Vert[0]).IsNearlyZero()) continue;
        const double D=FVector::DistSquared(P,FMath::ClosestPointOnTriangleToPoint(P,Vert[0],Vert[1],Vert[2]));
        if (D<Best) { ID=BuildingID; Best=D; }
    }
    return Best<=FMath::Square(80.0) ? ID : 0;
}

void ABusanCity::Impact(const FHitResult& Hit,int32 Power)
{
    const int32 ID=BuildingAt(Hit);
    if (!ID) return;
    const int32 Tile=TileIndex.FindChecked(Hit.GetComponent());
    const FBusanMesh& Source=HitSources.FindChecked(Tile);
    const FVector P=Hit.ImpactPoint-Tiles[Tile].Origin;
    const auto* Previous=Scorches.Find(ID);
    if (!Previous || FVector::DistSquared(P,*Previous)>FMath::Square(35.0))
    {
        Scorches.Add(ID,P);
        if (Marks.Num()>=72) { Marks[0]->DestroyComponent(); Marks.RemoveAt(0); }
        const int Count=++SurfaceMarks.FindOrAdd(ID);
        auto* S=Shape(TEXT("Sphere"),Hit.ImpactPoint+Hit.ImpactNormal*2,FVector(.9,.7,.035),FLinearColor(.034f,.027f,.024f));
        S->SetWorldRotation(FRotationMatrix::MakeFromZ(Hit.ImpactNormal).Rotator());
        S->SetCastShadow(false);
        Marks.Add(S);
        Scatter(Hit.ImpactPoint,Hit.ImpactNormal,HashCombine(ID,Count),false);
    }
    if (Power==0 || Power==2)
    {
        int32& Hits=Wear.FindOrAdd(ID);
        if (++Hits>=3 || Power==2)
        {
            Hits=0;
            int32& Left=Remaining.FindOrAdd(ID,Lots[ID].Floors);
            const int32 Lost=FMath::Min(Left,Power==2 ? FMath::Max(3,Left/4) : 1);
            Left-=Lost;
            LostBuildings+=double(Lost)/Lots[ID].Floors;
            if (Left==0 && Lost>0)
            {
                ++Destroyed;
                Scatter(FVector(Hit.ImpactPoint.X,Hit.ImpactPoint.Y,Lots[ID].Base),FVector::UpVector,ID,true);
            }
            LastGain=Lost*100; ScoredAt=GetWorld()->GetTimeSeconds(); Score+=LastGain;
            DrawChanged(Tile,Source);
            Details->Changed(ID);
        }
    }
}

void ABusanCity::RestoreCity()
{
    Save();
    for (const auto& Pair : ChangedTiles)
    {
        auto* C=StaticTiles[Pair.Key].Get();
        C->SetVisibility(true);
        C->SetCollisionEnabled(ECollisionEnabled::QueryAndPhysics);
        TileIndex.Remove(Pair.Value);
        Pair.Value->DestroyComponent();
    }
    ChangedTiles.Reset(); Remaining.Reset(); Wear.Reset(); Scorches.Reset(); SurfaceMarks.Reset();
    if (Ruins) Ruins->ClearInstances();
    for (UStaticMeshComponent* Piece:LooseChips) if (IsValid(Piece)) Piece->DestroyComponent();
    LooseChips.Reset();
    HitSources.Reset();
    if (Street) Street->ResetState();
    Details->Reset();
    for (UStaticMeshComponent* Mark : Marks) if (IsValid(Mark)) Mark->DestroyComponent();
    Marks.Reset();
    Score=0; Destroyed=0; LostBuildings=0; Talking=false; ReminderRead=false; AwardUntil=-1; ScoredAt=-10;
    ShowGoals();
    Say(TEXT("도시를 복구했습니다"));
}
