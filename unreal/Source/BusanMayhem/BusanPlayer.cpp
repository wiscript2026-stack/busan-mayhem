#include "BusanPlayer.h"
#include "BusanPilotRig.h"
#include "BusanBenchmark.h"
#include "BusanCity.h"
#include "BusanStreetLife.h"
#include "Camera/CameraComponent.h"
#include "Components/CapsuleComponent.h"
#include "Components/InputComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/StaticMesh.h"
#include "Engine/Engine.h"
#include "GameFramework/GameUserSettings.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/PlayerController.h"
#include "GameFramework/PlayerStart.h"
#include "GameFramework/SpringArmComponent.h"
#include "Kismet/GameplayStatics.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "ProceduralMeshComponent.h"
#include "Misc/CommandLine.h"
#include "TimerManager.h"

ABusanGameMode::ABusanGameMode()
{
    DefaultPawnClass=ABusanPlayer::StaticClass();
    HUDClass=ABusanHUD::StaticClass();
}

void ABusanGameMode::InitGame(const FString& MapName,const FString& Options,FString& Error)
{
    Super::InitGame(MapName,Options,Error);
    GetWorld()->SpawnActor<ABusanCity>();
    if (ABusanBenchmark::Requested())
        GetWorld()->SpawnActor<ABusanBenchmark>();
    const FVector Site=BusanMap::FromMap(-1679,0,418);
    const FVector Offset=FVector(-2,-1,0).GetSafeNormal()*257;
    GetWorld()->SpawnActor<APlayerStart>(Site+Offset+FVector(0,0,170),(-Offset).Rotation());
}

ABusanPlayer::ABusanPlayer(const FObjectInitializer& Init)
    : Super(Init.SetDefaultSubobjectClass<UBusanMovement>(ACharacter::CharacterMovementComponentName))
{
    PrimaryActorTick.bCanEverTick=true;
    GetCapsuleComponent()->InitCapsuleSize(34,92);
    GetCharacterMovement()->MaxWalkSpeed=825;
    GetCharacterMovement()->MaxFlySpeed=5000;
    GetCharacterMovement()->MaxAcceleration=12000;
    GetCharacterMovement()->BrakingDecelerationFlying=9500;
    GetCharacterMovement()->JumpZVelocity=970;
    GetCharacterMovement()->GravityScale=3200.f/980.f;
    GetCharacterMovement()->AirControl=1;
    GetCharacterMovement()->GetNavAgentPropertiesRef().bCanFly=true;
    bUseControllerRotationYaw=true;
    Arm=CreateDefaultSubobject<USpringArmComponent>(TEXT("CameraArm"));
    Arm->SetupAttachment(RootComponent);
    Arm->SetRelativeLocation(FVector(0,0,86));
    Arm->bUsePawnControlRotation=true;
    Arm->bDoCollisionTest=false;
    Arm->TargetArmLength=0;
    Arm->ProbeSize=26.5;
    Camera=CreateDefaultSubobject<UCameraComponent>(TEXT("PlayerView"));
    Camera->SetupAttachment(Arm,USpringArmComponent::SocketName);
    Camera->bOverrideAspectRatioAxisConstraint=true;
    Camera->AspectRatioAxisConstraint=EAspectRatioAxisConstraint::AspectRatio_MaintainYFOV;
    Camera->SetAspectRatio(16.f/9.f);
    Camera->FieldOfView=FMath::RadiansToDegrees(2.f*FMath::Atan(FMath::Tan(FMath::DegreesToRadians(35.f))*Camera->AspectRatio));
    Rig=CreateDefaultSubobject<UBusanPilotRig>(TEXT("FlightSuit"));
    Rig->SetupAttachment(RootComponent);
    Rig->SetRelativeLocation(FVector(0,0,-92));
}

void ABusanPlayer::BeginPlay()
{
    Super::BeginPlay();
    for (TActorIterator<ABusanCity> It(GetWorld()); It; ++It) { City=*It; break; }
    Rig->Assemble(Camera);
    LastPos=GetActorLocation();
    SetView();
}

