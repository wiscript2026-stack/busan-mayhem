#include "BusanPilotRig.h"
#include "BusanMap.h"
#include "Components/DecalComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/StaticMesh.h"
#include "GameFramework/Actor.h"
#include "Materials/MaterialInstanceDynamic.h"

namespace
{
    // Convert Godot's Y-X-Z rotation and metre-based joint offsets to Unreal axes.
    FRotator JointRotation(float X,float Y=0,float Z=0)
    {
        return FRotator(FMath::RadiansToDegrees(X),-FMath::RadiansToDegrees(Y),-FMath::RadiansToDegrees(Z));
    }
}

void UBusanPilotRig::Assemble(USceneComponent* Camera)
{
    Parts.SetNum(JointCount);
    auto Part=[&](int32 Index,const FString& Name,USceneComponent* Parent,FVector At=FVector::ZeroVector)
    {
        auto* Mesh=NewObject<UStaticMeshComponent>(GetOwner());
        Mesh->SetupAttachment(Parent);
        Mesh->SetRelativeLocation(At);
        Mesh->SetCollisionEnabled(ECollisionEnabled::NoCollision);
        Mesh->SetCanEverAffectNavigation(false);
        if (Parent==Camera || Index>=Jet) Mesh->SetCastShadow(false);
        const FString Asset=TEXT("Suit")+Name;
        Mesh->SetStaticMesh(LoadObject<UStaticMesh>(nullptr,*(TEXT("/Game/Busan/City/")+Asset+TEXT(".")+Asset)));
        Mesh->RegisterComponent();
        Parts[Index]=Mesh;
    };
    Part(Chest,TEXT("Chest"),this,FVector(0,0,96));
    Part(Head,TEXT("Head"),Parts[Chest],FVector(0,0,58.2));
    auto* JetMaterial=UMaterialInstanceDynamic::Create(LoadObject<UMaterialInterface>(nullptr,TEXT("/Game/Busan/Materials/M_Paint.M_Paint")),this);
    if (JetMaterial)
    {
        JetMaterial->SetVectorParameterValue(TEXT("Tint"),FLinearColor(.13f,.70f,1.f));
        JetMaterial->SetScalarParameterValue(TEXT("Glow"),3.f);
    }
    for (int I=0; I<2; ++I)
    {
        const TCHAR* Suffix=I==0 ? TEXT("L") : TEXT("R");
        const double S=I*2.-1.;
        Part(Shoulder+I,FString(TEXT("Shoulder"))+Suffix,Parts[Chest],FVector(0,25.7*S,43.4));
        Part(Forearm+I,FString(TEXT("Forearm"))+Suffix,Parts[Shoulder+I],FVector(0,0,-32));
        Part(Thigh+I,FString(TEXT("Thigh"))+Suffix,Parts[Chest],FVector(0,10.7*S,0));
        Part(Shin+I,FString(TEXT("Shin"))+Suffix,Parts[Thigh+I],FVector(0,0,-42.4));
        Part(Boot+I,FString(TEXT("Boot"))+Suffix,Parts[Shin+I],FVector(0,0,-41.4));
        Part(Glove+I,FString(TEXT("Glove"))+Suffix,Camera);
        Part(Jet+I,TEXT("Jet"),Parts[Chest]);
        if (JetMaterial) Parts[Jet+I]->SetMaterial(0,JetMaterial);
    }
    auto* Spot=LoadObject<UMaterialInterface>(nullptr,TEXT("/Game/Busan/Materials/M_ContactDecal.M_ContactDecal"));
    if (Spot) for (int I=0; I<7; ++I)
    {
        auto* Decal=NewObject<UDecalComponent>(GetOwner());
        Decal->SetupAttachment(this); Decal->SetDecalMaterial(Spot);
        Decal->DecalSize=I==6 ? FVector(10.5,50,74) : FVector(9,24,30);
        Decal->SetFadeScreenSize(.001f); Decal->SetVisibility(false); Decal->RegisterComponent();
        Contacts.Add(Decal);
    }
    SetView(false,true);
    Animate(0,0,FVector::ZeroVector,false,false,true);
}

bool UBusanPilotRig::Complete() const
{
    if (Parts.Num()!=JointCount || Contacts.Num()!=7) return false;
    for (const auto& Part:Parts) if (!Part || !Part->GetStaticMesh()) return false;
    return true;
}

