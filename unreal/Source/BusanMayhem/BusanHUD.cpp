#include "BusanUI.h"
#include "BusanCity.h"
#include "BusanCitizenSample.h"
#include "Engine/Font.h"
#include "Engine/Texture2D.h"
#include "Fonts/CompositeFont.h"
#include "Framework/Application/SlateApplication.h"
#include "GameFramework/PlayerController.h"
#include "Rendering/SlateRenderer.h"
#include "RenderUtils.h"

using namespace BusanUI;
void ABusanHUD::BeginPlay()
{
    Super::BeginPlay();
    Typeface=NewObject<UFont>(this);
    Typeface->FontCacheType=EFontCacheType::Runtime;
    Typeface->LegacyFontSize=16; Typeface->LegacyFontName=BodyFace;
    auto& Faces=Typeface->GetMutableInternalCompositeFont().DefaultTypeface.Fonts;
    Faces.Emplace(BodyFace,BusanMap::File(TEXT("BusanUI650.ttf")),EFontHinting::Default,EFontLoadingPolicy::LazyLoad);
    Faces.Emplace(Heavy,BusanMap::File(TEXT("BusanUI900.ttf")),EFontHinting::Default,EFontLoadingPolicy::LazyLoad);
    Faces.Emplace(Latin,BusanMap::File(TEXT("Barlow-Bold.ttf")),EFontHinting::Default,EFontLoadingPolicy::LazyLoad);
    Cover=LoadObject<UTexture2D>(nullptr,TEXT("/Game/Busan/Textures/Title.Title"));
    Wordmark=LoadObject<UTexture2D>(nullptr,TEXT("/Game/Busan/Textures/Wordmark.Wordmark"));
    Atlas=LoadObject<UTexture2D>(nullptr,TEXT("/Game/Busan/Textures/Atlas.Atlas"));
}