void ABusanPlayer::SetupPlayerInputComponent(UInputComponent* K)
{
    Super::SetupPlayerInputComponent(K);
    K->BindAxis("Forward",this,&ABusanPlayer::Forward);
    K->BindAxis("Right",this,&ABusanPlayer::Right);
    K->BindAxis("Vertical",this,&ABusanPlayer::Vertical);
    K->BindAxis("LookX",this,&ABusanPlayer::LookX);
    K->BindAxis("LookY",this,&ABusanPlayer::LookY);
    K->BindAction("Flight",IE_Pressed,this,&ABusanPlayer::Flight);
    K->BindAction("Boost",IE_Pressed,this,&ABusanPlayer::StartBoost);
    K->BindAction("Boost",IE_Released,this,&ABusanPlayer::StopBoost);
    K->BindAction("Jump",IE_Pressed,this,&ABusanPlayer::StartJump);
    K->BindAction("Use",IE_Pressed,this,&ABusanPlayer::Interact);
    K->BindAction("Fire",IE_Pressed,this,&ABusanPlayer::StartFire).bExecuteWhenPaused=true;
    K->BindAction("Fire",IE_Released,this,&ABusanPlayer::StopFire);
    K->BindAction("Wave",IE_Pressed,this,&ABusanPlayer::Wave);
    K->BindAction("Fist",IE_Pressed,this,&ABusanPlayer::SelectFist);
    K->BindAction("Shell",IE_Pressed,this,&ABusanPlayer::SelectShell);
    K->BindAction("Beam",IE_Pressed,this,&ABusanPlayer::SelectBeam);
    K->BindAction("Meteor",IE_Pressed,this,&ABusanPlayer::SelectMeteor);
    K->BindAction("Hour",IE_Pressed,this,&ABusanPlayer::ToggleHour);
    K->BindAction("View",IE_Pressed,this,&ABusanPlayer::ToggleView);
    K->BindAction("Journal",IE_Pressed,this,&ABusanPlayer::ToggleJournal).bExecuteWhenPaused=true;
    K->BindAction("Map",IE_Pressed,this,&ABusanPlayer::ToggleMap).bExecuteWhenPaused=true;
    K->BindAction("PauseGame",IE_Pressed,this,&ABusanPlayer::TogglePause).bExecuteWhenPaused=true;
    K->BindAction("StartGame",IE_Pressed,this,&ABusanPlayer::StartGame).bExecuteWhenPaused=true;
    K->BindAction("Graphics",IE_Pressed,this,&ABusanPlayer::Graphics).bExecuteWhenPaused=true;
    K->BindAction("ResetCity",IE_Pressed,this,&ABusanPlayer::Restore).bExecuteWhenPaused=true;
    K->BindKey(EKeys::Down,IE_Pressed,this,&ABusanPlayer::FocusNext).bExecuteWhenPaused=true;
    K->BindKey(EKeys::Up,IE_Pressed,this,&ABusanPlayer::FocusPrevious).bExecuteWhenPaused=true;
    K->BindKey(EKeys::Tab,IE_Pressed,this,&ABusanPlayer::FocusNext).bExecuteWhenPaused=true;
    auto Key=[&](FKey InKey,TFunction<void()> Fn)
    {
        FInputKeyBinding Binding(FInputChord(InKey),IE_Pressed);
        Binding.bExecuteWhenPaused=true;
        Binding.KeyDelegate.GetDelegateForManualSet().BindLambda(MoveTemp(Fn));
        K->KeyBindings.Add(MoveTemp(Binding));
    };
    Key(EKeys::Left,[this]{ FocusPrevious(); });
    Key(EKeys::Right,[this]{ FocusNext(); });
    Key(EKeys::F8,[this]{ if (Page=="game" && City && !City->Talking) HideHUD=!HideHUD; });
    Key(EKeys::H,[this]{ if (Page=="game" && City && !City->Talking) HintUntil=GetWorld()->GetTimeSeconds()+8; });
    Key(EKeys::SpaceBar,[this]{ if (Page!="game") StartGame(); });
    Key(EKeys::I,[this]{ if (Page=="game" && City && !City->Talking) ShowInfo=!ShowInfo; });
    Key(EKeys::F11,[this]{ Adjust("fullscreen",1); });
    Key(EKeys::MouseScrollUp,[this]{ CycleTool(-1); });
    Key(EKeys::MouseScrollDown,[this]{ CycleTool(1); });
}

bool ABusanPlayer::Flying() const { return GetCharacterMovement()->MovementMode==MOVE_Flying && !Swimming; }
bool ABusanPlayer::CanAct() const { return Page=="game" && Health>0 && !Recovering() && City && !City->Talking; }
void ABusanPlayer::Forward(float V)
{
    if (!CanAct()) return;
    const FRotator R(0,GetControlRotation().Yaw,0);
    AddMovementInput(R.Vector(),V);
}
void ABusanPlayer::Right(float V)
{
    if (CanAct())
        AddMovementInput(FRotationMatrix(FRotator(0,GetControlRotation().Yaw,0)).GetUnitAxis(EAxis::Y),V);
}
void ABusanPlayer::Vertical(float V) { if (Flying() && CanAct()) AddMovementInput(FVector::UpVector,V); }
void ABusanPlayer::LookX(float V) { if (Page=="game" && City && !City->Talking) AddControllerYawInput(V*City->Progress->Sensitivity); }
void ABusanPlayer::LookY(float V) { if (Page=="game" && City && !City->Talking) AddControllerPitchInput(V*City->Progress->Sensitivity); }
void ABusanPlayer::StartBoost() { if (CanAct()) Boosting=true; }
void ABusanPlayer::StopBoost() { Boosting=false; }
void ABusanPlayer::StartJump() { if (!Flying() && CanAct()) Jump(); }
void ABusanPlayer::Flight()
{
    if (!CanAct()) return;
    const bool WasFlying=Flying();
    Swimming=false;
    GetCharacterMovement()->SetMovementMode(WasFlying ? MOVE_Falling : MOVE_Flying);
    auto& V=GetCharacterMovement()->Velocity;
    V.Z=WasFlying ? FMath::Min(0.,V.Z) : 1300.;
    City->Sound(TEXT("wave"),.29f);
    City->Say(WasFlying ? TEXT("보행 모드") : TEXT("비행 모드"));
}