FVector UBusanPilotRig::TorsoCenter() const
{
    const FVector Hip=Parts[Chest]->GetComponentLocation();
    const FVector Skull=Parts[Head]->GetComponentTransform().TransformPosition(FVector(0,0,12.5));
    return (Hip+Skull)*.5;
}

void UBusanPilotRig::ContactShadows(bool Grounded,bool Down,const FVector& Surface,const FVector& Normal)
{
    for (int I=0; I<Contacts.Num(); ++I)
    {
        auto* Spot=Contacts[I].Get();
        if (!ThirdView || !Grounded || (I>=2 && !Down)) { Spot->SetVisibility(false); continue; }
        const int Side=I%2;
        const FVector Joint=I<2 ? Parts[Boot+Side]->GetComponentTransform().TransformPosition(FVector(5.4,0,-5.8)) :
            I<4 ? Parts[Shin+Side]->GetComponentLocation() :
            I<6 ? HandLocation(Side,false) : Parts[Chest]->GetComponentTransform().TransformPosition(FVector(0,0,21));
        const float Height=FVector::DotProduct(Joint-Surface,Normal);
        const float Lift=I<2 ? 8.5f : I<4 ? 11.5f : I<6 ? 8.f : 25.f;
        const float Weight=1.f-FMath::SmoothStep(Lift,Lift+26.f,Height);
        Spot->SetVisibility(Weight>.01f);
        if (Weight<=.01f) continue;
        Spot->SetWorldLocationAndRotation(Joint-Normal*Height,(-Normal).Rotation());
        Spot->SetDecalColor(FLinearColor(1,1,1,Weight*(I==6?.52f:.68f)));
    }
}

void UBusanPilotRig::SetView(bool Third,bool Gloves)
{
    if (Parts.IsEmpty()) return;
    ThirdView=Third;
    if (Parts[Chest]->IsVisible()!=Third) Parts[Chest]->SetVisibility(Third,true);
    for (int I=0; I<2; ++I) Parts[Glove+I]->SetVisibility(!Third && Gloves);
}

float UBusanPilotRig::Extension() const
{
    return FMath::SmoothStep(.025f,.143f,Age)*(1-FMath::SmoothStep(.165f,.384f,Age));
}

FVector UBusanPilotRig::HandLocation(int32 Side,bool First) const
{
    if (Parts.IsEmpty()) return GetComponentLocation();
    const auto* Part=Parts[(First ? Glove : Forearm)+Side].Get();
    return Part->GetComponentTransform().TransformPosition(FVector(0,0,First ? -36.6 : -34.8));
}