void ABusanHUD::FPainter::Rect(float X,float Y,float W,float H,FLinearColor C) const
{
    const auto P=Pos(X,Y); HUD.DrawRect(C,P.X,P.Y,W*HUD.Unit,H*HUD.Unit);
}
void ABusanHUD::FPainter::Line(float X,float Y,float XX,float YY,FLinearColor C,float Width) const
{
    const auto A=Pos(X,Y),B=Pos(XX,YY); HUD.DrawLine(A.X,A.Y,B.X,B.Y,C,Width*HUD.Unit);
}
void ABusanHUD::FPainter::Tri(FVector2D A,FVector2D B,FVector2D C,FLinearColor Tint) const
{
    FCanvasUVTri T{};
    T.V0_Pos=Pos(A.X,A.Y); T.V1_Pos=Pos(B.X,B.Y); T.V2_Pos=Pos(C.X,C.Y);
    T.V0_Color=T.V1_Color=T.V2_Color=Tint;
    FCanvasTriangleItem Item(T,GWhiteTexture);
    Item.BlendMode=SE_BLEND_Translucent; HUD.Canvas->DrawItem(Item);
}
void ABusanHUD::FPainter::Area(float X,float Y,float W,float H,FLinearColor Fill,FLinearColor Border,float Skew) const
{
    const FVector2D A(X+Skew,Y), B(X+W+Skew,Y), C(X+W,Y+H), D(X,Y+H);
    if (FMath::IsNearlyZero(Skew)) Rect(X,Y,W,H,Fill);
    else { Tri(A,B,C,Fill); Tri(A,C,D,Fill); }
    if (Border.A>0)
    {
        Line(A.X,A.Y,B.X,B.Y,Border,1.4f); Line(B.X,B.Y,C.X,C.Y,Border,1.4f);
        Line(C.X,C.Y,D.X,D.Y,Border,1.4f); Line(D.X,D.Y,A.X,A.Y,Border,1.4f);
    }
}
void ABusanHUD::FPainter::Text(float X,float Baseline,const FString& Value,float Px,FLinearColor Tint,FName Font,bool Center,bool Shadow,float MaxWidth) const
{
    if (Value.IsEmpty()) return;
    // Godot specifies pixels above a baseline. Slate uses 72-point sizes at 96 dpi.
    FSlateFontInfo Face(HUD.Typeface,Px*HUD.Unit*.75f,Font);
    FVector2D Size=Measure->Measure(Value,Face);
    if (MaxWidth>0 && Size.X>MaxWidth*HUD.Unit)
    {
        Face.Size*=MaxWidth*HUD.Unit/Size.X;
        Size=Measure->Measure(Value,Face);
    }
    const float Ascent=Measure->GetMaxCharacterHeight(Face)+Measure->GetBaseline(Face);
    FVector2D P=Pos(X,Baseline); P.Y-=Ascent;
    if (Center) P.X-=Size.X*.5;
    FCanvasTextItem Item(P,FText::FromString(Value),Face,Tint);
    if (Shadow) Item.EnableShadow(RGB(0x000207,.9f),FVector2D(1.5,2)*HUD.Unit);
    HUD.Canvas->DrawItem(Item);
}
void ABusanHUD::FPainter::Image(UTexture2D* Texture,float X,float Y,float W,float H,float U,float V,float DU,float DV) const
{
    if (!Texture) return;
    const auto P=Pos(X,Y); HUD.DrawTexture(Texture,P.X,P.Y,W*HUD.Unit,H*HUD.Unit,U,V,DU,DV);
}
void ABusanHUD::FPainter::Arc(float X,float Y,float R,float A,float B,FLinearColor C,float Width) const
{
    const int N=FMath::Max(5,FMath::CeilToInt((B-A)*3));
    FVector2D Previous(X+R*FMath::Cos(A),Y+R*FMath::Sin(A));
    for (int I=1; I<=N; ++I)
    {
        const float Angle=FMath::Lerp(A,B,float(I)/N);
        FVector2D V(X+R*FMath::Cos(Angle),Y+R*FMath::Sin(Angle));
        Line(Previous.X,Previous.Y,V.X,V.Y,C,Width); Previous=V;
    }
}
void ABusanHUD::FPainter::Diamond(float X,float Y,float R,FLinearColor C) const
{
    Tri({X,Y-R},{X+R,Y},{X,Y+R},C); Tri({X,Y-R},{X,Y+R},{X-R,Y},C);
    Rect(X-2,Y-2,4,4,Ink);
}
void ABusanHUD::FPainter::Icon(float X,float Y,int Id,FLinearColor C,bool Locked) const
{
    if (Locked) { Arc(X,Y-3,6.3f,PI,2*PI,C,2.2f); Rect(X-9,Y-3,18,14,C); Rect(X-1,Y+2,2,6,Ink); return; }
    if (Id==4)
    {
        for (int J=0; J<4; ++J)
        {
            const float L=X-12+6*J,T=Y-12+FMath::Abs(1.5f-J)*2;
            Area(L,T,6,12,FLinearColor::Transparent,C,0);
        }
        const FVector2D Off[]={{-11,2},{-7,12},{8,12},{12,2},{3,-3},{-2,1},{3,6}};
        for (int J=1; J<UE_ARRAY_COUNT(Off); ++J) Line(X+Off[J-1].X,Y+Off[J-1].Y,X+Off[J].X,Y+Off[J].Y,C,2);
    }
    else if (Id==3) for (int J=0; J<3; ++J) Arc(X,Y,5+5*J,-PI*.76f,PI*1.08f,C,2);
    else
    {
        if (Id!=1) { Arc(X+5,Y-5,8,0,2*PI,C,2.5); if (Id==2) Arc(X+5,Y-5,2,0,2*PI,C,4); }
        const float End=Id==1 ? 12 : -1.68f;
        for (int J=-1; J<=1; ++J) Line(X+5*J-11,Y+5*J+11,X+5*J+End,Y+5*J-End,C,2.3f);
    }
}
void ABusanHUD::FPainter::Stripes(float X,float Y,FLinearColor C) const
{ for (int I=0; I<3; ++I) Area(X+I*7,Y,4.5,17,C,FLinearColor::Transparent,5); }