void ABusanPlayer::Tick(float Dt)
{
    Super::Tick(Dt);
    if (!City || !City->Progress || Health<=0) return;
    if (!Started)
    {
        PlaceAtStart(); Started=true;
        if (!ABusanBenchmark::SkipTitle())
        { OpenPage("title"); return; }
    }
    const FVector P=GetActorLocation();
    auto* Move=GetCharacterMovement();
    if (auto* PC=Cast<APlayerController>(Controller); PC && Page=="game" && !City->Talking)
    {
        const int Yaw=int(PC->IsInputKeyDown(EKeys::Right))-int(PC->IsInputKeyDown(EKeys::Left));
        const int Pitch=int(PC->IsInputKeyDown(EKeys::Up))-int(PC->IsInputKeyDown(EKeys::Down));
        if (Yaw || Pitch)
        {
            auto R=PC->GetControlRotation();
            R.Yaw+=Yaw*FMath::RadiansToDegrees(2.16f)*Dt;
            R.Pitch=FMath::Clamp(FRotator::NormalizeAxis(R.Pitch)+Pitch*FMath::RadiansToDegrees(1.65f)*Dt,-88.065f,88.065f);
            PC->SetControlRotation(R);
        }
    }
    const auto* Floor=Move->CurrentFloor.HitResult.GetComponent();
    Swimming=Move->IsMovingOnGround() && Floor && Floor->ComponentHasTag(TEXT("BusanWater"));
    Move->MaxFlySpeed=Boosting ? 16200 : 5000;
    Move->MaxWalkSpeed=(Boosting ? 1850.f : 825.f)*(Swimming ? .75f : 1.f);
    const FVector Clamped(FMath::Clamp(P.X,-214600.,214600.),FMath::Clamp(P.Y,-279600.,279600.),FMath::Min(P.Z,51592.));
    if (Clamped!=P) SetActorLocation(Clamped,false);
    if (Flying() && !Recovering()) City->CrossGate(LastPos+FVector(0,0,8),P+FVector(0,0,8));
    LastPos=P;
    UpdateRecovery(Dt);
    City->Wind(GetVelocity().Size()/100.);
    if (City->Talking && !City->Street->CanConverse(City->Partner,P-FVector(0,0,92),Eye()))
    { City->CloseDialogue(); SetMenu(); City->Say(TEXT("대화가 중단됐습니다")); }
    for (float& Remaining:Cooldown) Remaining=FMath::Max(0.f,Remaining-Dt);
    Flash*=FMath::Exp(-Dt*8); CameraKick*=FMath::Exp(-Dt*7); HitFlash=FMath::Max(0.f,HitFlash-Dt);
    if (PunchWait>=0 && (PunchWait-=Dt)<=0) { PunchWait=-1; PunchContact(); }
    if (Firing && Cooldown[Power]<=0 && PunchWait<0 && CanAct()) Attack();
    AdvanceShots(Dt);
    const bool Third=City->Progress->ThirdPerson;
    const float BoostFOV=Boosting && GetVelocity().Size()>(Flying()?2500:10) ? 81.f : 70.f;
    const float HorizontalFOV=FMath::RadiansToDegrees(2.f*FMath::Atan(FMath::Tan(FMath::DegreesToRadians(BoostFOV*.5f))*Camera->AspectRatio));
    Camera->FieldOfView=FMath::Lerp(Camera->FieldOfView,HorizontalFOV,1.f-FMath::Exp(-6.f*Dt));
    if (Recovering()) Rig->DrawFall(RecoveryAge,AirTime,GroundTime,Rise,SupportNormal,Swimming);
    else Rig->Animate(Dt,FMath::DegreesToRadians(float(FRotator::NormalizeAxis(GetControlRotation().Pitch))),
        GetActorQuat().UnrotateVector(GetVelocity()),Flying(),Swimming,Move->IsMovingOnGround());
    float Bob=0;
    if (CanAct() && Move->IsMovingOnGround() && !GetLastMovementInputVector().IsNearlyZero())
    {
        StepPhase+=Dt*(Move->MaxWalkSpeed/100.f)*1.48f;
        Bob=5.2f*FMath::Sin(StepPhase)*(Third ? .18f : 1.f);
        if (GetWorld()->GetTimeSeconds()>=NextStep)
        {
            City->Sound(TEXT("step"),.29f);
            NextStep=GetWorld()->GetTimeSeconds()+(Boosting ? .225f : .39f);
        }
    }
    float EyeHeight=Swimming ? 109.f : Recovering() ? Rig->FallEyeHeight(Rise) : 178.f;
    const float Low=Recovering()?FMath::Clamp((178.f-EyeHeight)/134.f,0.f,1.f):0.f;
    if (Third && Recovering()) EyeHeight=FMath::Lerp(178.f,126.f,Low);
    auto EyeOffset=Arm->GetRelativeLocation();
    EyeOffset.Z=FMath::Max(31.f,EyeHeight+Bob)-92.;
    Arm->SetRelativeLocation(EyeOffset);
    FRotator Orbit=GetControlRotation(); Orbit.Normalize();
    const float Pitch=Orbit.Pitch;
    if (Third && Low>0) Orbit.Pitch=FMath::Lerp(Pitch,FMath::Clamp(Pitch-9.74f,-71.62f,-12.03f),Low);
    if (Third)
    {
        const double Vertical=FMath::RadiansToDegrees(2.*FMath::Atan(FMath::Tan(FMath::DegreesToRadians(Camera->FieldOfView*.5))/Camera->AspectRatio));
        const FVector Drop(0,0,38);
        const FVector Offset=Orbit.RotateVector(FVector(-404.-FMath::Clamp((Vertical-70.)*5.5,0.,65.),104,-6))+Drop;
        FHitResult H; FCollisionQueryParams Q(SCENE_QUERY_STAT(BusanCameraSweep),false,this);
        const bool Blocked=GetWorld()->SweepSingleByChannel(H,Eye()-Drop,Eye()-Drop+Offset,FQuat::Identity,ECC_Camera,FCollisionShape::MakeSphere(26.5f),Q);
        const double Limit=FMath::Max(0.,Offset.Length()*(Blocked?H.Time:1.f)-2.);
        CameraDistance=CameraSwitched || Limit<CameraDistance ? Limit : FMath::Lerp(CameraDistance,Limit,1.-FMath::Exp(-11.*Dt));
        const FVector Delta=CameraDistance>=42?Offset.GetSafeNormal()*CameraDistance-Drop:FVector::ZeroVector;
        Arm->SocketOffset=GetControlRotation().UnrotateVector(Delta);
    }
    else { CameraDistance=0; Arm->SocketOffset=FVector::ZeroVector; }
    CameraSwitched=false;
    Rig->SetView(Third && CameraDistance>136,Power==4 && !Third && !Swimming && CanAct());
    const auto& Support=Move->CurrentFloor.HitResult;
    Rig->ContactShadows(Move->IsMovingOnGround() && !Swimming && Support.IsValidBlockingHit(),Recovering(),Support.ImpactPoint,Support.ImpactNormal);
    Camera->SetRelativeRotation(FRotator(Orbit.Pitch-Pitch+(City->Progress->Shake ? CameraKick*FMath::Sin(GetWorld()->GetTimeSeconds()*34) : 0),0,
        City->Progress->Shake && !Third && Recovering() ? Rig->FallRoll(RecoveryAge,Rise) : 0));
}

