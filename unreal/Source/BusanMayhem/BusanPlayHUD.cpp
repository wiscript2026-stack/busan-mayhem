#include "BusanUI.h"
#include "BusanCity.h"
#include "BusanStreetLife.h"
#include "Camera/CameraComponent.h"
#include "Engine/World.h"
#include "GameFramework/PlayerController.h"

using namespace BusanUI;

    FString ABusanCity::District(FVector P) const
    {
        const double X=P.Y/100,Z=-P.X/100;
        const FVector2D Bridge(X+513.613,Z-802.517);
        if (FMath::Abs(Bridge.Dot(FVector2D(.785,.62)))<26 && Bridge.Size()<1120 && P.Z>800) return TEXT("광안대교");
        if (Ground(P)<-100) return Z<-800 ? TEXT("수영강") : TEXT("수영만");
        if (X>1800) return TEXT("해운대");
        if (X>1250 && Z>-600) return TEXT("동백섬");
        if (X>440 && Z>-710) return TEXT("마린시티");
        if (X>-380 && Z<-1020) return TEXT("센텀시티");
        if (X<-1700 && Z>640) return TEXT("남천동");
        if (X<-1550 && Z<-1360) return TEXT("수영동");
        if (X>-960) return TEXT("민락동");
        if (X>-1850 && Z>-265 && Z<760 && Ground(P+FVector(-5000,9000,0))<-100) return TEXT("광안리 해수욕장");
        return TEXT("광안리");
    }

void ABusanHUD::DrawMap(FPainter& D,ABusanPlayer& P,ABusanCity& C,bool Full)
{
    FVector2D Size,Top,MapOrigin,PerMeter;
    const FVector Location=P.GetActorLocation();
    const FVector2D Here(Location.Y/100,-Location.X/100);
    if (Full)
    {
        const auto PanelAt=D.Panel(TEXT("지도 · 빠른 이동"),794,708);
        Top=PanelAt+FVector2D(42,90); Size={710,545};
        MapOrigin=Top+Size*.5; PerMeter=Size/FVector2D(5600,4300);
        D.Image(Atlas,Top.X,Top.Y,Size.X,Size.Y);
        D.Zone("map_point",Top.X,Top.Y,Size.X,Size.Y);
        struct FPlace { const TCHAR* Name; double X,Z; };
        const FPlace Places[]={{TEXT("남천동"),-2040,1030},{TEXT("광안리"),-1780,-635},{TEXT("민락동"),-796,-505},{TEXT("센텀시티"),32,-1690},
            {TEXT("마린시티"),977,-490},{TEXT("광안리 해수욕장"),-1470,351},{TEXT("광안대교"),-478,841},{TEXT("수영만"),490,1233},
            {TEXT("동백섬"),1590,-48},{TEXT("해운대"),2260,-901},{TEXT("수영강"),-718,-1555}};
        for (const auto& Place:Places)
        {
            const auto Pin=MapOrigin+FVector2D(Place.X,Place.Z)*PerMeter;
            D.Text(Pin.X,Pin.Y+5,Place.Name,16,Paper,Heavy,true,true);
        }
        D.Text(683,PanelAt.Y+665,TEXT("지도를 클릭해 이동    ·    I  현장 정보    ·    5.6 × 4.3 km"),15,Gold,Heavy,true);
        D.Text(683,PanelAt.Y+691,TEXT("국토교통부 GIS건물통합정보  ·  © OpenStreetMap contributors (ODbL)  ·  3D-GloBFP"),12,Pale,BodyFace,true);
    }
    else
    {
        Size={180,136}; Top={33,556}; PerMeter=FVector2D(P.Flying() ? .168 : .43);
        MapOrigin=Top+Size*.5-Here*PerMeter;
        const FVector2D MapSize=FVector2D(5600,4300)*PerMeter, Start=MapOrigin-MapSize*.5;
        const FVector2D A=Top.ComponentMax(Start),B=(Top+Size).ComponentMin(Start+MapSize);
        D.Rect(Top.X,Top.Y,Size.X,Size.Y,RGB(0x081f31,.9));
        if (B.X>A.X && B.Y>A.Y)
        {
            const FVector2D UV=(A-Start)/MapSize, Extent=B-A, UVSize=Extent/MapSize;
            D.Image(Atlas,A.X,A.Y,Extent.X,Extent.Y,UV.X,UV.Y,UVSize.X,UVSize.Y);
        }
        D.Area(Top.X,Top.Y,Size.X,Size.Y,FLinearColor::Transparent,RGB(0xe5f5ff,.67),0);
        D.Text(43,575,TEXT("N"),16,Paper,Latin,false,true);
    }
    const FVector2D At=MapOrigin+Here*PerMeter;
    const float Yaw=P.GetControlRotation().Yaw, Scale=Full ? 1.22f : 1;
    const auto Rot=[&](double X,double Y){ return At+FVector2D(X,Y).GetRotated(Yaw)*Scale; };
    const auto A=Rot(0,-14),B=Rot(10,10),E=Rot(0,6),F=Rot(-10,10);
    D.Tri(A,B,E,Gold); D.Tri(A,E,F,Gold);
    D.Line(A.X,A.Y,B.X,B.Y,Ink,2); D.Line(B.X,B.Y,E.X,E.Y,Ink,2); D.Line(E.X,E.Y,F.X,F.Y,Ink,2); D.Line(F.X,F.Y,A.X,A.Y,Ink,2);
    const int Job=C.Current();
    if (Job>=0)
    {
        const FVector Goal=C.Waypoint(Location);
        const auto Pin=MapOrigin+FVector2D(Goal.Y/100,-Goal.X/100)*PerMeter;
        const FVector2D Clamped(FMath::Clamp(Pin.X,Top.X+6,Top.X+Size.X-6),FMath::Clamp(Pin.Y,Top.Y+6,Top.Y+Size.Y-6));
        D.Diamond(Clamped.X,Clamped.Y,Full ? 7 : 5,C.Progress->Quests[Job]==C.FullMask(Job) ? Mint : Gold);
    }
}

