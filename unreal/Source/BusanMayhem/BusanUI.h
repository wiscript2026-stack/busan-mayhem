#pragma once

#include "BusanPlayer.h"
#include "CanvasItem.h"
#include "Engine/Canvas.h"
#include "Fonts/FontMeasure.h"

namespace BusanUI
{
    inline FLinearColor RGB(uint32 Value,float Alpha=1)
    {
        FLinearColor C=FLinearColor::FromSRGBColor(FColor(Value>>16,(Value>>8)&255,Value&255));
        C.A=Alpha; return C;
    }
    inline const FLinearColor Gold=RGB(0xffce20), Ink=RGB(0x061325), Paper=RGB(0xfffef4),
        Pale=RGB(0xb9d2e6), Mint=RGB(0x61dfb1), Alert=RGB(0xff765e), Panel=RGB(0x050e1c,.90f);
    inline const FName BodyFace("Regular"), Heavy("Heavy"), Latin("Latin");
    inline const TCHAR* Hours[]={TEXT("낮"),TEXT("노을"),TEXT("밤")};
    inline const TCHAR* Keys[]={TEXT("1"),TEXT("2"),TEXT("3"),TEXT("E"),TEXT("Q")};
    inline const TCHAR* Jobs[]={TEXT("드론 조종사"),TEXT("사진작가"),TEXT("천문 연구원"),TEXT("등표 정비사")};
    inline FString Dist(double Cm)
    {
        return Cm>=100000 ? FString::Printf(TEXT("%.2f km"),Cm/100000) : FString::Printf(TEXT("%d m"),FMath::RoundToInt32(Cm/100));
    }
}

struct ABusanHUD::FPainter
{
    ABusanHUD& HUD;
    TSharedRef<FSlateFontMeasure> Measure;
    FVector2D Pos(float X,float Y) const { return HUD.Origin+FVector2D(X,Y)*HUD.Unit; }
    void Rect(float X,float Y,float W,float H,FLinearColor C) const;
    void Line(float X,float Y,float XX,float YY,FLinearColor C,float Width=1) const;
    void Tri(FVector2D A,FVector2D B,FVector2D C,FLinearColor Tint) const;
    void Area(float X,float Y,float W,float H,FLinearColor Fill,FLinearColor Border=FLinearColor::Transparent,float Skew=8) const;
    void Text(float X,float Baseline,const FString& Value,float Px,FLinearColor Tint=BusanUI::Paper,FName Font=BusanUI::BodyFace,
        bool Center=false,bool Shadow=false,float MaxWidth=0) const;
    void Image(UTexture2D* Texture,float X,float Y,float W,float H,float U=0,float V=0,float DU=1,float DV=1) const;
    void Arc(float X,float Y,float R,float A,float B,FLinearColor C,float Width=1) const;
    void Diamond(float X,float Y,float Size,FLinearColor C) const;
    void Icon(float X,float Y,int Id,FLinearColor C,bool Locked=false) const;
    void Stripes(float X,float Y,FLinearColor C=BusanUI::Gold) const;
    bool Zone(FName Id,float X,float Y,float W,float H) const;
    void Button(FName Id,const FString& Label,float X,float Y,float W,float H,bool Primary=false) const;
    FVector2D Panel(const FString& Title,float W,float H) const;
};