void ABusanPlayer::Interact()
{
    if (!City || Health<=0 || Recovering() || Page!="game" || PunchWait>=0) return;
    if (City->Talking) { Activate(DialogueChoice==0 ? "accept" : "decline"); return; }
    if (!Swimming && City->Interact(Eye(),Camera->GetForwardVector(),GetActorLocation()-FVector(0,0,92),
        Flying() || GetCharacterMovement()->IsMovingOnGround()) && City->Talking)
    { GetCharacterMovement()->StopMovementImmediately(); DialogueChoice=0; SetMenu(); }
}

FVector ABusanPlayer::Eye() const { return Arm->GetComponentLocation(); }

void ABusanPlayer::StartFire()
{
    if (!City) return;
    if (Page!="game" || City->Talking)
    {
        auto* PC=Cast<APlayerController>(Controller);
        if (PC && PC->IsInputKeyDown(EKeys::LeftMouseButton))
            if (auto* HUD=Cast<ABusanHUD>(PC->GetHUD())) HUD->Click();
        return;
    }
    if (!CanAct()) return;
    Firing=true;
    if (Cooldown[Power]<=0 && PunchWait<0) Attack();
}
void ABusanPlayer::StopFire() { Firing=false; }

void ABusanPlayer::PunchContact()
{
    const FVector Origin=GetActorLocation()+FVector(0,0,Swimming ? -10 : 40);
    FVector Look=GetControlRotation().Vector();
    FHitResult Hit;
    FCollisionQueryParams Query(SCENE_QUERY_STAT(BusanPunch),true,this);
    FHitResult Focus;
    const FVector View=Camera->GetComponentLocation();
    if (GetWorld()->LineTraceSingleByChannel(Focus,View,View+Look*10000,ECC_Visibility,Query) &&
        FVector::DistSquared(Origin,Focus.ImpactPoint)<FMath::Square(225.))
        Look=(Focus.ImpactPoint-Origin).GetSafeNormal();
    const bool Surface=GetWorld()->LineTraceSingleByChannel(Hit,Origin,Origin+Look*185,ECC_Visibility,Query);
    const bool Touched=City->Street && City->Street->Punch(Origin,Surface ? Hit.ImpactPoint : Origin+Look*185);
    if (Surface && !Touched) City->Burst(Hit.ImpactPoint,FLinearColor(.51f,.48f,.44f),.18f,.12f);
    if (Touched || Surface) { City->Sound(TEXT("punch"),.71f); CameraKick=.4f; HitFlash=.18f; }
}

