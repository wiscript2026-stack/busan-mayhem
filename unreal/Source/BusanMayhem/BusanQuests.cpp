#include "BusanCity.h"
#include "BusanStreetLife.h"
#include "GameFramework/PlayerController.h"
#include "Components/StaticMeshComponent.h"
#include "Engine/StaticMesh.h"
#include "Engine/World.h"
#include "Materials/MaterialInstanceDynamic.h"

void ABusanCity::LoadGoals()
{
    const auto Value=BusanMap::ReadJson(TEXT("quests.json"));
    if (!Value || Value->Type!=EJson::Object) return;
    const auto Data=Value->AsObject();
    auto Strings=[&](const TCHAR* Key,TArray<FString>& Out)
    { for (const auto& V : Data->GetArrayField(Key)) Out.Add(V->AsString()); };
    auto Ints=[&](const TCHAR* Key,TArray<int32>& Out)
    { for (const auto& V : Data->GetArrayField(Key)) Out.Add(int32(V->AsNumber())); };
    auto Points=[&](const TCHAR* Key,TArray<FVector>& Out)
    {
        for (const auto& V : Data->GetArrayField(Key))
        {
            const auto& E=V->AsArray();
            FVector P=BusanMap::FromMap(E[0]->AsNumber(),E.Num()==3 ? E[1]->AsNumber() : 0.,E.Last()->AsNumber());
            if (E.Num()==2) P.Z=Ground(P);
            Out.Add(P);
        }
    };
    Strings(TEXT("clients"),Clients); Strings(TEXT("titles"),Titles); Strings(TEXT("names"),Powers);
    Strings(TEXT("briefs"),Briefs); Strings(TEXT("thanks"),Thanks);
    Ints(TEXT("order"),Order); Ints(TEXT("steps"),Steps);
    Points(TEXT("sites"),Sites); Points(TEXT("films"),Films);
    Points(TEXT("lights"),Lights); Points(TEXT("gates"),Gates);
    TArray<FVector> Stars;
    Points(TEXT("star"),Stars);
    if (Order.Num()!=4 || Steps.Num()!=4 || Titles.Num()!=4 || Clients.Num()!=4 || Powers.Num()!=5 || Briefs.Num()!=4 || Thanks.Num()!=4 ||
        Sites.Num()!=4 || Films.Num()!=2 || Lights.Num()!=3 || Gates.Num()!=4 || Stars.Num()!=1)
    {
        UE_LOG(LogTemp,Error,TEXT("Incomplete Busan 1.13 quest data"));
        Sites.Reset(); Order.Reset();
        return;
    }
    Star=Stars[0];
    GateRadius=Data->GetNumberField(TEXT("radius"))*100;
    bool First=true;
    for (const int32 Job : Order)
    {
        if (!Progress->Quests.IsValidIndex(Job)) { Sites.Reset(); Order.Reset(); return; }
        int32& Bits=Progress->Quests[Job];
        if (Bits==16) continue;
        const bool OutOfOrder=(Job==0 || Job==2) && (Bits & (Bits+1))!=0;
        if (!First || Bits<0 || Bits>FullMask(Job) || OutOfOrder) Bits=-1;
        First=false;
    }
    Strings(TEXT("chat_names"),ChatNames); Strings(TEXT("chat_opening"),Greetings);
    Strings(TEXT("chat_beach"),BeachLines); Strings(TEXT("chat_town"),TownLines);
}

int32 ABusanCity::Current() const
{
    if (Progress)
        for (int32 Job : Order) if (Progress->Quests[Job]!=16) return Job;
    return INDEX_NONE;
}

int32 ABusanCity::FullMask(int32 Job) const { return (1<<Steps[Job])-1; }
bool ABusanCity::Working(int32 Job) const
{
    return Job>=0 && Job==Current() && Progress->Quests[Job]>=0 && Progress->Quests[Job]<FullMask(Job);
}
bool ABusanCity::HasPower(int32 Power) const
{
    return Power==4 || (Progress && Progress->Quests.IsValidIndex(Power) && Progress->Quests[Power]==16);
}

void ABusanCity::ClearQuestProgress()
{
    CloseDialogue();
    Progress->Quests.Init(-1,4);
    ShowGoals(); Save();
}