bool ABusanHUD::FPainter::Zone(FName Id,float X,float Y,float W,float H) const
{
    const FBox2D Bounds(FVector2D(X,Y),FVector2D(X+W,Y+H));
    HUD.Zones.Add({Id,Bounds});
    if (!HUD.KeyboardFocus && Bounds.IsInside(HUD.Mouse)) HUD.Hovered=Id;
    return HUD.KeyboardFocus ? HUD.Focused==Id : HUD.Hovered==Id;
}
void ABusanHUD::FPainter::Button(FName Id,const FString& Label,float X,float Y,float W,float H,bool Primary) const
{
    const bool Hot=Zone(Id,X,Y,W+8,H);
    if (Hot) X+=5;
    Area(X,Y+5,W,H,RGB(0x000008,.36f));
    Area(X,Y,W,H,Primary ? (Hot ? RGB(0xffe678) : Gold) : (Hot ? RGB(0x214664) : BusanUI::Panel),
        Hot || Primary ? Gold : RGB(0xbae0ff,.45f));
    float TX=X+W*.5f+4, TY=Y+H*.5f+(Primary ? 25 : 19)*.36f;
    if (Primary)
    {
        Tri({TX-78,TY-20},{TX-78,TY+2},{TX-61,TY-9},Ink); TX+=10;
        for (int I=0; I<3; ++I) Area(X+W-34+I*9,Y+1,5,H-2,RGB(0xb55c00,.14f));
    }
    Text(TX,TY,Label,Primary ? 25 : 19,Primary ? Ink : Hot ? Gold : Paper,Heavy,true);
}
FVector2D ABusanHUD::FPainter::Panel(const FString& Title,float W,float H) const
{
    HUD.DrawRect(RGB(0x01030b,.67f),0,0,HUD.Canvas->ClipX,HUD.Canvas->ClipY);
    const float X=(1366-W)/2,Y=(768-H)/2;
    Rect(X,Y,W,H,RGB(0x0a1b2d)); Rect(X,Y,W,4,Gold); Stripes(X+34,Y+36);
    Text(X+73,Y+54,Title,26,Paper,Heavy);
    const bool Hot=Zone("back",X+W-74,Y+14,60,54);
    Text(X+W-44,Y+53,TEXT("×"),30,Hot ? Gold : Paper,Heavy,true);
    Line(X+32,Y+77,X+W-32,Y+77,RGB(0x294156)); return {X,Y};
}
void ABusanHUD::ClearFocus()
{
    Focused=Hovered=NAME_None; KeyboardFocus=false; Zones.Reset();
}
void ABusanHUD::Focus(int32 Direction)
{
    TArray<FName> Entries;
    for (const auto& Z:Zones) if (Z.Id!="map_point") Entries.Add(Z.Id);
    if (Entries.IsEmpty()) return;
    const int Previous=Entries.IndexOfByKey(Focused);
    const int Start=Previous<0 ? (Direction>0 ? -1 : 0) : Previous;
    Focused=Entries[(Start+Direction+Entries.Num())%Entries.Num()]; KeyboardFocus=true;
}
void ABusanHUD::Confirm()
{
    auto* P=Cast<ABusanPlayer>(GetOwningPawn()); if (!P) return;
    if (KeyboardFocus && !Focused.IsNone()) P->Activate(Focused);
    else if (P->Page=="title") P->Activate("play");
    else if (P->Page=="defeat") P->Activate("retry");
    else if (P->Page=="pause") P->Activate("resume");
    else P->TogglePause();
}
void ABusanHUD::Click()
{
    auto* P=Cast<ABusanPlayer>(GetOwningPawn()); float X,Y;
    if (!P || !PlayerOwner->GetMousePosition(X,Y)) return;
    ClickAt({X,Y});
}
void ABusanHUD::ClickAt(FVector2D ViewportPoint)
{
    auto* P=Cast<ABusanPlayer>(GetOwningPawn()); if (!P) return;
    const FVector2D Point=(ViewportPoint-Origin)/Unit;
    for (const auto& Z:Zones) if (Z.Box.IsInside(Point))
    {
        const FName Id=Z.Id; const FVector2D UV=(Point-Z.Box.Min)/Z.Box.GetSize();
        P->Activate(Id,UV); return;
    }
}
void ABusanHUD::DrawHUD()
{
    Super::DrawHUD();
    if (!Canvas || !FSlateApplication::IsInitialized()) return;
    Unit=FMath::Min(Canvas->ClipX/1366.f,Canvas->ClipY/768.f);
    if (Unit<=0) return;
    Origin=(FVector2D(Canvas->ClipX,Canvas->ClipY)-FVector2D(1366,768)*Unit)*.5;
    if (const auto* Sample=Cast<ABusanCitizenSample>(GetOwningPawn()))
    {
        if (Sample->Action==INDEX_NONE || !Sample->ShowControls || !Sample->CaptureDir.IsEmpty()) return;
        FPainter D{*this,FSlateApplication::Get().GetRenderer()->GetFontMeasureService()};
        const int32 Clips=Sample->MotionCount();
        const float Extra=(Clips-CitizenMotion::StudyCount)*103.f;
        const float Info=893.f+Extra*.5f;
        D.Area(239-Extra*.5f,692,888+Extra,58,RGB(0x071524,.91f),FLinearColor::Transparent,0);
        for (int I=0; I<Clips; ++I)
        {
            const float Left=247+I*103-Extra*.5f;
            const bool Active=Sample->Action==I;
            if (Active) D.Area(Left,700,96,42,Gold,FLinearColor::Transparent,0);
            D.Text(Left+13,727,FString::FromInt(I+1),16,Active?Ink:Gold,Latin);
            D.Text(Left+34,727,CitizenMotion::Clips[I].Label,I>=CitizenMotion::Drink?14:16,Active?Ink:Paper,Heavy);
        }
        D.Line(Info-17,705,Info-17,737,RGB(0x8094a2,.6f));
        D.Text(Info,717,Sample->Paused?TEXT("Space  재생"):TEXT("Space  일시정지"),14);
        D.Text(Info+117,717,Sample->CycleActions?TEXT("A  자동 재생"):TEXT("A  한 동작 반복"),14,Mint);
        if (!Sample->Pair.IsEmpty())
        {
            const TCHAR* Subject=Sample->Focus ? CitizenMotion::Profiles[Sample->Focus-1].Label : TEXT("가은 · 민준");
            D.Text(Info,737,FString::Printf(TEXT("V  구도   H  숨기기   M  전환   ·   %s"),Subject),12,Pale);
        }
        else D.Text(893,737,TEXT("V  구도     H  숨기기     M  모델 보기"),13,Pale);
        return;
    }
    auto* P=Cast<ABusanPlayer>(GetOwningPawn());
    if (!P || !P->City || !P->City->Progress) return;
    float X,Y;
    Mouse=PlayerOwner->bShowMouseCursor && PlayerOwner->GetMousePosition(X,Y) ? (FVector2D(X,Y)-Origin)/Unit : FVector2D(-100,-100);
    if (!LastMouse.Equals(Mouse,.5)) { KeyboardFocus=false; Focused=NAME_None; }
    LastMouse=Mouse; Hovered=NAME_None; Zones.Reset();
    FPainter D{*this,FSlateApplication::Get().GetRenderer()->GetFontMeasureService()};
    if (P->Page=="game") DrawGame(D,*P,*P->City);
    else DrawMenu(D,*P,*P->City);
}