void ABusanPlayer::Attack()
{
    if (Power==4)
    {
        Cooldown[4]=Delays[4]; PunchWait=.13f;
        Rig->Jab(); City->Sound(TEXT("swing"),.46f);
        return;
    }
    const FVector View=Camera->GetComponentLocation();
    const FVector Direction=Camera->GetForwardVector();
    FHitResult Hit;
    FCollisionQueryParams Query(SCENE_QUERY_STAT(BusanAim),true,this);
    const FVector Far=View+Direction*80000;
    GetWorld()->LineTraceSingleByChannel(Hit,View,Far,ECC_Visibility,Query);
    FVector Point=Hit.bBlockingHit ? Hit.ImpactPoint : Far;
    if (City->Progress->ThirdPerson)
    {
        FHitResult NearHit;
        if (GetWorld()->LineTraceSingleByChannel(NearHit,Eye(),Point,ECC_Visibility,Query)) { Hit=NearHit; Point=Hit.ImpactPoint; }
    }
    int Job=INDEX_NONE,Step=INDEX_NONE;
    const bool Goal=City->GoalRay(View,Point,Job,Step);
    if (Goal) Hit=FHitResult();
    if (Power==2 && ((!Hit.bBlockingHit && !Goal) || FMath::Abs(Point.Y)>280000 || FMath::Abs(Point.X)>215000))
    { City->Say(TEXT("도시 안의 건물이나 지면을 조준하세요")); return; }
    Cooldown[Power]=Delays[Power]; Rig->Gesture();
    const bool Third=City->Progress->ThirdPerson;
    auto Muzzle=[&](float Side,bool Beam)
    {
        if (Third) return Eye()+GetActorQuat().RotateVector(FVector(21,32*Side,-42));
        const FVector Local=Beam ? FVector(31,39*Side,-36) : FVector(66,52,-53);
        return Camera->GetComponentTransform().TransformPosition(Local);
    };
    if (Power==1)
    {
        for (const float Side:{-1.f,1.f})
        {
            const FVector From=Muzzle(Side,true);
            City->Flash(From,Point,FLinearColor(2.5f,.072f,.015f),.116f,.187f);
            City->Flash(From,Point,FLinearColor(4,2.7f,.79f),.038f,.185f);
        }
        if (Hit.bBlockingHit || Goal) ApplyRecoil(1,Point);
        if (Hit.bBlockingHit) City->Impact(Hit,1);
        if (Goal) City->StrikeGoal(Job,Step,1);
        if (City->Street) City->Street->Disturb(Point,300.f,40.f);
        City->Sound(TEXT("laser"),.45f);
        return;
    }
    const bool Rock=Power==2;
    const FVector From=Rock ? Point+BusanMap::FromMap(70,263,-47) : Muzzle(1,false);
    if (Rock) EmitRing(Point+FVector(0,0,55),5700,FLinearColor(3,.22f,.02f),1.58f);
    auto* Visual=City->Shape(TEXT("Sphere"),From,FVector(Rock ? 4.2f : .36f),FLinearColor(1,.32f,.055f),3);
    Visual->SetCastShadow(false);
    Shots.Add({Visual,Hit,From,Point,0,Rock ? 1.12f : FMath::Max(.073f,float(FVector::Dist(From,Point)/110000.)),Power,Job,Step});
    City->Sound(Rock ? TEXT("meteor") : TEXT("blast"));
}