FVector ABusanCity::Waypoint(const FVector& Player) const
{
    const int32 Job=Current();
    if (Job==INDEX_NONE) return FVector::ZeroVector;
    if (!Working(Job))
    {
        const int Id=Street ? Street->ResidentId(Job) : INDEX_NONE;
        return (Id>=0 ? Street->Walkers[Id].LastPosition : Sites[Job])+FVector(0,0,170);
    }
    if (Job==2) return Star;
    const auto& Objects = Job==1 ? Films : Job==3 ? Lights : Gates;
    const int32 Bits=Progress->Quests[Job];
    double Best=DBL_MAX;
    FVector Result=Sites[Job];
    for (int32 I=0; I<Objects.Num(); ++I)
    {
        if (Bits & (1<<I)) continue;
        const double D=FVector::DistSquared(Player,Objects[I]);
        if (D<Best) { Best=D; Result=Objects[I]; }
        if (Job==0) break;
    }
    return Result;
}

FString ABusanCity::QuestTitle() const
{
    const int32 Job=Current();
    return Job<0 ? TEXT("광안리의 네 의뢰 완료") : Titles[Job];
}

FVector ABusanCity::StartPoint(FRotator& Facing, bool& Airborne) const
{
    const int32 Job=Current();
    Airborne=Job==INDEX_NONE && Sites.Num()==4;
    if (Airborne)
    {
        Facing=FRotator(-8,48,0);
        return BusanMap::FromMap(-1680,84,419);
    }
    const FVector At=Sites.IsValidIndex(Job) ? Sites[Job] : BusanMap::FromMap(-1679,0,418);
    const FVector Offset=FVector(-2,-1,0).GetSafeNormal()*257;
    Facing=(-Offset).Rotation();
    Facing.Pitch=FMath::RadiansToDegrees(-.16f);
    FVector P=At+Offset;
    P.Z=Ground(P)+96;
    return P;
}

FString ABusanCity::Instruction() const
{
    const int32 Job=Current();
    if (Job<0) return TEXT("수영만 자유 비행");
    const int32 Bits=Progress->Quests[Job];
    if (!Working(Job) && Street && Street->ResidentId(Job)>=0)
    {
        const auto& W=Street->Walkers[Street->ResidentId(Job)];
        if (W.Health<=0) return TEXT("의뢰인 사망   ·   Esc → 도시 복구");
        if (W.PanicUntil>Street->Clock || W.DownUntil>Street->Clock) return TEXT("의뢰인이 진정될 때까지 기다리기");
    }
    if (Bits==-1) return Clients[Job]+TEXT("에게 다가가 G로 대화");
    if (Bits==FullMask(Job)) return Clients[Job]+TEXT("에게 돌아가 보상 받기");
    switch (Job)
    {
        case 0: return TEXT("F로 비행해 금빛 고리 네 개를 순서대로 통과");
        case 1: return TEXT("필름 통 두 개를 찾아 G로 줍기");
        case 3: return TEXT("2로 열선을 선택해 등표 세 개 점등");
        default: return Progress->Hour!=2 ? TEXT("T로 밤을 맞이하기") : Bits==0 ?
            TEXT("1로 파괴탄을 선택해 운석 껍질 깨기") : TEXT("별의 핵에서 12m 이내로 접근해 E");
    }
}

void ABusanCity::ShowGoals()
{
    for (UStaticMeshComponent* Piece : GoalShapes) if (IsValid(Piece)) Piece->DestroyComponent();
    GoalShapes.Reset();
    const int32 Job=Current();
    if (!Working(Job)) return;
    const int32 Bits=Progress->Quests[Job];
    auto Part=[&](const TCHAR* Key,const FVector& At,const FQuat& Facing=FQuat::Identity)
    {
        const FString Name(Key);
        auto* C=NewObject<UStaticMeshComponent>(this);
        C->SetupAttachment(RootComponent); C->SetRelativeLocation(At); C->SetRelativeRotation(Facing);
        C->SetStaticMesh(LoadObject<UStaticMesh>(nullptr,*(TEXT("/Game/Busan/City/")+Name+TEXT(".")+Name)));
        C->SetCollisionEnabled(ECollisionEnabled::NoCollision); C->RegisterComponent(); GoalShapes.Add(C);
    };
    if (Job==1)
        for (int I=0; I<Films.Num(); ++I) { if (!(Bits&(1<<I))) Part(TEXT("Film"),Films[I]); }
    if (Job==3)
        for (int I=0; I<Lights.Num(); ++I) Part(Bits&(1<<I)?TEXT("BuoyOn"):TEXT("BuoyOff"),Lights[I]);
    if (Job==2)
        Part(Bits&1 ? (Progress->Hour==2?TEXT("CoreNight"):TEXT("CoreDay")) :
            (Progress->Hour==2?TEXT("StarNight"):TEXT("StarDay")),Star);
    if (Job==0)
    {
        const int Active=FMath::CountBits(uint64(Bits));
        for (int I=Active; I<Gates.Num(); ++I)
        {
            const FVector N=(Gates[I]-(I?Gates[I-1]:Sites[0])).GetSafeNormal2D();
            Part(I==Active?TEXT("GateNext"):TEXT("GateLater"),Gates[I],FQuat::FindBetweenNormals(FVector::UpVector,N));
        }
    }
}

