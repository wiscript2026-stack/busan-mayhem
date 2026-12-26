#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Character.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "GameFramework/GameModeBase.h"
#include "GameFramework/HUD.h"
#include "BusanPlayer.generated.h"

class ABusanCity;
class UFont;
class UCameraComponent;
class USpringArmComponent;
class UBusanPilotRig;
class UProceduralMeshComponent;

UCLASS()
class UBusanMovement : public UCharacterMovementComponent
{
    GENERATED_BODY()
protected:
    virtual void CalcVelocity(float Dt,float Friction,bool Fluid,float Braking) override;
    virtual FVector NewFallVelocity(const FVector& Initial,const FVector& Gravity,float Dt) const override;
    virtual void OnMovementUpdated(float Dt,const FVector& OldLocation,const FVector& OldVelocity) override;
};

UCLASS()
class ABusanGameMode : public AGameModeBase
{
    GENERATED_BODY()
public:
    ABusanGameMode();
    virtual void InitGame(const FString& MapName,const FString& Options,FString& Error) override;
};

UCLASS()
class ABusanPlayer : public ACharacter
{
    GENERATED_BODY()
public:
    ABusanPlayer(const FObjectInitializer& Init);
    virtual void BeginPlay() override;
    virtual void Tick(float Dt) override;
    virtual void Landed(const FHitResult& Hit) override;
    virtual void MoveBlockedBy(const FHitResult& Hit) override;
    virtual void SetupPlayerInputComponent(UInputComponent* Keys) override;
    UPROPERTY() TObjectPtr<ABusanCity> City;
    FName Page=TEXT("game");
    FName Background=TEXT("title");
    bool Flying() const;
    int32 Power = 4;
    float Health = 100;
    void Travel(FVector2D UV);
private:
    UPROPERTY() TObjectPtr<UCameraComponent> Camera;
    UPROPERTY() TObjectPtr<USpringArmComponent> Arm;
    UPROPERTY() TObjectPtr<UBusanPilotRig> Rig;
    bool Boosting = false;
    bool Firing = false;
    bool Swimming = false;
    bool Started = false;
    static constexpr float Delays[5]={.35f,.14f,3.6f,4.25f,.45f};
    float Cooldown[5]={};
    float PunchWait=-1, Flash=0, CameraKick=0, HitFlash=0, HintUntil=10;
    float StepPhase=0, NextStep=0;
    double CameraDistance=0;
    bool CameraSwitched=true;
    bool Played=false, HideHUD=false, ShowInfo=false;
    int32 DialogueChoice=0;
    struct FShot
    {
        TWeakObjectPtr<UStaticMeshComponent> Visual;
        FHitResult Hit;
        FVector Start, End;
        float Age, Duration;
        int32 Power;
        int32 Job=INDEX_NONE, Step=INDEX_NONE;
    };
    TArray<FShot> Shots;
    struct FRing { TWeakObjectPtr<UProceduralMeshComponent> Mesh; float Age, Duration, Radius; };
    TArray<FRing> Rings;
    enum class ERecovery { Free, Thrown, Down, Rising };
    ERecovery Recovery=ERecovery::Free;
    float RecoveryAge=0, AirTime=0, GroundTime=0, RestTime=0, RiseTime=1, Rise=0, Strength=0;
    float HurtUntil=0;
    FVector MotionStart=FVector::ZeroVector;
    uint64 MotionFrame=MAX_uint64;
    FVector BodyCenter() const;
    int32 RecoilDamage(int32 Skill,const FVector& Point) const;
    void ApplyRecoil(int32 Skill,const FVector& Point);
    FString DangerText(const FHitResult* Aim) const;
    FString HurtText;
    FVector SupportNormal=FVector::UpVector;
    TWeakObjectPtr<UPrimitiveComponent> LastSurface;
    int32 LastLot=0;
    double LastContact=-1;
    bool Recovering() const { return Recovery!=ERecovery::Free; }
    bool CanAct() const;
    void SurfaceContact(const FHitResult& Hit);
    void UpdateRecovery(float Dt);
    void ResetRecovery();
    void CancelAction();
    FString RecoveryText() const;
    FVector LastPos = FVector::ZeroVector;
    void Forward(float Amount);
    void Right(float Amount);
    void Vertical(float Amount);
    void LookX(float Amount);
    void LookY(float Amount);
    void Flight();
    void StartBoost();
    void StopBoost();
    void StartJump();
    void Interact();
    void StartFire();
    void StopFire();
    void Attack();
    void PunchContact();
    void AdvanceShots(float Dt);
    void EmitRing(FVector Center,float Radius,FLinearColor Color,float Duration);
    FVector Eye() const;
    void Wave();
    void Select(int32 Id);
    void SelectFist();
    void SelectShell();
    void SelectBeam();
    void SelectMeteor();
    void ToggleView();
    void SetView();
    void ToggleHour();
    void ToggleJournal();
    void ToggleMap();
    void TogglePause();
    void StartGame();
    void Adjust(FName Key,int32 Direction);
    void OpenPage(FName NewPage);
    void Activate(FName Id,FVector2D UV=FVector2D::ZeroVector);
    void FocusNext();
    void FocusPrevious();
    void CycleTool(int32 Direction);
    void Graphics();
    void Restore();
    void PlaceAtStart();
    void SetMenu();
    void Hurt(int32 Amount,const FString& Cause,FVector Direction=FVector::ZeroVector,bool Slam=false);
    friend class UBusanMovement;
    friend class ABusanStreetLife;
    friend class ABusanHUD;
    friend class ABusanBenchmark;
};

UCLASS()
class ABusanHUD : public AHUD
{
    GENERATED_BODY()
public:
    virtual void BeginPlay() override;
    virtual void DrawHUD() override;
    void Click();
    void Confirm();
    void Focus(int32 Direction);
    void ClearFocus();
private:
    UPROPERTY() TObjectPtr<UFont> Typeface;
    UPROPERTY() TObjectPtr<UTexture2D> Atlas;
    UPROPERTY() TObjectPtr<UTexture2D> Cover;
    UPROPERTY() TObjectPtr<UTexture2D> Wordmark;
    struct FZone { FName Id; FBox2D Box; };
    TArray<FZone> Zones;
    FName Focused=NAME_None, Hovered=NAME_None;
    FVector2D Mouse=FVector2D(-100,-100), LastMouse=Mouse, Origin=FVector2D::ZeroVector;
    float Unit=1;
    bool KeyboardFocus=false;
    FVector2D LastDialogueMouse=FVector2D(-100,-100);
    float StreetAt=-1, InspectAt=-1;
    int32 InspectedBuilding=0;
    FString Street;
    struct FPainter;
    void DrawMenu(FPainter& D,ABusanPlayer& P,ABusanCity& C);
    void DrawGame(FPainter& D,ABusanPlayer& P,ABusanCity& C);
    void DrawMap(FPainter& D,ABusanPlayer& P,ABusanCity& C,bool Full);
    void ClickAt(FVector2D ViewportPoint);
    friend class ABusanBenchmark;
};