void ABusanPlayer::AdvanceShots(float Dt)
{
    for (int I=Rings.Num()-1; I>=0; --I)
    {
        auto& Ring=Rings[I]; Ring.Age+=Dt;
        if (Ring.Mesh.IsValid() && Ring.Age<Ring.Duration)
            Ring.Mesh->SetWorldScale3D(FVector(Ring.Radius*FMath::Sqrt(Ring.Age/Ring.Duration)));
        else
        {
            if (Ring.Mesh.IsValid()) Ring.Mesh->DestroyComponent();
            Rings.RemoveAtSwap(I);
        }
    }
    for (int I=Shots.Num()-1; I>=0; --I)
    {
        FShot& Shot=Shots[I];
        Shot.Age+=Dt;
        if (Shot.Age<Shot.Duration)
        {
            const float U=Shot.Age/Shot.Duration;
            if (Shot.Visual.IsValid()) Shot.Visual->SetWorldLocation(FMath::Lerp(Shot.Start,Shot.End,Shot.Power==2 ? U*U : U));
            continue;
        }
        if (Shot.Visual.IsValid()) Shot.Visual->DestroyComponent();
        if (Shot.Hit.bBlockingHit || Shot.Job>=0) ApplyRecoil(Shot.Power,Shot.End);
        if (Shot.Job>=0) City->StrikeGoal(Shot.Job,Shot.Step,Shot.Power);
        if (Shot.Hit.bBlockingHit) City->Impact(Shot.Hit,Shot.Power);
        const bool Rock=Shot.Power==2;
        if (Rock || Shot.Hit.bBlockingHit) City->Burst(Shot.End,FLinearColor(1,.42f,.08f),Rock ? 8.f : 1.9f,.20f);
        if (City->Street) City->Street->Disturb(Shot.End,Rock ? 5700.f : 1650.f,Rock ? 180.f : 125.f);
        if (Rock)
        {
            City->Sound(TEXT("boom"));
        }
        Shots.RemoveAtSwap(I);
    }
}

void ABusanPlayer::EmitRing(FVector Center,float Radius,FLinearColor Color,float Duration)
{
    auto* RingMesh=NewObject<UProceduralMeshComponent>(this);
    RingMesh->SetCollisionEnabled(ECollisionEnabled::NoCollision);
    RingMesh->SetCanEverAffectNavigation(false); RingMesh->SetCastShadow(false);
    TArray<FVector> Points,Normals; TArray<int32> Indices;
    // Match the thin, 55-sided torus used by the original arcade effect.
    constexpr int N=55,M=6;
    for (int I=0; I<N; ++I) for (int J=0; J<M; ++J)
    {
        const double A=UE_TWO_PI*I/N,B=UE_TWO_PI*J/M;
        const FVector Radial(FMath::Cos(A),FMath::Sin(A),0);
        const FVector Normal=Radial*FMath::Cos(B)+FVector::UpVector*FMath::Sin(B);
        Points.Add(Radial*.989+Normal*.011); Normals.Add(Normal);
        const int A0=I*M+J,A1=((I+1)%N)*M+J,A2=((I+1)%N)*M+(J+1)%M,A3=I*M+(J+1)%M;
        Indices.Append({A0,A2,A1,A0,A3,A2});
    }
    RingMesh->CreateMeshSection_LinearColor(0,Points,Indices,Normals,{},{},{},false);
    if (auto* Mat=UMaterialInstanceDynamic::Create(LoadObject<UMaterialInterface>(nullptr,TEXT("/Game/Busan/Materials/M_Paint.M_Paint")),RingMesh))
    {
        Mat->SetVectorParameterValue(TEXT("Tint"),Color); Mat->SetScalarParameterValue(TEXT("Glow"),2);
        RingMesh->SetMaterial(0,Mat);
    }
    RingMesh->SetWorldLocation(Center); RingMesh->SetWorldScale3D(FVector(20)); RingMesh->RegisterComponent();
    Rings.Add({RingMesh,0,Duration,Radius});
}

void ABusanPlayer::Wave()
{
    if (!CanAct() || !City->HasPower(3) || Cooldown[3]>0) return;
    Cooldown[3]=Delays[3]; Flash=.25f; CameraKick=1.f;
    ApplyRecoil(3,Eye()-FVector(0,0,74));
    if (Health>0) City->Wave(Eye()-FVector(0,0,74));
    if (City->Street) City->Street->Disturb(GetActorLocation(),4500,80);
    City->Sound(TEXT("wave"));
    for (int I=0; I<3; ++I)
        EmitRing(GetActorLocation()+FVector(0,0,I*87-184),4500*(.76f+.12f*I),FLinearColor(1,3.5f,5),.51f+.08f*I);
}