void UBusanPilotRig::Animate(float Dt,float Pitch,FVector V,bool Flying,bool Swimming,bool Grounded)
{
    if (Parts.IsEmpty()) return;
    Clock+=Dt; Age+=Dt;
    Action=FMath::Max(0.f,Action-Dt*3.7f);
    V*=.01; // Forward, right, up in metres per second.
    const float Speed=V.Size2D(), Ease=1-FMath::Exp(-14*Dt), Bob=FMath::Sin(Clock*2.89f);
    Gait=FMath::Lerp(Gait,Grounded && !Swimming && !Flying ? FMath::Clamp(Speed/6,0.f,1.f) : 0.f,Ease);
    Phase+=Dt*FMath::Min(18.f,Speed*1.91f);
    Hover=FMath::Lerp(Hover,Flying ? 1.f : 0.f,Ease);
    Thrust=FMath::Lerp(Thrust,Flying ? FMath::SmoothStep(23.f,152.f,float(V.Size())) : 0.f,Ease);
    Lean=FMath::Lerp(Lean,Flying ? FMath::Clamp(float(V.X)/58,-.43f,1.f) : 0.f,Ease);
    const float Punch=Extension();
    const float Guard=FMath::SmoothStep(0.f,.08f,Age)*(1-FMath::SmoothStep(.26f,.43f,Age));
    const float Fall=!Flying && !Swimming && !Grounded ? FMath::SmoothStep(11.f,29.f,float(-V.Z)) : 0.f;
    const float Tilt=-.096f*Gait-.09f*Hover-Lean*(.45f+.47f*Thrust);
    const float Rise=Swimming ? .276f+.036f*Bob : .96f+Hover*(.028f+Bob*.037f)+Gait*(FMath::Abs(FMath::Cos(Phase))*.052f-.054f);
    Parts[Chest]->SetRelativeLocationAndRotation(FVector(0,0,Rise*100),
        JointRotation(Tilt-.24f*Fall-.22f*Punch,(Lead==1 ? .42f : -.42f)*Punch,-.143f*FMath::Clamp(float(V.Y)/51,-1.f,1.f)));
    Parts[Head]->SetRelativeRotation(JointRotation(FMath::Lerp(FMath::Clamp(Pitch*.59f-Tilt,-.45f,.86f),-.29f,Fall)));
    for (int I=0; I<2; ++I)
    {
        const float S=2.f*I-1, Wave=FMath::Sin(Phase)*S, Lift=FMath::Max(0.f,FMath::Cos(Phase)*S)*Gait;
        const float Air=!Grounded && !Flying ? .5f : 0.f;
        const float Swing=Wave*Gait*FMath::Clamp(float(V.X)/7,-1.f,1.f);
        const float SideStep=Wave*Gait*FMath::Clamp(float(V.Y)/7,-1.f,1.f);
        const float Curl=FMath::Sin(Clock*8.3f+S);
        float Hip=.68f*Swing+.18f*Lift+Hover*(.17f*S+.095f)+Air*(.55f+.37f*S)+Fall*(.13f+.19f*Curl);
        float ShoulderX=-.096f-.54f*Swing-.24f*Hover+(I==1 ? 1.39f*Action : 0.f)+Fall*(.61f-.21f*Curl);
        float ShoulderZ=S*(.118f+Hover*(.31f-.09f*Lean+.046f*Bob)+Fall*(.91f+.21f*Curl));
        float Elbow=.24f+.57f*Gait+.195f*Hover+(I==1 ? .13f*Action : 0.f)+Fall*.38f;
        if (Swimming)
        {
            ShoulderX=.45f+.69f*FMath::Sin(Clock*3.2f+S*1.57f); ShoulderZ=S*1.07f;
            Hip=-.54f+.28f*S*FMath::Sin(Clock*4);
        }
        const float Reach=I==Lead ? Punch : 0.f;
        Parts[Shoulder+I]->SetRelativeRotation(JointRotation(FMath::Lerp(ShoulderX,.49f+Reach*(1.23f+Pitch*.69f),Guard),0,
            FMath::Lerp(ShoulderZ,S*(.22f-.12f*Reach),Guard)));
        Parts[Forearm+I]->SetRelativeRotation(JointRotation(FMath::Lerp(Elbow,1.91f-1.8f*Reach,Guard)));
        Parts[Thigh+I]->SetRelativeRotation(JointRotation(Hip,0,.055f*S+SideStep*.42f));
        Parts[Shin+I]->SetRelativeRotation(JointRotation(-.65f*Lift-Hover*(.33f+.16f*S+.06f*Bob)-Air*.93f-Fall*(.16f+.21f*Curl)));
        Parts[Boot+I]->SetRelativeRotation(JointRotation(-.29f*Swing+.23f*Lift-.23f*Hover));
        const float GloveBob=FMath::Sin(Clock*3.1f+S)*.008f+Gait*.028f*FMath::Sin(Phase+S*1.57f);
        const FVector Knuckle=FMath::Lerp(BusanMap::FromMap(S*.392,-.244+GloveBob,-.56),BusanMap::FromMap(S*.044,-.042,-.883),Reach);
        const FVector Axis=BusanMap::FromMap(S*(.26+.26*Reach),-.80+.36*Reach,.47+.34*Reach).GetSafeNormal();
        const FQuat Twist(FVector::UpVector,-S*(.62f-.39f*Reach));
        Parts[Glove+I]->SetRelativeLocationAndRotation(Knuckle+Axis*36.6,FQuat::FindBetweenNormals(FVector::UpVector,Axis)*Twist);
        Parts[Jet+I]->SetVisibility(ThirdView && Flying);
        if (ThirdView && Flying)
        {
            const float Length=(.252f+.227f*FMath::Abs(Lean)+.75f*Thrust)*(.98f+.09f*FMath::Sin(Clock*33+S));
            const FRotator Angle=JointRotation(-.33f);
            Parts[Jet+I]->SetRelativeLocationAndRotation(BusanMap::FromMap(S*.159,.104,.199)+Angle.RotateVector(FVector(0,0,-50*Length)),Angle);
            Parts[Jet+I]->SetRelativeScale3D(FVector(1,1,Length));
        }
    }
}