bool ABusanCity::Mark(int32 Job,int32 Step)
{
    if (!Working(Job) || Step<0 || Step>=Steps[Job]) return false;
    int32& Bits=Progress->Quests[Job];
    if (Bits&(1<<Step) || ((Job==0 || Job==2) && Step!=int32(FMath::CountBits(uint64(Bits))))) return false;
    Bits|=1<<Step;
    ShowGoals(); Save(); Sound(TEXT("ui")); Say(TEXT("목표 달성"));
    return true;
}

bool ABusanCity::ClearSight(FVector From,FVector To) const
{
    FHitResult H;
    const auto* PC=GetWorld()->GetFirstPlayerController();
    FCollisionQueryParams Q(SCENE_QUERY_STAT(BusanInteractionSight),true,PC ? PC->GetPawn() : nullptr);
    return !GetWorld()->LineTraceSingleByChannel(H,From,To,ECC_Visibility,Q) || FVector::DistSquared(H.ImpactPoint,To)<1.;
}

bool ABusanCity::CanCollect(int32 Index,FVector Eye,FVector Feet) const
{
    return Working(1) && Films.IsValidIndex(Index) && !(Progress->Quests[1]&(1<<Index)) &&
        FVector::DistSquared(Feet,Films[Index])<=300.*300 && ClearSight(Eye,Films[Index]+FVector(0,0,28));
}

FString ABusanCity::SpeakerName(int32 Id) const
{
    if (!Street || !Street->Walkers.IsValidIndex(Id)) return {};
    const auto& W=Street->Walkers[Id];
    if (W.Client>=0) return Clients[W.Client];
    if (W.Appearance==CitizenMotion::Minjun) return TEXT("민준");
    if (W.Appearance==CitizenMotion::Visitor) return TEXT("알렉스");
    return ChatNames.IsEmpty()?FString(TEXT("시민")):ChatNames[(W.Path*13+W.Ordinal*7+W.Dye)%ChatNames.Num()];
}

int32 ABusanCity::SpeakerClient() const
{
    return Street && Street->Walkers.IsValidIndex(Partner) ? Street->Walkers[Partner].Client : INDEX_NONE;
}

bool ABusanCity::Interact(const FVector& Eye,const FVector& Look,const FVector& Feet,bool CanTalk)
{
    if (Talking || !Street) return false;
    int Closest=INDEX_NONE;
    for (int I=0; I<Films.Num(); ++I)
        if (CanCollect(I,Eye,Feet) && (Closest<0 || FVector::DistSquared(Films[I],Feet)<FVector::DistSquared(Films[Closest],Feet))) Closest=I;
    if (Closest>=0) return Mark(1,Closest);
    if (!CanTalk) return false;
    const int Job=Current();
    Partner=Street->SpeakerAt(Feet,Eye,Look,Job);
    if (Partner<0) return false;
    const auto& W=Street->Walkers[Partner];
    Talking=true; ReminderRead=false; SmallTalk=W.Client<0 || W.Client!=Job;
    const int Identity=W.Path*13+W.Ordinal*7+W.Dye;
    if (SmallTalk)
    {
        if (W.Client>=0 && HasPower(W.Client)) ChatLine=TEXT("지난번엔 고마웠어요. ")+Powers[W.Client]+TEXT(" 기술은 잘 쓰고 계세요?");
        else if (W.Client>=0 && Job>=0) ChatLine=TEXT("제 일은 조금 뒤에 부탁드릴게요. 먼저 ")+Clients[Job]+TEXT(" 님을 만나 보세요.");
        else if (W.Appearance==CitizenMotion::Minjun) ChatLine=TEXT("퇴근하고 여기서 한 바퀴 뛰면 속이 시원해요. 오늘은 바람도 딱 좋네요.");
        else if (W.Appearance==CitizenMotion::Visitor) ChatLine=TEXT("부산은 처음이에요. 광안대교 야경을 보려고 여기까지 왔어요.");
        else ChatLine=Greetings.IsEmpty()?FString(TEXT("안녕하세요.")):Greetings[Identity%Greetings.Num()];
    }
    Sound(TEXT("ui"),.55f);
    return true;
}