void ABusanPlayer::Select(int32 Id) { if (City && City->HasPower(Id)) Power=Id; }
void ABusanPlayer::SelectFist() { Select(4); }
void ABusanPlayer::SelectShell() { if (City && City->Talking) { Activate("accept"); return; } Select(0); }
void ABusanPlayer::SelectBeam() { if (City && City->Talking) { Activate("decline"); return; } Select(1); }
void ABusanPlayer::SelectMeteor() { Select(2); }
void ABusanPlayer::ToggleHour() { if (Page=="game" && City && !City->Talking) City->ChangeHour(); }
void ABusanPlayer::ToggleView()
{
    if (!City || !City->Progress) return;
    City->Progress->ThirdPerson=!City->Progress->ThirdPerson;
    SetView(); City->Save();
}
void ABusanPlayer::SetView()
{
    const bool Third=City && City->Progress && City->Progress->ThirdPerson;
    Arm->TargetArmLength=0;
    Arm->SocketOffset=Third ? FVector(-404,104,-6) : FVector::ZeroVector;
    CameraSwitched=true;
    Rig->SetView(Third,Power==4 && !Swimming && CanAct());
}
void ABusanPlayer::ToggleJournal()
{
    if (Page=="skills") OpenPage("game");
    else if ((Page=="game" || Page=="pause") && City && !City->Talking) { Background="pause"; OpenPage("skills"); }
}
void ABusanPlayer::ToggleMap()
{
    if (Page=="map") OpenPage("game");
    else if ((Page=="game" || Page=="pause") && City && !City->Talking) { Background="pause"; OpenPage("map"); }
}
void ABusanPlayer::TogglePause()
{
    if (Page=="game" && City && City->Talking) { City->CloseDialogue(); SetMenu(); return; }
    if (Page=="game") OpenPage("pause");
    else if (Page=="pause") OpenPage("game");
    else if (Page=="forget") OpenPage("skills");
    else if (Page!="title" && Page!="defeat") OpenPage(Background);
}
void ABusanPlayer::OpenPage(FName NewPage)
{
    Page=NewPage;
    if (Page=="title" || Page=="pause" || Page=="defeat") Background=Page;
    SetMenu();
}
void ABusanPlayer::SetMenu()
{
    CancelAction();
    const bool Open=Page!="game";
    if (auto* PC=Cast<APlayerController>(Controller))
    {
        if (auto* HUD=Cast<ABusanHUD>(PC->GetHUD())) HUD->ClearFocus();
        PC->bShowMouseCursor=Open || (City && City->Talking);
        if (PC->bShowMouseCursor)
            PC->SetInputMode(FInputModeGameAndUI().SetHideCursorDuringCapture(false).SetLockMouseToViewportBehavior(EMouseLockMode::DoNotLock));
        else PC->SetInputMode(FInputModeGameOnly().SetConsumeCaptureMouseDown(false));
    }
    UGameplayStatics::SetGamePaused(this,Open);
    if (Open && City) City->Save();
}
void ABusanPlayer::Activate(FName Id,FVector2D UV)
{
    if (!City || !City->Progress || Id.IsNone()) return;
    City->Sound(TEXT("ui"));
    if (Id=="play" || Id=="resume" || Id=="retry")
    {
        if (!City->ReadyForPlay) return;
        if (Health<=0) { Restore(); return; }
        Played=true; OpenPage("game"); return;
    }
    if (Id=="accept" || Id=="decline") { City->Dialogue(Id=="accept"); SetMenu(); return; }
    if (Id=="done" || Id=="back" || Id=="cancel") { TogglePause(); return; }
    if (Id=="map_point") { Travel(UV); return; }
    if (Id=="rebuild") { Restore(); return; }
    if (Id=="clear_skills") { City->ClearQuestProgress(); SelectFist(); OpenPage("skills"); return; }
    if (Id=="quit") { City->Save(); if (auto* PC=Cast<APlayerController>(Controller)) PC->ConsoleCommand(TEXT("quit")); return; }
    FString Name=Id.ToString();
    if (Name.EndsWith(TEXT("+")) || Name.EndsWith(TEXT("-")))
    { Adjust(FName(*Name.LeftChop(1)),Name.EndsWith(TEXT("+")) ? 1 : -1); return; }
    OpenPage(Id);
}
void ABusanPlayer::StartGame()
{
    if (City && City->Talking) { Activate(DialogueChoice==0 ? "accept" : "decline"); return; }
    if (Page!="game")
        if (auto* PC=Cast<APlayerController>(Controller))
            if (auto* HUD=Cast<ABusanHUD>(PC->GetHUD())) HUD->Confirm();
}
void ABusanPlayer::FocusNext()
{
    if (City && City->Talking) DialogueChoice=1-DialogueChoice;
    else if (auto* PC=Cast<APlayerController>(Controller)) if (auto* HUD=Cast<ABusanHUD>(PC->GetHUD())) HUD->Focus(1);
}
void ABusanPlayer::FocusPrevious()
{
    if (City && City->Talking) DialogueChoice=1-DialogueChoice;
    else if (auto* PC=Cast<APlayerController>(Controller)) if (auto* HUD=Cast<ABusanHUD>(PC->GetHUD())) HUD->Focus(-1);
}
void ABusanPlayer::CycleTool(int32 Direction)
{
    if (Page!="game" || !City || City->Talking) return;
    static constexpr int Tools[]={4,0,1,2};
    int Index=Power==4 ? 0 : Power+1;
    for (int I=0; I<4; ++I)
    {
        Index=(Index+4+Direction)%4;
        if (City->HasPower(Tools[Index])) { Select(Tools[Index]); break; }
    }
}
void ABusanPlayer::Adjust(FName Key,int32 D)
{
    if (!City || !City->Progress) return;
    auto& S=*City->Progress;
    if (Key=="quality") City->SetGraphics((S.Graphics+D+3)%3);
    else if (Key=="hour") { if (D<0) City->ChangeHour(); City->ChangeHour(); }
    else if (Key=="third_person") { S.ThirdPerson=!S.ThirdPerson; SetView(); }
    else if (Key=="volume") S.Volume=FMath::Clamp(S.Volume+D*5,0,100);
    else if (Key=="sensitivity") S.Sensitivity=FMath::Clamp(S.Sensitivity+D*.1f,.2f,2.f);
    else if (Key=="minimap") S.Minimap=!S.Minimap;
    else if (Key=="shake") S.Shake=!S.Shake;
    else if (Key=="fullscreen")
    {
        if (auto* Settings=GEngine->GetGameUserSettings())
        {
            Settings->SetFullscreenMode(Settings->GetFullscreenMode()==EWindowMode::Windowed ? EWindowMode::WindowedFullscreen : EWindowMode::Windowed);
            Settings->ApplyResolutionSettings(false); Settings->ConfirmVideoMode(); Settings->SaveSettings();
        }
    }
    City->Save();
}
void ABusanPlayer::Graphics() { Adjust("quality",1); if (City) City->Say(TEXT("그래픽 설정 적용")); }
void ABusanPlayer::Travel(FVector2D UV)
{
    if (!City) return;
    const double East=FMath::Clamp((UV.X-.5)*5600.,-2796.,2796.);
    const double South=FMath::Clamp((UV.Y-.5)*4300.,-2146.,2146.);
    FVector P=BusanMap::FromMap(East,0,South);
    const bool InFlight=Flying();
    FHitResult H;
    FCollisionQueryParams Trace(SCENE_QUERY_STAT(BusanTravel),true,this);
    const bool Hit=GetWorld()->LineTraceSingleByChannel(H,P+FVector(0,0,75000),P-FVector(0,0,10000),ECC_Visibility,Trace);
    const double Ground=Hit ? H.ImpactPoint.Z : City->Ground(P);
    P.Z=(InFlight ? FMath::Max(7400.,Ground+3100.) : Ground)+106.;
    CancelAction();
    SetActorLocation(P,false,nullptr,ETeleportType::TeleportPhysics);
    LastPos=P;
    ResetRecovery();
    GetCharacterMovement()->StopMovementImmediately();
    if (Controller) Controller->SetControlRotation(FRotator(FMath::RadiansToDegrees(InFlight ? -.24 : -.035),
        FMath::RadiansToDegrees(FMath::Atan2(-East,South-411.)),0));
    OpenPage("game");
}
void ABusanPlayer::Restore()
{
    if (!City || (Health>0 && Page!="reset" && Page!="pause")) return;
    if (Page=="pause") { OpenPage("reset"); return; }
    City->RestoreCity();
    for (auto& Shot:Shots) if (Shot.Visual.IsValid()) Shot.Visual->DestroyComponent();
    for (auto& Ring:Rings) if (Ring.Mesh.IsValid()) Ring.Mesh->DestroyComponent();
    Shots.Reset(); Rings.Reset(); Rig->ResetAction(); PunchWait=-1; Flash=HitFlash=CameraKick=0;
    for (float& Remaining:Cooldown) Remaining=0;
    Health=100; ResetRecovery(); Swimming=false; Firing=false; Power=4;
    Played=true; PlaceAtStart(); OpenPage("game");
}
void ABusanPlayer::PlaceAtStart()
{
    FRotator Facing;
    bool Airborne=false;
    const FVector P=City->StartPoint(Facing,Airborne);
    GetCharacterMovement()->SetMovementMode(Airborne ? MOVE_Flying : MOVE_Walking);
    GetCharacterMovement()->StopMovementImmediately();
    SetActorLocation(P,false,nullptr,ETeleportType::TeleportPhysics);
    if (Controller) Controller->SetControlRotation(Facing);
    LastPos=P;
}
