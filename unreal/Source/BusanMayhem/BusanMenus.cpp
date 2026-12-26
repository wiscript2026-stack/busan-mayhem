#include "BusanUI.h"
#include "BusanCity.h"
#include "Engine/Engine.h"
#include "Engine/Texture2D.h"
#include "Engine/World.h"
#include "GameFramework/GameUserSettings.h"

using namespace BusanUI;

void ABusanHUD::DrawMenu(FPainter& D,ABusanPlayer& P,ABusanCity& C)
{
    const auto& S=*C.Progress;
    const FName Page=P.Page;
    if (Page=="title" || P.Background=="title")
    {
        const float W=Canvas->ClipX,H=Canvas->ClipY;
        if (Cover)
        {
            const float Fit=FMath::Max(W/Cover->GetSizeX(),H/Cover->GetSizeY());
            const float CW=Cover->GetSizeX()*Fit,CH=Cover->GetSizeY()*Fit;
            DrawTexture(Cover,(W-CW)*.56f,(H-CH)*.5f,CW,CH,0,0,1,1);
        }
        const float Span=W*.59f;
        for (int I=0; I<80; ++I) DrawRect(RGB(0x010612,.67f*(1-(I+.5f)/80)),Span*I/80,0,Span/80+.4f,H);
        const double Time=GetWorld()->GetRealTimeSeconds();
        for (int I=0; I<62; ++I)
        {
            const float A=FMath::Fmod(I*17.73+Time*(.03+.017*(I%4)),1.);
            const float X=FMath::Fmod(I*.2183+A*.22,1.)*.49*W,Y=(1-A)*H;
            DrawLine(X,Y,X+3*Unit,Y-2*Unit,RGB(0xff8220,.66f*FMath::Sin(A*PI)),(.88f+I%3*.62f)*Unit);
        }
    }
    if (Page=="title")
    {
        D.Image(Wordmark,0,0,800,390);
        D.Line(103,410,204,410,Gold,3); D.Line(418,410,516,410,Gold,3);
        D.Text(311,418,TEXT("부 산    대 파 괴"),23,Paper,Heavy,true,true);
        if (C.Order.Num()==4 && C.Current()<0)
            D.Text(104,456,TEXT("기술 4개 보유    ·    K → 진행 초기화로 첫 의뢰부터 시작"),15,Gold,Heavy,false,true);
        if (C.ReadyForPlay)
            D.Button("play",P.Played && P.Health>0 ? TEXT("계속하기") : TEXT("게임 시작"),99,484,352,69,true);
        else D.Text(272,528,TEXT("도시 에셋을 불러오는 중"),21,Gold,Heavy,true);
        D.Button("controls",TEXT("조작법"),98,568,170,50); D.Button("settings",TEXT("설정"),280,568,170,50);
        D.Button("quit",TEXT("게임 종료"),98,633,352,46);
        D.Text(738,728,TEXT("지도  © OpenStreetMap contributors  ·  국토교통부 GIS건물통합정보"),13,Pale,BodyFace,true,true);
        if (S.Best>0) D.Text(106,727,TEXT("최고 기록   ")+FText::AsNumber(S.Best).ToString(),16,Gold,Heavy);
        D.Text(1134,728,TEXT("BUSAN,  SOUTH KOREA"),23,Paper,Latin,false,true);
        D.Arc(1116,719,3,0,2*PI,Gold,5); D.Arc(1116,719,10,0,2*PI,Gold,1.4);
        return;
    }
    if (Page=="map") { DrawMap(D,P,C,true); return; }
    if (Page=="pause")
    {
        const auto O=D.Panel(TEXT("일시정지"),466,544); const float X=O.X,Y=O.Y;
        D.Text(X+44,Y+112,TEXT("파괴 점수"),15,Pale); D.Text(X+295,Y+112,TEXT("도시 파괴율"),15,Pale);
        D.Text(X+44,Y+154,FText::AsNumber(C.Score).ToString(),38,Gold,Latin);
        D.Text(X+295,Y+154,FString::Printf(TEXT("%.2f%%"),C.DestructionPercent()),34,Paper,Latin);
        D.Button("resume",TEXT("계속하기"),X+38,Y+184,382,60,true);
        D.Button("map",TEXT("지도  M"),X+38,Y+258,185,49); D.Button("skills",TEXT("퀘스트  K"),X+235,Y+258,185,49);
        D.Button("controls",TEXT("조작법"),X+38,Y+322,185,48); D.Button("settings",TEXT("설정"),X+235,Y+322,185,48);
        D.Button("reset",TEXT("도시 복구"),X+38,Y+384,185,48); D.Button("title",TEXT("타이틀로"),X+235,Y+384,185,48);
        D.Button("quit",TEXT("게임 종료"),X+38,Y+450,382,48); return;
    }
    if (Page=="settings")
    {
        const auto O=D.Panel(TEXT("설정"),514,654);
        const TCHAR* Options[]={TEXT("quality"),TEXT("hour"),TEXT("third_person"),TEXT("volume"),TEXT("sensitivity"),TEXT("shake"),TEXT("minimap"),TEXT("fullscreen")};
        const TCHAR* Names[]={TEXT("그래픽 품질"),TEXT("시간대"),TEXT("플레이어 시점"),TEXT("효과음"),TEXT("마우스 감도"),TEXT("화면 흔들림"),TEXT("미니맵"),TEXT("전체 화면")};
        const TCHAR* Quality[]={TEXT("프레임 우선"),TEXT("높음"),TEXT("고화질")};
        const bool Full=GEngine->GetGameUserSettings()->GetFullscreenMode()!=EWindowMode::Windowed;
        const FString Values[]={Quality[S.Graphics],Hours[S.Hour],S.ThirdPerson ? TEXT("3인칭") : TEXT("1인칭"),
            FString::Printf(TEXT("%d%%"),S.Volume),FString::Printf(TEXT("%d%%"),FMath::RoundToInt(S.Sensitivity*100)),
            S.Shake ? TEXT("켬") : TEXT("끔"),S.Minimap ? TEXT("켬") : TEXT("끔"),Full ? TEXT("켬") : TEXT("끔")};
        for (int I=0; I<8; ++I)
        {
            const float Y=O.Y+96+58*I;
            D.Text(O.X+36,Y+29,Names[I],18,Pale);
            D.Button(FName(*(FString(Options[I])+TEXT("-"))),TEXT("‹"),O.X+251,Y,43,41);
            D.Button(FName(*(FString(Options[I])+TEXT("+"))),TEXT("›"),O.X+421,Y,43,41);
            D.Text(O.X+362,Y+29,Values[I],18,Gold,Heavy,true);
        }
        D.Button("done",TEXT("적용하고 돌아가기"),O.X+36,O.Y+570,433,47); return;
    }
    if (Page=="controls")
    {
        const auto O=D.Panel(TEXT("조작법"),590,700);
        const TCHAR* Rows[][2]={
            {TEXT("이동  /  시점 조절"),TEXT("W A S D   /   마우스")},{TEXT("1인칭 · 3인칭 전환"),TEXT("V")},
            {TEXT("보행 · 비행 전환"),TEXT("F")},{TEXT("점프 · 상승  /  하강"),TEXT("Space   /   C")},
            {TEXT("달리기 · 비행 가속"),TEXT("Shift + 이동")},{TEXT("주먹 · 파괴탄 · 열선 · 운석"),TEXT("Q   1   2   3   /   휠")},
            {TEXT("공격"),TEXT("마우스 왼쪽  /  Z")},{TEXT("주변 충격파  ·  반동 −5 HP"),TEXT("마우스 오른쪽  /  E")},
            {TEXT("대화와 줍기 · 퀘스트 · 지도"),TEXT("G   /   K   /   M")},{TEXT("시간대  /  HUD  /  전체 화면"),TEXT("T   /   F8   /   F11")},
            {TEXT("일시정지  /  안내 보기"),TEXT("Esc · P   /   H")}};
        for (int I=0; I<UE_ARRAY_COUNT(Rows); ++I)
        {
            D.Text(O.X+36,O.Y+112+36*I,Rows[I][0],17,Pale);
            D.Text(O.X+419,O.Y+112+36*I,Rows[I][1],17,Paper,Heavy,true);
        }
        D.Text(O.X+36,O.Y+516,TEXT("G로 대화하고 1로 의뢰를 받으세요. 목표를 마치면 의뢰인에게 돌아가세요."),15,Gold,BodyFace,false,false,530);
        D.Text(O.X+36,O.Y+547,TEXT("착지할 때는 C로 천천히 내려온 뒤 F를 누르세요."),15,Pale);
        D.Text(O.X+36,O.Y+583,TEXT("I  현장 정보     ·     F6  그래픽 품질"),15,Pale);
        D.Text(O.X+36,O.Y+645,TEXT("Esc  돌아가기"),16,Gold,Heavy); return;
    }
    if (Page=="skills")
    {
        const auto O=D.Panel(TEXT("퀘스트 수첩"),752,636);
        const int Job=C.Current(); int Count=0;
        for (int Id:C.Order) Count+=C.HasPower(Id);
        D.Text(O.X+586,O.Y+52,FString::Printf(TEXT("기술   %d / 4"),Count),18,Mint,Heavy,true);
        const TCHAR* Summary[]={TEXT("수영만의 비행 고리 4개 통과"),TEXT("해변에서 필름 2통 회수"),TEXT("야간 운석 조사와 핵 안정화"),TEXT("열선으로 해상 등표 3개 점등")};
        for (int Row=0; Row<C.Order.Num(); ++Row)
        {
            const int Id=C.Order[Row], Bits=S.Quests[Id];
            const bool Active=Id==Job,Done=C.HasPower(Id),Ready=Bits==C.FullMask(Id);
            const auto Col=(Done || Ready) ? Mint : Active ? Gold : Pale;
            const float X=O.X+34,Y=O.Y+99+103*Row;
            D.Rect(X,Y,684,91,RGB(Active ? 0x193950 : 0x10273e));
            D.Rect(X,Y,4,91,Active || Done ? Col : RGB(0x355069));
            D.Icon(X+42,Y+44,Id,Col); D.Text(X+81,Y+32,C.Titles[Id],20,Paper,Heavy);
            D.Text(X+326,Y+31,C.Clients[Id]+TEXT("   ·   ")+Jobs[Id],15,Pale);
            D.Text(X+615,Y+31,Done ? TEXT("보상 수령") : !Active ? TEXT("잠김") : Ready ? TEXT("보고 가능") : Bits>=0 ? TEXT("진행 중") : TEXT("수락 가능"),15,Col,Heavy,true);
            const int N=Bits>0 && !Done ? FMath::CountBits(uint64(Bits)) : 0;
            FString Status=Active ? C.Instruction() : Summary[Id];
            if (Active && C.Working(Id)) Status+=FString::Printf(TEXT("    %d / %d"),N,C.Steps[Id]);
            D.Text(X+81,Y+60,Status,16,Active ? Col : Pale,BodyFace,false,false,430);
            D.Text(X+608,Y+60,C.Powers[Id]+TEXT("  [ ")+Keys[Id]+TEXT(" ]"),17,Col,Heavy,true);
            D.Rect(X+81,Y+74,580,3,RGB(0x345068));
            D.Rect(X+81,Y+74,580*(Done ? 1.f : float(N)/C.Steps[Id]),3,Col);
        }
        D.Text(O.X+34,O.Y+536,Job<0 ? TEXT("모든 기술을 배웠습니다. 진행 초기화를 선택하면 네 의뢰를 처음부터 다시 진행할 수 있습니다.") :
            TEXT("광안리 해변에서 G로 의뢰를 받으세요. 목표를 마친 뒤 의뢰인에게 돌아가면 기술을 배웁니다."),15,Pale,BodyFace,false,false,684);
        D.Button("forget",TEXT("진행 초기화"),O.X+34,O.Y+558,180,50);
        D.Button("resume",TEXT("계속하기"),O.X+452,O.Y+558,260,50,true); D.Text(O.X+677,O.Y+590,TEXT("K"),20,Ink,Latin,true); return;
    }
    if (Page=="reset" || Page=="forget")
    {
        const bool Reset=Page=="reset"; const float W=Reset ? 472 : 508;
        const auto O=D.Panel(Reset ? TEXT("도시 복구") : TEXT("퀘스트 초기화"),W,273);
        D.Text(O.X+34,O.Y+125,Reset ? TEXT("도시와 점수, 체력, 추격 상태를 초기화할까요?") : TEXT("배운 기술과 퀘스트 기록을 모두 지울까요?"),17);
        D.Text(O.X+34,O.Y+158,Reset ? TEXT("기술 진행도와 최고 기록, 설정은 유지됩니다.") : TEXT("도시와 점수는 유지됩니다. 되돌릴 수 없습니다."),16,Pale);
        D.Button("cancel",TEXT("취소"),O.X+34,O.Y+191,(W-100)/2,47);
        D.Button(Reset ? "rebuild" : "clear_skills",Reset ? TEXT("복구하기") : TEXT("초기화"),O.X+W*.5f+5,O.Y+191,(W-100)/2,47); return;
    }
    if (Page=="defeat")
    {
        DrawRect(RGB(0x06030b,.64),0,0,Canvas->ClipX,Canvas->ClipY);
        const float X=417,Y=152; D.Rect(X,Y,532,464,RGB(0x0a1b2d,.96)); D.Rect(X,Y,532,5,Alert);
        D.Stripes(X+40,Y+38,Alert); const int T=int(GetWorld()->GetTimeSeconds());
        D.Text(X+76,Y+54,FString::Printf(TEXT("생존 시간   %02d분 %02d초"),T/60,T%60),16,Pale);
        D.Text(X+41,Y+125,TEXT("패배"),54,Paper,Heavy); D.Text(X+41,Y+164,TEXT("체력이 0이 되었습니다."),18,Alert,Heavy);
        D.Line(X+40,Y+192,X+491,Y+192,RGB(0x36516a));
        D.Text(X+41,Y+225,TEXT("파괴 점수"),15,Pale); D.Text(X+222,Y+225,TEXT("무너진 건물"),15,Pale); D.Text(X+378,Y+225,TEXT("파괴율"),15,Pale);
        D.Text(X+41,Y+267,FText::AsNumber(C.Score).ToString(),32,Gold,Latin); D.Text(X+222,Y+267,FString::FromInt(C.Destroyed),32,Paper,Latin);
        D.Text(X+378,Y+267,FString::Printf(TEXT("%.2f%%"),C.DestructionPercent()),32,Paper,Latin);
        D.Button("retry",TEXT("다시 시작"),X+39,Y+302,445,60,true); D.Button("title",TEXT("타이틀로"),X+39,Y+375,211,49);
        D.Button("quit",TEXT("게임 종료"),X+273,Y+375,211,49);
    }
}