void ABusanHUD::DrawGame(FPainter& D,ABusanPlayer& P,ABusanCity& C)
{
    const int Job=C.Current(); const auto& S=*C.Progress;
    const FVector Loc=P.GetActorLocation();
    const FString Place=C.District(Loc);
    if (C.Talking)
    {
        const float X=256,Y=C.SmallTalk?520:484, Row=C.SmallTalk?130:166;
        const int Client=C.SpeakerClient();
        D.Rect(X,Y,854,C.SmallTalk?204:240,RGB(0x071627,.96)); D.Rect(X,Y,854,3,Gold); D.Stripes(X+25,Y+24);
        D.Text(X+62,Y+42,C.SpeakerName(C.Partner),22,Gold,Heavy);
        D.Text(X+143,Y+41,(Client<0?FString(TEXT("시민")):FString(Jobs[Client]))+TEXT("   ·   ")+Place,15,Pale);
        D.Text(X+778,Y+40,TEXT("Esc   취소"),15,Pale,BodyFace,true);
        const bool Offer=!C.SmallTalk && S.Quests[Job]<0, Reminder=!C.SmallTalk && C.Working(Job);
        if (!C.SmallTalk)
        {
            D.Text(X+32,Y+84,FString(Offer ? TEXT("새 의뢰") : Reminder ? TEXT("진행 중") : TEXT("의뢰 완료"))+TEXT("    /    ")+C.Titles[Job],18,Mint,Heavy);
            D.Icon(X+676,Y+77,Job,Gold); D.Text(X+707,Y+84,TEXT("보상   ")+C.Powers[Job],17,Gold,Heavy);
        }
        D.Text(X+32,Y+(C.SmallTalk?94:130),C.SmallTalk ? C.ChatLine : Offer || C.ReminderRead ? C.Briefs[Job] : Reminder ? C.Instruction() : C.Thanks[Job],19,Paper,BodyFace,false,false,792);
        if (C.ReminderRead)
        {
            D.Area(X+528,Y+Row,286,48,Gold); D.Zone("accept",X+528,Y+Row,294,48);
            D.Text(X+675,Y+Row+31,TEXT("G    고마워요. 다음에 봬요!"),17,Ink,Heavy,true);
            return;
        }
        for (int I=0; I<2; ++I)
        {
            const float L=X+29+402*I;
            const bool Over=D.Zone(I==0 ? "accept" : "decline",L,Y+Row,394,48);
            if (Over && !Mouse.Equals(LastDialogueMouse,.5)) P.DialogueChoice=I;
            const bool Chosen=I==P.DialogueChoice; D.Area(L,Y+Row,386,48,Chosen ? Gold : RGB(0x1c3852));
            const FString Choice=C.SmallTalk ? FString(I==0 ? TEXT("1    이 근처 이야기 좀 해 주세요.") : TEXT("2    의뢰인은 어디에 있나요?")) :
                I==0 ? (Offer ? FString(TEXT("1    의뢰 수락")) : Reminder ? FString(TEXT("1    부탁을 다시 들을게요.")) : TEXT("1    ")+C.Powers[Job]+TEXT(" 받기"))
                : Offer ? TEXT("2    다음에 할게요.") : Reminder ? TEXT("2    다녀올게요.") : TEXT("2    나중에 받을게요.");
            D.Text(L+195,Y+Row+31,Choice,
                17,Chosen ? Ink : Paper,Heavy,true);
        }
        LastDialogueMouse=Mouse;
        return;
    }
    if (P.HideHUD) return;
    if (P.Flash>.008f) DrawRect(RGB(0x2ecfff,P.Flash),0,0,Canvas->ClipX,Canvas->ClipY);
    const float Now=GetWorld()->GetTimeSeconds();
    FHitResult Hit;
    const FVector View=P.Camera->GetComponentLocation();
    const FVector Forward=P.Camera->GetForwardVector();
    const bool Aimed=GetWorld()->LineTraceSingleByChannel(Hit,View,View+Forward*120000,ECC_Visibility,FCollisionQueryParams(SCENE_QUERY_STAT(BusanHUDView),true,&P));
    const int* Tile=Aimed ? C.TileIndex.Find(Hit.GetComponent()) : nullptr;
    const bool Building=Tile && C.Tiles.IsValidIndex(*Tile) && C.Tiles[*Tile].Material==TEXT("Facade");
    const auto Aim=Building ? Gold : Paper;
    if (!P.Recovering()) for (const auto V:{FVector2D(-1,0),FVector2D(1,0),FVector2D(0,-1),FVector2D(0,1)})
    {
        const auto A=FVector2D(683,384)+V*6,B=FVector2D(683,384)+V*14;
        D.Line(A.X,A.Y,B.X,B.Y,Ink,4); D.Line(A.X,A.Y,B.X,B.Y,Aim,2.25);
    }
    if (!P.Recovering()) D.Arc(683,384,1,0,2*PI,Aim,3);
    if (P.HitFlash>0)
        for (int X:{-1,1}) for (int Y:{-1,1}) D.Line(683+7*X,384+7*Y,683+13*X,384+13*Y,Gold,2.6f);
    if (C.ScoredAt+1>Now) D.Text(712,360-(Now-C.ScoredAt)*36,TEXT("+")+FText::AsNumber(C.LastGain).ToString(),30,Gold,Latin,false,true);
    if (C.AwardUntil>Now && C.Powers.IsValidIndex(C.AwardId))
    {
        D.Area(475,139,416,51,Panel,Gold); D.Stripes(495,156);
        D.Text(697,172,TEXT("기술 습득     ")+C.Powers[C.AwardId]+TEXT("  [ ")+Keys[C.AwardId]+TEXT(" ]"),20,Gold,Heavy,true);
    }
    D.Rect(30,30,270,130,Panel); D.Rect(30,30,4,130,Gold); D.Stripes(50,46);
    D.Text(84,61,TEXT("파괴 점수"),16,Paper,Heavy); D.Text(49,106,FText::AsNumber(C.Score).ToString(),C.Score<999999 ? 43 : 34,Paper,Latin);
    D.Rect(50,117,228,4,RGB(0x536276)); D.Rect(50,117,2.28f*C.DestructionPercent(),4,Gold);
    D.Text(50,144,FString::Printf(TEXT("파괴율  %.2f%%"),C.DestructionPercent()),13,Gold);
    D.Text(161,144,FString::Printf(TEXT("건물  %d / %d"),C.Destroyed,FMath::Max(0,C.Lots.Num()-1)),13);
    const auto HP=P.Health>50 ? Mint : P.Health>25 ? Gold : Alert;
    D.Rect(30,165,270,54,Panel); D.Rect(30,165,4,54,HP); D.Rect(49,181,14,4,HP); D.Rect(54,176,4,14,HP);
    D.Text(72,189,TEXT("체력"),15,Paper,Heavy); D.Text(236,190,FString::Printf(TEXT("%d / 100"),FMath::RoundToInt(P.Health)),19,HP,Latin,true);
    D.Rect(50,199,228,7,RGB(0x34495e)); D.Rect(50,199,2.28f*P.Health,7,HP);
    for (int J=1; J<10; ++J) D.Line(50+J*22.8f,199,50+J*22.8f,206,Ink);
    if (P.HurtUntil>Now)
    {
        D.Area(310,170,230,41,Panel); D.Text(325,197,P.HurtText,17,Alert,Heavy);
    }
    if (C.Street)
    {
        const FString AlertText=C.Street->AlertText();
        if (!AlertText.IsEmpty()) { D.Rect(30,225,270,44,Panel); D.Text(50,253,AlertText,16,Gold,Heavy); }
    }
    D.Area(984,32,344,36,Panel);
    const FString ViewText=S.ThirdPerson ? TEXT("3인칭") : TEXT("1인칭");
    D.Text(1160,56,TEXT("K   퀘스트     V   ")+ViewText+TEXT("     T   ")+Hours[S.Hour]+TEXT("     ESC   메뉴"),14,Paper,BodyFace,true);
    if (P.ShowInfo)
    {
        FString Person;
        const bool Civilian=C.Street && C.Street->InspectPerson(View,Forward,Aimed?FVector::Dist(View,Hit.ImpactPoint):120000.,Person);
        if (Now>=InspectAt) { InspectedBuilding=Building ? C.BuildingAt(Hit) : 0; InspectAt=Now+.20f; }
        D.Area(1034,80,294,InspectedBuilding && !Civilian ? 144 : 113,Panel);
        D.Text(1054,108,Civilian?TEXT("I    시민 정보"):InspectedBuilding?TEXT("I    건물 정보"):TEXT("I    현장 정보"),16,Gold,Heavy);
        D.Text(1054,140,Place,16,Paper,Heavy);
        if (Civilian) D.Text(1054,171,Person,15,Pale);
        else if (Aimed) D.Text(1054,171,TEXT("시점에서   ")+Dist(FVector::Dist(View,Hit.ImpactPoint)),15,Pale);
        if (!Civilian && C.Lots.IsValidIndex(InspectedBuilding) && InspectedBuilding>0)
        {
            const auto& Lot=C.Lots[InspectedBuilding]; const auto* Left=C.Remaining.Find(InspectedBuilding);
            D.Text(1054,204,FString::Printf(TEXT("%.1f m   ·   %d / %d층   ·   표면 흔적 %d"),Lot.Height/100,
                Left ? *Left : Lot.Floors,Lot.Floors,C.SurfaceMarks.FindRef(InspectedBuilding)),15,Pale);
        }
    }
    if (S.Minimap) DrawMap(D,P,C,false);
    if (Job>=0 && !P.Recovering())
    {
        const float Y=P.ShowInfo ? 237 : 82; const int Bits=S.Quests[Job];
        const auto Col=Bits==C.FullMask(Job) ? Mint : Gold; const bool Working=C.Working(Job);
        const FVector Goal=C.Waypoint(Loc); const double Distance=FVector::Dist(Loc,Goal);
        D.Rect(1026,Y,302,102,Panel); D.Rect(1026,Y,3,102,Col); D.Diamond(1049,Y+23,8,Col);
        D.Text(1067,Y+29,C.Titles[Job],17,Paper,Heavy); D.Text(1292,Y+29,Working ?
            FString::Printf(TEXT("%d / %d"),FMath::CountBits(uint64(Bits)),C.Steps[Job]) : Bits<0 ? TEXT("수락") : TEXT("보고"),15,Col,Heavy,true);
        const FString Guide=Working ? C.Instruction() : TEXT("G  ")+C.Clients[Job]+(Bits<0 ? TEXT("에게 의뢰 받기") : TEXT("에게 보상 받기"));
        D.Text(1043,Y+58,Guide,15,Col,Heavy,false,false,266);
        D.Text(1043,Y+84,C.Clients[Job]+TEXT("   ·   보상  ")+C.Powers[Job],14,Pale);
        D.Text(1280,Y+84,Dist(Distance),15,Paper,Latin,true);
        FVector2D Point;
        const FVector Marker=Goal+FVector(0,0,!Working ? 43 : Job==1 ? 79 : 0);
        const FVector Local=P.Camera->GetComponentTransform().InverseTransformPosition(Marker);
        const bool InFront=PlayerOwner->ProjectWorldLocationToScreen(Marker,Point);
        if (InFront) Point=(Point-Origin)/Unit;
        const FVector2D Center(683,384);
        const bool Edge=!InFront || !FBox2D({102,124},{1264,572}).IsInside(Point);
        if (Edge)
        {
            FVector2D Dir=(InFront ? Point-Center : FVector2D(Local.Y,-Local.Z)).GetSafeNormal();
            if (Dir.IsNearlyZero()) Dir=FVector2D(1,0);
            if (!InFront && FMath::Abs(Local.Y)<FMath::Abs(Local.X)*.2) Dir=FVector2D(Dir.X>=0 ? 1 : -1,0);
            Point=Center+Dir/FMath::Max(FMath::Abs(Dir.X)/424,FMath::Abs(Dir.Y)/182);
            const FVector2D Side(-Dir.Y,Dir.X);
            D.Tri(Point+Dir*26,Point+Dir*14+Side*8,Point+Dir*14-Side*8,Col);
        }
        else if (Working && Job!=1) Point.Y-=46;
        D.Diamond(Point.X,Point.Y,9,Col);
        const TCHAR* Targets[]={TEXT("비행 고리"),TEXT("필름 통"),TEXT("별의 핵"),TEXT("등표")};
        FString Caption=Working ? FString(Targets[Job]) : C.Clients[Job];
        if (Distance>400 || Working || Edge) Caption+=TEXT("    ")+Dist(Distance);
        D.Text(Point.X,Point.Y-16,Caption,15,Col,Heavy,true,true);
    }
    if (!P.Swimming && !P.Recovering() && Now>=C.MessageUntil && C.Street)
    {
        const FVector Feet=Loc-FVector(0,0,92);
        bool Pickup=false;
        for (int I=0; I<C.Films.Num(); ++I) Pickup|=C.CanCollect(I,P.Eye(),Feet);
        const int Near=C.Street->SpeakerAt(Feet,P.Eye(),Forward,Job);
        if (Pickup || Near>=0)
        {
            D.Area(566,469,234,41,Panel,Pickup?Gold:Mint);
            D.Text(687,496,Pickup?TEXT("G    필름 통 줍기"):TEXT("G    ")+C.SpeakerName(Near)+TEXT(" 님과 대화"),17,Pickup?Gold:Mint,Heavy,true);
        }
    }
    const FString Danger=P.DangerText(Aimed ? &Hit : nullptr);
    if (!Danger.IsEmpty() && !P.Recovering()) D.Text(683,434,Danger,17,Alert,Heavy,true,true);
    if (Now<C.MessageUntil) D.Text(683,464,C.Message,19,Paper,Heavy,true,true);
    D.Area(30,700,207,35,Panel); D.Text(48,724,TEXT("M"),22,Gold,Latin); D.Text(75,723,Place,16,Paper,Heavy);
    if (Now>=StreetAt) { Street=Loc.Z<2492 ? C.NearestRoad(Loc) : FString(); StreetAt=Now+.5f; }
    if (!Street.IsEmpty() && Loc.Z<2492) { D.Area(30,739,207,24,Panel); D.Text(48,757,Street.Left(17),14,Pale); }
    const int Bar[]={4,0,1,2,3};
    D.Text(1267,673,FString::Printf(TEXT("%d m"),FMath::Max(0,FMath::RoundToInt32((Loc.Z-92)/100))),32,Paper,Latin,true,true);
    if (P.Recovering())
    {
        D.Area(536,667,294,65,Panel);
        D.Text(683,696,P.RecoveryText(),18,Paper,Heavy,true);
        D.Rect(560,711,246,4,RGB(0x435165));
        D.Rect(560,711,246*FMath::Clamp(P.GroundTime/(P.RestTime+P.RiseTime),0.f,1.f),4,Gold);
        return;
    }
    for (int Slot=0; Slot<5; ++Slot)
    {
        const int Id=Bar[Slot]; const float X=441+Slot*96+(Id==3 ? 10 : 0);
        const bool Active=P.Power==Id, Locked=!C.HasPower(Id);
        const auto Col=Active ? Gold : Paper;
        D.Area(X,654,86,78,Panel,Active ? Gold : RGB(0xcce5ff,.44)); if (Active) D.Rect(X,731,86,4,Gold);
        const float H=75*P.Cooldown[Id]/P.Delays[Id];
        if (H>1) D.Area(X+1,731-H,84,H,RGB(0xffd457,.21),FLinearColor::Transparent,H*.1);
        D.Text(X+14,677,Keys[Id],18,Locked ? Pale : Col,Latin);
        D.Icon(X+49,683,Id,Locked ? Pale : Col,Locked);
        if (Locked && S.Quests[Id]>=0)
            D.Rect(X+2,731,82.f*(1+FMath::CountBits(uint32(S.Quests[Id])))/(C.Steps[Id]+2),3,Mint);
        const FString Name=(Id==2 || Id==3) && H>0 ? FString::Printf(TEXT("%.1f초"),P.Cooldown[Id]) : C.Powers[Id];
        if (Id==3 && !Locked && H<=0) { D.Text(X+34,720,Name,15,Col,Heavy,true); D.Text(X+69,720,TEXT("−5"),15,Alert,Heavy,true); }
        else D.Text(X+46,720,Name,16,Locked ? Pale : Col,Locked ? BodyFace : Heavy,true);
    }
    D.Area(1203,689,125,43,Panel); D.Text(1229,719,TEXT("F"),23,Gold,Latin);
    D.Text(1259,717,P.Flying() ? TEXT("비행") : P.Swimming ? TEXT("수영") : TEXT("보행"),18,Paper,Heavy);
    if (Now<P.HintUntil)
    {
        const float Y=S.ThirdPerson ? 32 : 599; D.Area(337,Y,682,36,Panel);
        D.Text(683,Y+24,Job>=0 ? TEXT("WASD  이동     G  대화와 줍기     클릭  공격     Q  주먹     F  비행     K  퀘스트 수첩")
            : TEXT("WASD  이동     Shift  가속     V  시점     F  비행     Space / C  상승 · 하강     클릭  공격     I  현장 정보"),15,Paper,Heavy,true);
    }
}