void ABusanCity::CloseDialogue()
{
    if (Talking && Street && Street->Walkers.IsValidIndex(Partner)) Street->Walkers[Partner].Wait=Street->Clock+.38;
    Talking=false; Partner=INDEX_NONE; SmallTalk=false; ReminderRead=false;
}

bool ABusanCity::Dialogue(bool First)
{
    if (!Talking) return false;
    const int Job=Current();
    if (ReminderRead) { CloseDialogue(); return true; }
    if (SmallTalk)
    {
        const auto& W=Street->Walkers[Partner];
        const auto& Lines=District(W.LastPosition).StartsWith(TEXT("광안리"))?BeachLines:TownLines;
        ChatLine=First && !Lines.IsEmpty()?Lines[(W.Path*13+W.Ordinal*7+W.Dye)%Lines.Num()] :
            Job>=0 ? Clients[Job]+TEXT("   ·   ")+Instruction() : TEXT("광안리의 네 의뢰를 모두 마쳤습니다.");
        ReminderRead=true; Sound(TEXT("ui"),.52f); return true;
    }
    if (!First || Job<0) { CloseDialogue(); return true; }
    if (Working(Job)) { ReminderRead=true; return true; }
    CloseDialogue();
    int& Bits=Progress->Quests[Job];
    if (Bits==-1) { Bits=0; Sound(TEXT("ui")); Say(TEXT("의뢰 수락")); }
    else if (Bits==FullMask(Job))
    {
        Bits=16; Sound(TEXT("unlock")); AwardId=Job; AwardUntil=GetWorld()->GetTimeSeconds()+3;
        Say(Powers[Job]+TEXT(" 습득"));
    }
    ShowGoals(); Save(); return true;
}

void ABusanCity::CrossGate(const FVector& From,const FVector& To)
{
    if (!Working(0)) return;
    const int32 I=FMath::CountBits(uint64(Progress->Quests[0]));
    const FVector N=(Gates[I]-(I ? Gates[I-1] : Sites[0])).GetSafeNormal2D();
    const double A=FVector::DotProduct(From-Gates[I],N), B=FVector::DotProduct(To-Gates[I],N);
    if (A*B<=0 && FMath::Abs(A-B)>.01 &&
        FVector::Dist(FMath::Lerp(From,To,A/(A-B)),Gates[I])<GateRadius-24) Mark(0,I);
}

void ABusanCity::AimObjective(const FVector& Eye,const FVector& End,int32 Power)
{
    int Job=INDEX_NONE,Step=INDEX_NONE; FVector Point=End;
    if (GoalRay(Eye,Point,Job,Step)) StrikeGoal(Job,Step,Power);
}

bool ABusanCity::GoalRay(FVector Eye,FVector& End,int32& Job,int32& Step) const
{
    const bool Buoys=Working(3);
    if (!Buoys && (!Working(2) || (Progress->Quests[2]&1))) return false;
    double Closest=FVector::Dist(Eye,End);
    const FVector Dir=(End-Eye).GetSafeNormal();
    int Found=INDEX_NONE;
    for (int I=0; I<(Buoys?Lights.Num():1); ++I)
    {
        const FVector Offset=Eye-(Buoys?Lights[I]:Star);
        const double Radius=Buoys?122.:836., B=FVector::DotProduct(Dir,Offset);
        const double Delta=B*B-Offset.SizeSquared()+Radius*Radius;
        if (Delta<0) continue;
        const double T=Offset.SizeSquared()<Radius*Radius?0.:-B-FMath::Sqrt(Delta);
        if (T>=0 && T<=Closest) { Found=I; Closest=T; }
    }
    if (Found<0) return false;
    Job=Buoys?3:2; Step=Found; End=Eye+Dir*Closest; return true;
}

void ABusanCity::StrikeGoal(int32 Job,int32 Step,int32 Power)
{
    if (Job==3 && Power==1) Mark(3,Step);
    if (Job==2 && Power==0 && Working(2))
    {
        if (Progress->Hour==2) Mark(2,0);
        else Say(TEXT("T로 밤으로 바꾸면 운석이 반응합니다"));
    }
}

void ABusanCity::Wave(const FVector& P)
{
    if (Working(2) && Progress->Hour==2 && FVector::Dist(P,Star)<=1200 && ClearSight(P,Star)) Mark(2,1);
}
